import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/governorates.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../../core/utils/firestore_parsing.dart';
import '../../../core/utils/formatters.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/ride.dart';
import '../domain/ride_draft.dart';

/// Critères de recherche (F-11).
class RideSearch {
  const RideSearch({
    required this.fromGovernorate,
    required this.toGovernorate,
    this.fromCity,
    this.toCity,
    this.date,
  });

  final String fromGovernorate;
  final String toGovernorate;
  final String? fromCity;
  final String? toCity;
  final DateTime? date;

  Map<String, String> toQuery() => {
    'from': fromGovernorate,
    'to': toGovernorate,
    if (fromCity != null) 'fromCity': fromCity!,
    if (toCity != null) 'toCity': toCity!,
    if (date != null) 'date': Fmt.dateKey(date!),
  };

  static RideSearch? fromQuery(Map<String, String> q) {
    final from = q['from'];
    final to = q['to'];
    if (from == null || to == null) return null;
    final date = q['date'] == null ? null : DateTime.tryParse(q['date']!);
    return RideSearch(
      fromGovernorate: from,
      toGovernorate: to,
      fromCity: q['fromCity'],
      toCity: q['toCity'],
      date: date,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RideSearch &&
      other.fromGovernorate == fromGovernorate &&
      other.toGovernorate == toGovernorate &&
      other.fromCity == fromCity &&
      other.toCity == toCity &&
      (other.date == null ? null : Fmt.dateKey(other.date!)) ==
          (date == null ? null : Fmt.dateKey(date!));

  @override
  int get hashCode => Object.hash(
    fromGovernorate,
    toGovernorate,
    fromCity,
    toCity,
    date == null ? null : Fmt.dateKey(date!),
  );
}

/// Trajets (F-06 à F-12). Écritures par transactions Firestore (mode Spark,
/// sans Cloud Functions) ; les règles Firestore valident chaque écriture.
class RideRepository {
  RideRepository(this._db, this._auth);

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const AppException('Votre session a expiré. Reconnectez-vous.');
    }
    return uid;
  }

  CollectionReference<Map<String, dynamic>> get _rides =>
      _db.collection('rides');

  /// Recherche (F-11, F-12) : trajets ouverts, à venir, avec places.
  Stream<List<Ride>> search(RideSearch s) {
    Query<Map<String, dynamic>> q = _rides
        .where('fromGov', isEqualTo: s.fromGovernorate)
        .where('toGov', isEqualTo: s.toGovernorate)
        .where('status', isEqualTo: 'open');
    if (s.date != null) {
      q = q.where('dateKey', isEqualTo: Fmt.dateKey(s.date!));
    } else {
      q = q.where(
        'departureAt',
        isGreaterThanOrEqualTo: Timestamp.fromDate(DateTime.now()),
      );
    }
    return q.orderBy('departureAt').limit(100).snapshots().map((snap) {
      final now = DateTime.now();
      return snap.docs
          .map(Ride.fromDoc)
          .where((r) => r.departureAt.isAfter(now) && r.seatsAvailable > 0)
          .where((r) => s.fromCity == null || r.fromCity == s.fromCity)
          .where((r) => s.toCity == null || r.toCity == s.toCity)
          .toList();
    });
  }

