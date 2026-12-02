import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../../core/utils/async_value_x.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/user_profile.dart';

/// Profil privé (`users`) + profil public sans coordonnées
/// (`public_profiles`) — F-03, F-04, NFR-04.
class ProfileRepository {
  ProfileRepository(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _db.collection('users').doc(uid);

  DocumentReference<Map<String, dynamic>> _public(String uid) =>
      _db.collection('public_profiles').doc(uid);

  Stream<UserProfile?> watchProfile(String uid) => _user(
    uid,
  ).snapshots().map((s) => s.exists ? UserProfile.fromDoc(s) : null);

  Stream<PublicProfile?> watchPublicProfile(String uid) => _public(
    uid,
  ).snapshots().map((s) => s.exists ? PublicProfile.fromDoc(s) : null);

  /// Écrit les deux documents de manière atomique. Opération idempotente :
  /// la répéter après une coupure réseau ne crée pas de doublon.
  Future<void> saveProfile({
    required String uid,
    required String email,
    required String firstName,
    required String lastName,
    required String governorate,
    required String city,
    required String phone,
    required bool isNew,
  }) async {
    final batch = _db.batch();
    final now = FieldValue.serverTimestamp();
    final fullName = '${firstName.trim()} ${lastName.trim()}'.trim();
    batch.set(_user(uid), {
      'firstName': firstName.trim(),
      'lastName': lastName.trim(),
      'governorate': governorate,
      'city': city,
      'phone': phone,
      'email': email,
      'updatedAt': now,
      if (isNew) 'createdAt': now,
    }, SetOptions(merge: true));
    batch.set(_public(uid), {
      'displayName': UserProfile.publicNameFrom(
        firstName.trim(),
        lastName.trim(),
      ),
      'city': city,
      'updatedAt': now,
      if (isNew) 'createdAt': now,
    }, SetOptions(merge: true));
    // Les coordonnées sont copiées dans bookings/{id}/private/*Contact lors de
    // la demande / l'acceptation : on met ces copies à jour en même temps que
    // le profil, pour que l'autre participant voie le nouveau numéro.
    if (!isNew) {
      try {
        final asPassenger = await _db
            .collection('bookings')
            .where('passengerId', isEqualTo: uid)
            .get();
        for (final d in asPassenger.docs) {
          final st = d.data()['status'];
          if (st == 'pending' || st == 'accepted') {
            batch.set(d.reference.collection('private').doc('passengerContact'), {
              'name': fullName,
              'phone': phone,
              'passengerId': uid,
            });
          }
        }
        final asDriver = await _db
            .collection('bookings')
            .where('driverId', isEqualTo: uid)
            .get();
        for (final d in asDriver.docs) {
          if (d.data()['status'] == 'accepted') {
            batch.set(d.reference.collection('private').doc('driverContact'), {
              'name': fullName,
              'phone': phone,
              'driverId': uid,
            });
          }
        }
      } catch (_) {
        // Hors ligne : le profil est enregistré, les copies seront mises à
        // jour à la prochaine modification.
      }
    }
    try {
      await batch.commit().timeout(const Duration(seconds: 20));
    } catch (e) {
      throw AppException.from(e);
    }
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(firestoreProvider)),
);

/// Profil de l'utilisateur connecté (`null` s'il n'est pas encore créé).
final currentProfileProvider = StreamProvider<UserProfile?>((ref) {
  final user = ref.watch(authStateProvider).dataOrNull;
  if (user == null) return Stream.value(null);
  return ref.watch(profileRepositoryProvider).watchProfile(user.uid);
});

final publicProfileProvider = StreamProvider.autoDispose
    .family<PublicProfile?, String>(
      (ref, uid) =>
          ref.watch(profileRepositoryProvider).watchPublicProfile(uid),
    );
