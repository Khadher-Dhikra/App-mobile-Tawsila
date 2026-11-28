import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/utils/firestore_parsing.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/booking.dart';

/// Réservations (F-15 à F-21) et code de départ (F-22).
///
/// Le client ne fait que lire : toutes les transitions d'état passent par les
/// Cloud Functions, qui utilisent des transactions (RG-07, RG-14).
class BookingRepository {
  BookingRepository(this._db, this._api);

  final FirebaseFirestore _db;
  final CloudApi _api;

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

  Future<void> request(String rideId) =>
      _api.call('requestBooking', {'rideId': rideId});

  Future<void> respond(String bookingId, {required bool accept}) =>
      _api.call('respondBooking', {'bookingId': bookingId, 'accept': accept});

  Future<void> cancel(String bookingId) =>
      _api.call('cancelBooking', {'bookingId': bookingId});

  Future<ContactInfo> contact(String bookingId) async {
    final r = await _api.call('getContact', {'bookingId': bookingId});
    return ContactInfo(
      name: readString(r['name']),
      phone: readString(r['phone']),
    );
  }

  /// Réussit si le code est validé, sinon lève une AppException
  /// dont le message indique le motif (code erroné, expiré, verrouillé…).
  Future<void> confirmDeparture(String bookingId, String code) => _api.call(
    'confirmDeparture',
    {'bookingId': bookingId, 'code': code.trim().toUpperCase()},
  );
}

final bookingRepositoryProvider = Provider<BookingRepository>(
  (ref) => BookingRepository(
    ref.watch(firestoreProvider),
    ref.watch(cloudApiProvider),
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