  /// Prochains trajets ouverts (vitrine de l'accueil).
  Stream<List<Ride>> upcoming({int limit = 10}) => _rides
      .where('status', isEqualTo: 'open')
      .where(
        'departureAt',
        isGreaterThanOrEqualTo: Timestamp.fromDate(DateTime.now()),
      )
      .orderBy('departureAt')
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(Ride.fromDoc).toList());

  Stream<Ride?> watch(String id) => _rides
      .doc(id)
      .snapshots()
      .map((s) => s.exists ? Ride.fromDoc(s) : null);

  Stream<List<Ride>> watchByDriver(String driverId) => _rides
      .where('driverId', isEqualTo: driverId)
      .orderBy('departureAt', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs.map(Ride.fromDoc).toList());

  /// Identifiant généré côté client pour rendre la publication idempotente.
  String newRideId() => _rides.doc().id;

  // ------------------------------------------------------------ validation

  /// Clé `yyyy-MM-dd` en heure de Tunisie (UTC+1 toute l'année).
  static String _dateKey(DateTime d) {
    final t = d.toUtc().add(const Duration(hours: 1));
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)}';
  }

  /// Mêmes règles que le formulaire (F-07, RG-03) + villes normalisées.
  static void _validate(RideDraft draft, DateTime now) {
    final errors = draft.validate(now: now);
    if (errors.isNotEmpty) throw AppException(errors.first);
    final from = governorateById(draft.fromGovernorate);
    final to = governorateById(draft.toGovernorate);
    if (from == null || !from.cities.contains(draft.fromCity)) {
      throw const AppException('Ville de départ inconnue.');
    }
    if (to == null || !to.cities.contains(draft.toCity)) {
      throw const AppException('Ville d’arrivée inconnue.');
    }
  }

  static double _price(RideDraft d) =>
      (d.priceTnd! * 1000).roundToDouble() / 1000;

  // ---------------------------------------------------------------- écriture

  /// Publication (F-06, F-07). Idempotente grâce à l'identifiant client :
  /// répéter l'appel après une coupure réseau ne crée pas de doublon.
  Future<void> create(String rideId, RideDraft draft) => guardOp(() async {
    final uid = _uid;
    if (!RegExp(r'^[A-Za-z0-9]{10,40}$').hasMatch(rideId)) {
      throw const AppException('Identifiant de trajet invalide.');
    }
    _validate(draft, DateTime.now());
    await runChecked(_db, (tx) async {
      final profile = (await tx.get(_db.collection('users').doc(uid))).data();
      if (profile == null ||
          readString(profile['firstName']).isEmpty ||
          readString(profile['phone']).isEmpty) {
        throw const AppException(
          'Complétez votre profil (prénom, nom, ville, téléphone) avant de '
          'continuer.',
        );
      }
      final ref = _rides.doc(rideId);
      final existing = await tx.get(ref);
      if (existing.exists) {
        if (existing.data()?['driverId'] == uid) return; // nouvelle tentative
        throw const AppException('Identifiant déjà utilisé.');
      }
      final seats = draft.seats!;
      tx.set(ref, {
        'driverId': uid,
        'driverName': _publicName(
          readString(profile['firstName']),
          readString(profile['lastName']),
        ),
        'fromGov': draft.fromGovernorate,
        'fromCity': draft.fromCity,
        'toGov': draft.toGovernorate,
        'toCity': draft.toCity,
        'departureAt': Timestamp.fromDate(draft.departureAt!),
        'dateKey': _dateKey(draft.departureAt!),
        'seatsTotal': seats,
        'seatsAvailable': seats,
        'priceTnd': _price(draft),
        'meetingPoint': draft.meetingPoint.trim(),
        'description': draft.description.trim(),
        'status': 'open',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  });

  /// Modification par le conducteur propriétaire uniquement (F-09).
  Future<void> update(String rideId, RideDraft draft) => guardOp(() async {
    final uid = _uid;
    final now = DateTime.now();
    _validate(draft, now);
    // Les requêtes ne sont pas possibles dans une transaction : on liste les
    // réservations avant, puis on les relit dans la transaction.
    final bookingDocs = (await _db
            .collection('bookings')
            .where('rideId', isEqualTo: rideId)
            .where('driverId', isEqualTo: uid)
            .get())
        .docs;
    await runChecked(_db, (tx) async {
      final rideRef = _rides.doc(rideId);
      final ride = (await tx.get(rideRef)).data();
      if (ride == null) throw const AppException('Trajet introuvable.');
      if (ride['driverId'] != uid) {
        throw const AppException(
          'Seul le conducteur peut modifier ce trajet.',
        );
      }
      if (ride['status'] == 'cancelled') {
        throw const AppException('Ce trajet est annulé.');
      }
      final currentDeparture = readDate(ride['departureAt']);
      if (currentDeparture != null && !currentDeparture.isAfter(now)) {
        throw const AppException('Ce trajet est déjà passé.');
      }
      final total = readInt(ride['seatsTotal']);
      final taken = total - readInt(ride['seatsAvailable']);
      final seats = draft.seats!;
      final price = _price(draft);
      if (taken > 0) {
        final changed = draft.fromGovernorate != ride['fromGov'] ||
            draft.fromCity != ride['fromCity'] ||
            draft.toGovernorate != ride['toGov'] ||
            draft.toCity != ride['toCity'] ||
            draft.departureAt!.millisecondsSinceEpoch !=
                currentDeparture?.millisecondsSinceEpoch ||
            price != readDouble(ride['priceTnd']);
        if (changed) {
          throw const AppException(
            'Des passagers sont acceptés : itinéraire, date et contribution '
            'ne peuvent plus être modifiés.',
          );
        }
      }
      if (seats < taken) {
        throw AppException(
          'Vous avez déjà accepté $taken passager(s) : le nombre de places '
          'ne peut pas être inférieur.',
        );
      }
      // Toutes les lectures avant les écritures.
      final bookings = <DocumentReference<Map<String, dynamic>>>[];
      for (final doc in bookingDocs) {
        final b = (await tx.get(doc.reference)).data();
        final st = b?['status'];
        if (st == 'pending' || st == 'accepted') bookings.add(doc.reference);
      }
      final left = seats - taken;
      final departure = Timestamp.fromDate(draft.departureAt!);
      tx.update(rideRef, {
        'fromGov': draft.fromGovernorate,
        'fromCity': draft.fromCity,
        'toGov': draft.toGovernorate,
        'toCity': draft.toCity,
        'departureAt': departure,
        'dateKey': _dateKey(draft.departureAt!),
        'seatsTotal': seats,
        'seatsAvailable': left,
        'status': left <= 0 ? 'full' : 'open',
        'priceTnd': price,
        'meetingPoint': draft.meetingPoint.trim(),
        'description': draft.description.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      // Les réservations actives gardent une copie à jour du trajet.
      for (final ref in bookings) {
        tx.update(ref, {
          'fromGov': draft.fromGovernorate,
          'fromCity': draft.fromCity,
          'toGov': draft.toGovernorate,
          'toCity': draft.toCity,
          'departureAt': departure,
          'priceTnd': price,
          'meetingPoint': draft.meetingPoint.trim(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  });

  /// Annulation par le conducteur (F-10, RG-16, T-12) : le trajet est fermé
  /// et toutes les demandes actives sont annulées dans la même transaction.
  Future<void> cancel(String rideId) => guardOp(() async {
    final uid = _uid;
    final bookingDocs = (await _db
            .collection('bookings')
            .where('rideId', isEqualTo: rideId)
            .where('driverId', isEqualTo: uid)
            .get())
        .docs;
    await runChecked(_db, (tx) async {
      final rideRef = _rides.doc(rideId);
      final ride = (await tx.get(rideRef)).data();
      if (ride == null) throw const AppException('Trajet introuvable.');
      if (ride['driverId'] != uid) {
        throw const AppException(
          'Seul le conducteur peut annuler ce trajet.',
        );
      }
      if (ride['status'] == 'cancelled') return; // idempotent
      final dep = readDate(ride['departureAt']);
      if (dep != null && !dep.isAfter(DateTime.now())) {
        throw const AppException('Un trajet passé ne peut plus être annulé.');
      }
      final active = <DocumentReference<Map<String, dynamic>>, String>{};
      for (final doc in bookingDocs) {
        final st = (await tx.get(doc.reference)).data()?['status'];
        if (st == 'pending' || st == 'accepted') {
          active[doc.reference] = st as String;
        }
      }
      tx.update(rideRef, {
        'status': 'cancelled',
        'cancelledAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      active.forEach((ref, st) {
        tx.update(ref, {
          'status': 'cancelled',
          'cancelledBy': 'driver',
          'cancelReason': 'ride_cancelled',
          'departureStatus': st == 'accepted' ? 'cancelled' : 'none',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (st == 'accepted') {
          tx.delete(ref.collection('private').doc('departure'));
        }
      });
    });
  });
}

final rideRepositoryProvider = Provider<RideRepository>(
  (ref) => RideRepository(
    ref.watch(firestoreProvider),
    ref.watch(firebaseAuthProvider),
  ),
);

final rideSearchProvider = StreamProvider.autoDispose
    .family<List<Ride>, RideSearch>(
      (ref, s) => ref.watch(rideRepositoryProvider).search(s),
    );

final upcomingRidesProvider = StreamProvider.autoDispose<List<Ride>>(
  (ref) => ref.watch(rideRepositoryProvider).upcoming(),
);

final rideProvider = StreamProvider.autoDispose.family<Ride?, String>(
  (ref, id) => ref.watch(rideRepositoryProvider).watch(id),
);

final myRidesProvider = StreamProvider.autoDispose<List<Ride>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(rideRepositoryProvider).watchByDriver(uid);
});

String _publicName(String first, String last) {
  final f = first.trim();
  final l = last.trim();
  if (f.isEmpty) return 'Membre';
  return l.isEmpty ? f : '$f ${l[0].toUpperCase()}.';
}
