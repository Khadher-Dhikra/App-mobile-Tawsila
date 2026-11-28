import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../domain/review.dart';

/// Avis (F-25, RG-13). L'admissibilité est vérifiée par les règles Firestore.
class ReviewRepository {
  ReviewRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _reviews =>
      _db.collection('reviews');

  Stream<List<Review>> watchForUser(String uid) => _reviews
      .where('targetUserId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => s.docs.map(Review.fromDoc).toList());

  Stream<bool> watchExists(String rideId, String authorId, String targetId) =>
      _reviews
          .doc(Review.idFor(rideId, authorId, targetId))
          .snapshots()
          .map((s) => s.exists);

  Future<void> create({
    required String rideId,
    required String authorId,
    required String authorName,
    required String targetUserId,
    required int rating,
    required String comment,
  }) async {
    try {
      await _reviews
          .doc(Review.idFor(rideId, authorId, targetUserId))
          .set({
            'rideId': rideId,
            'authorId': authorId,
            'authorName': authorName,
            'targetUserId': targetUserId,
            'rating': rating,
            'comment': comment.trim(),
            'createdAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      final existing = await _reviews
          .doc(Review.idFor(rideId, authorId, targetUserId))
          .get()
          .then((s) => s.exists)
          .catchError((Object _) => false);
      if (existing) {
        throw const AppException('Vous avez déjà laissé un avis pour ce trajet.');
      }
      final ex = AppException.from(e);
      if (ex.message == 'Accès refusé.') {
        throw const AppException(
          'Avis refusé : seuls les participants d’un trajet accepté et passé '
          'peuvent laisser un avis, une seule fois.',
        );
      }
      throw ex;
    }
  }
}

final reviewRepositoryProvider = Provider<ReviewRepository>(
  (ref) => ReviewRepository(ref.watch(firestoreProvider)),
);

final userReviewsProvider = StreamProvider.autoDispose
    .family<List<Review>, String>(
      (ref, uid) => ref.watch(reviewRepositoryProvider).watchForUser(uid),
    );

class ReviewKey {
  const ReviewKey(this.rideId, this.authorId, this.targetId);

  final String rideId;
  final String authorId;
  final String targetId;

  @override
  bool operator ==(Object other) =>
      other is ReviewKey &&
      other.rideId == rideId &&
      other.authorId == authorId &&
      other.targetId == targetId;

  @override
  int get hashCode => Object.hash(rideId, authorId, targetId);
}

final reviewExistsProvider = StreamProvider.autoDispose
    .family<bool, ReviewKey>(
      (ref, k) => ref
          .watch(reviewRepositoryProvider)
          .watchExists(k.rideId, k.authorId, k.targetId),
    );
