import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../../core/utils/firestore_parsing.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/booking.dart';

/// Réservations (F-15 à F-21) et code de départ (F-22).
///
/// Mode Spark (gratuit, sans Cloud Functions) : chaque transition d'état est
/// une transaction Firestore exécutée par l'application (RG-07, RG-14) ;
/// les règles Firestore refusent toute écriture incohérente (place déjà
/// prise, mauvais utilisateur, code incorrect…).
class BookingRepository {
  BookingRepository(this._db, this._auth);

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  static const _codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; // sans 0/O/1/I/L
  static const _codeLength = 6;
  static const _maxAttempts = 5;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const AppException('Votre session a expiré. Reconnectez-vous.');
    }
    return uid;
  }

  DocumentReference<Map<String, dynamic>> _ride(String id) =>
      _db.collection('rides').doc(id);

  DocumentReference<Map<String, dynamic>> _private(String bookingId, String doc) =>
      _bookings.doc(bookingId).collection('private').doc(doc);

  static String _publicName(String first, String last) {
    final f = first.trim();
    final l = last.trim();
    if (f.isEmpty) return 'Membre';
    return l.isEmpty ? f : '$f ${l[0].toUpperCase()}.';
  }

  static String _generateCode() {
    final rnd = Random.secure();
    return List.generate(
      _codeLength,
      (_) => _codeAlphabet[rnd.nextInt(_codeAlphabet.length)],
    ).join();
  }

  CollectionReference<Map<String, dynamic>> get _bookings =>
      _db.collection('bookings');

  /// Identifiant déterministe : une seule demande par passager et par trajet.
  static String idFor(String rideId, String passengerId) =>
      '${rideId}_$passengerId';

  Stream<Booking?> watch(String id) => _bookings
      .doc(id)
      .snapshots()
      .map((s) => s.exists ? Booking.fromDoc(s) : null);

  Stream<List<Booking>> watchForPassenger(String uid) => _bookings
      .where('passengerId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs.map(Booking.fromDoc).toList());

  Stream<List<Booking>> watchForRide(String rideId, String driverId) =>
      _bookings
          .where('rideId', isEqualTo: rideId)
          .where('driverId', isEqualTo: driverId)
          .orderBy('createdAt')
          .snapshots()
          .map((s) => s.docs.map(Booking.fromDoc).toList());

  Stream<int> watchPendingCountForDriver(String driverId) => _bookings
      .where('driverId', isEqualTo: driverId)
      .where('status', isEqualTo: 'pending')
      .snapshots()
      .map((s) => s.size);

  Stream<DepartureCode?> watchDepartureCode(String bookingId) => _bookings
      .doc(bookingId)
      .collection('private')
      .doc('departure')
      .snapshots()
      .map((s) {
        final d = s.data();
        if (d == null) return null;
        final expires = readDate(d['expiresAt']);
        if (expires == null) return null;
        return DepartureCode(code: readString(d['code']), expiresAt: expires);
      });

  /// Demande d'une place (F-15, F-19, RG-04, RG-16, T-04). Une seule demande
  /// active par passager et par trajet (identifiant déterministe).
  Future<void> request(String rideId) => guardOp(() async {
    final uid = _uid;
    final id = idFor(rideId, uid);
    await runChecked(_db, (tx) async {
      final bRef = _bookings.doc(id);
      final rideSnap = await tx.get(_ride(rideId));
      final ride = rideSnap.data();
      if (ride == null) throw const AppException('Trajet introuvable.');
      final profile = (await tx.get(_db.collection('users').doc(uid))).data();
      if (profile == null ||
          readString(profile['firstName']).isEmpty ||
          readString(profile['phone']).isEmpty) {
        throw const AppException(
          'Complétez votre profil (prénom, nom, ville, téléphone) avant de '
          'continuer.',
        );
      }
      final existing = (await tx.get(bRef)).data();

      if (ride['driverId'] == uid) {
        throw const AppException(
          'Vous ne pouvez pas réserver votre propre trajet.',
        );
      }
      final st = existing?['status'];
      if (st == 'pending' || st == 'accepted') return; // aucun doublon
      if (st == 'rejected') {
        throw const AppException(
          'Le conducteur a déjà refusé votre demande pour ce trajet.',
        );
      }
      if (ride['status'] == 'cancelled') {
        throw const AppException('Ce trajet a été annulé.');
      }
      final dep = ride['departureAt'];
      if (dep is! Timestamp || !dep.toDate().isAfter(DateTime.now())) {
        throw const AppException('Ce trajet est déjà passé.');
      }
      if (readInt(ride['seatsAvailable']) <= 0) {
        throw const AppException('Ce trajet est complet.');
      }
      final first = readString(profile['firstName']);
      final last = readString(profile['lastName']);
      tx.set(bRef, {
        'rideId': rideId,
        'passengerId': uid,
        'driverId': ride['driverId'],
        'passengerName': _publicName(first, last),
        'driverName': readString(ride['driverName']),
        'status': 'pending',
        'seats': 1,
        'fromGov': ride['fromGov'],
        'fromCity': ride['fromCity'],
        'toGov': ride['toGov'],
        'toCity': ride['toCity'],
        'departureAt': dep,
        'priceTnd': ride['priceTnd'],
        'meetingPoint': ride['meetingPoint'],
        'departureStatus': 'none',
        'codeExpiresAt': null,
        'departureConfirmedAt': null,
        'cancelledBy': null,
        'cancelReason': null,
        'createdAt': existing?['createdAt'] ?? FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      // Coordonnées copiées ici : visibles du conducteur seulement après
      // acceptation (RG-09).
      tx.set(_private(id, 'passengerContact'), {
        'name': '$first $last'.trim(),
        'phone': readString(profile['phone']),
        'passengerId': uid,
      });
    });
  });

  /// Acceptation ou refus par le conducteur (F-16, F-18, RG-05, RG-06, T-05).
  /// L'acceptation retire une place et crée le code de départ dans la même
  /// transaction : la dernière place ne peut être attribuée qu'une fois.
  Future<void> respond(String bookingId, {required bool accept}) =>
      guardOp(() async {
        final uid = _uid;
        await runChecked(_db, (tx) async {
          final bRef = _bookings.doc(bookingId);
          final booking = (await tx.get(bRef)).data();
          if (booking == null) throw const AppException('Demande introuvable.');
          if (booking['driverId'] != uid) {
            throw const AppException(
              'Seul le conducteur du trajet peut répondre à cette demande.',
            );
          }
          final rideId = readString(booking['rideId']);
          final rideRef = _ride(rideId);
          final ride = (await tx.get(rideRef)).data();
          if (ride == null || ride['driverId'] != uid) {
            throw const AppException('Trajet introuvable ou non autorisé.');
          }
          final status = booking['status'];

          if (!accept) {
            if (status == 'rejected') return;
            if (status != 'pending') {
              throw const AppException('Cette demande n’est plus en attente.');
            }
            tx.update(bRef, {
              'status': 'rejected',
              'updatedAt': FieldValue.serverTimestamp(),
            });
            return;
          }

          if (status == 'accepted') return; // idempotent
          if (status != 'pending') {
            throw const AppException('Cette demande n’est plus en attente.');
          }
          if (ride['status'] == 'cancelled') {
            throw const AppException('Ce trajet a été annulé.');
          }
          final dep = ride['departureAt'];
          if (dep is! Timestamp || !dep.toDate().isAfter(DateTime.now())) {
            throw const AppException('Ce trajet est déjà passé.');
          }
          final available = readInt(ride['seatsAvailable']);
          if (available <= 0) {
            throw const AppException(
              'Plus aucune place disponible : cette demande ne peut pas être '
              'acceptée.',
            );
          }
          final driver = (await tx.get(_db.collection('users').doc(uid))).data();
          if (driver == null) {
            throw const AppException('Profil conducteur introuvable.');
          }

          final code = _generateCode();
          final expiresAt = Timestamp(dep.seconds + 2 * 3600, dep.nanoseconds);
          final left = available - 1;

          tx.update(rideRef, {
            'seatsAvailable': left,
            'status': left <= 0 ? 'full' : 'open',
            'updatedAt': FieldValue.serverTimestamp(),
          });
          tx.update(bRef, {
            'status': 'accepted',
            'departureStatus': 'active',
            'codeExpiresAt': expiresAt,
            'acceptedAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          });
          // Code en clair : lisible par le seul passager (règles Firestore).
          tx.set(_private(bookingId, 'departure'), {
            'code': code,
            'expiresAt': expiresAt,
            'passengerId': booking['passengerId'],
          });
          tx.set(_private(bookingId, 'driverContact'), {
            'name':
                '${readString(driver['firstName'])} ${readString(driver['lastName'])}'
                    .trim(),
            'phone': readString(driver['phone']),
            'driverId': uid,
          });
        });
      });

  /// Annulation par le passager (F-20, RG-14, T-06) : si la réservation était
  /// acceptée, la place est libérée UNE seule fois (même transaction).
  Future<void> cancel(String bookingId) => guardOp(() async {
    final uid = _uid;
    await runChecked(_db, (tx) async {
      final bRef = _bookings.doc(bookingId);
      final booking = (await tx.get(bRef)).data();
      if (booking == null) throw const AppException('Réservation introuvable.');
      if (booking['passengerId'] != uid) {
        throw const AppException(
          'Seul le passager peut annuler sa réservation.',
        );
      }
      final status = booking['status'];
      if (status == 'cancelled') return; // idempotent
      if (status == 'rejected') {
        throw const AppException('Cette demande a déjà été refusée.');
      }
      if (booking['departureStatus'] == 'confirmed') {
        throw const AppException(
          'Le départ a déjà été confirmé : la réservation ne peut plus être '
          'annulée.',
        );
      }
      final dep = readDate(booking['departureAt']);
      if (dep != null && !dep.isAfter(DateTime.now())) {
        throw const AppException('Ce trajet est déjà passé.');
      }
      final rideRef = _ride(readString(booking['rideId']));
      final ride = (await tx.get(rideRef)).data();

      final wasAccepted = status == 'accepted';
      if (wasAccepted && ride != null && ride['status'] != 'cancelled') {
        final total = readInt(ride['seatsTotal']);
        final next = min(total, readInt(ride['seatsAvailable']) + 1);
        tx.update(rideRef, {
          'seatsAvailable': next,
          'status': 'open',
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      tx.update(bRef, {
        'status': 'cancelled',
        'cancelledBy': 'passenger',
        'cancelReason': null,
        'departureStatus': wasAccepted ? 'cancelled' : 'none',
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (wasAccepted) {
        tx.delete(_private(bookingId, 'departure'));
      }
    });
  });

  /// Coordonnées de l'autre participant, après acceptation uniquement
  /// (F-21, RG-09, RG-15, T-08).
  Future<ContactInfo> contact(String bookingId) => guardOp(() async {
    final uid = _uid;
    final booking = (await _bookings.doc(bookingId).get()).data();
    if (booking == null) throw const AppException('Réservation introuvable.');
    final isPassenger = booking['passengerId'] == uid;
    final isDriver = booking['driverId'] == uid;
    if (!isPassenger && !isDriver) throw const AppException('Accès refusé.');
    if (booking['status'] != 'accepted') {
      throw const AppException(
        'Les coordonnées ne sont visibles qu’après acceptation de la '
        'réservation.',
      );
    }
    final doc = isPassenger ? 'driverContact' : 'passengerContact';
    final d = (await _private(bookingId, doc).get()).data();
    if (d == null) throw const AppException('Coordonnées introuvables.');
    return ContactInfo(
      name: readString(d['name']),
      phone: readString(d['phone']),
    );
  });

  /// Validation du code de départ par le conducteur (F-22, RG-10, T-09).
  ///
  /// Le conducteur ne peut pas lire le code : il enregistre une tentative
  /// (5 maximum) puis demande la confirmation ; les règles Firestore ne
  /// l'acceptent que si la tentative est identique au code du passager.
  /// Réussit si le code est validé, sinon lève une [AppException].
  Future<void> confirmDeparture(String bookingId, String rawCode) =>
      guardOp(() async {
        final uid = _uid;
        final code = rawCode.trim().toUpperCase();
        if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(code)) {
          throw const AppException('Le code contient 6 caractères.');
        }
        final bRef = _bookings.doc(bookingId);
        final booking = (await bRef.get()).data();
        if (booking == null) throw const AppException('Réservation introuvable.');
        if (booking['driverId'] != uid) {
          throw const AppException(
            'Seul le conducteur du trajet peut confirmer le départ.',
          );
        }
        final dStatus = booking['departureStatus'];
        if (booking['status'] != 'accepted' || dStatus == 'cancelled') {
          throw const AppException('Cette réservation n’est plus active.');
        }
        if (dStatus == 'confirmed') {
          throw const AppException(
            'Ce code a déjà été utilisé : le départ est déjà confirmé.',
          );
        }
        if (dStatus == 'locked') {
          throw const AppException(
            'Trop de tentatives erronées : le code est désormais bloqué.',
          );
        }
        final expires = readDate(booking['codeExpiresAt']);
        if (expires == null || !expires.isAfter(DateTime.now())) {
          throw const AppException('Ce code a expiré.');
        }

        final used = (await bRef.collection('attempts').get()).size;
        if (used >= _maxAttempts) {
          await _lock(bRef);
          throw const AppException(
            'Trop de tentatives erronées : le code est désormais bloqué.',
          );
        }
        // 1) enregistre la tentative (numérotée, une seule fois)
        await bRef.collection('attempts').doc('$used').set({
          'guess': code,
          'at': FieldValue.serverTimestamp(),
        });
        // 2) demande la confirmation : refusée par les règles si le code diffère
        try {
          await bRef.update({
            'departureStatus': 'confirmed',
            'departureConfirmedAt': FieldValue.serverTimestamp(),
            'confirmedAttempt': '$used',
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } on FirebaseException catch (e) {
          if (e.code != 'permission-denied') rethrow;
          final remaining = _maxAttempts - (used + 1);
          if (remaining <= 0) {
            await _lock(bRef);
            throw const AppException(
              'Trop de tentatives erronées : le code est désormais bloqué.',
            );
          }
          throw AppException(
            'Code incorrect. Il reste $remaining essai${remaining > 1 ? 's' : ''}.',
          );
        }
      });

  Future<void> _lock(DocumentReference<Map<String, dynamic>> bRef) async {
    try {
      await bRef.update({
        'departureStatus': 'locked',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Le blocage effectif est déjà garanti par les règles (5 tentatives).
    }
  }
}

final bookingRepositoryProvider = Provider<BookingRepository>(
  (ref) => BookingRepository(
    ref.watch(firestoreProvider),
    ref.watch(firebaseAuthProvider),
  ),
);

final myBookingsProvider = StreamProvider.autoDispose<List<Booking>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(bookingRepositoryProvider).watchForPassenger(uid);
});

final bookingProvider = StreamProvider.autoDispose.family<Booking?, String>(
  (ref, id) => ref.watch(bookingRepositoryProvider).watch(id),
);

/// Demande éventuelle de l'utilisateur connecté sur un trajet donné.
final myBookingForRideProvider = StreamProvider.autoDispose
    .family<Booking?, String>((ref, rideId) {
      final uid = ref.watch(currentUidProvider);
      if (uid == null) return Stream.value(null);
      return ref
          .watch(bookingRepositoryProvider)
          .watch(BookingRepository.idFor(rideId, uid));
    });

final rideRequestsProvider = StreamProvider.autoDispose
    .family<List<Booking>, String>((ref, rideId) {
      final uid = ref.watch(currentUidProvider);
      if (uid == null) return Stream.value(const []);
      return ref.watch(bookingRepositoryProvider).watchForRide(rideId, uid);
    });

final pendingRequestsCountProvider = StreamProvider.autoDispose<int>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(0);
  return ref
      .watch(bookingRepositoryProvider)
      .watchPendingCountForDriver(uid);
});

final departureCodeProvider = StreamProvider.autoDispose
    .family<DepartureCode?, String>(
      (ref, bookingId) =>
          ref.watch(bookingRepositoryProvider).watchDepartureCode(bookingId),
    );
