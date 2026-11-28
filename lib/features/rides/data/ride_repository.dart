import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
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
    'fromCity': ?fromCity,
    'toCity': ?toCity,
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

class RideRepository {
  RideRepository(this._db, this._api);

  final FirebaseFirestore _db;
  final CloudApi _api;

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

  Future<void> create(String rideId, RideDraft draft) =>
      _api.call('createRide', {'rideId': rideId, ...draft.toPayload()});

  Future<void> update(String rideId, RideDraft draft) =>
      _api.call('updateRide', {'rideId': rideId, ...draft.toPayload()});

  Future<void> cancel(String rideId) =>
      _api.call('cancelRide', {'rideId': rideId});
}

final rideRepositoryProvider = Provider<RideRepository>(
  (ref) => RideRepository(
    ref.watch(firestoreProvider),
    ref.watch(cloudApiProvider),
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
