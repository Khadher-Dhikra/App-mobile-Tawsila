import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/firestore_parsing.dart';

/// Avis après un trajet admissible (F-25, RG-13) — fonctionnalité optionnelle.
class Review {
  const Review({
    required this.id,
    required this.rideId,
    required this.authorId,
    required this.authorName,
    required this.targetUserId,
    required this.rating,
    required this.comment,
    this.createdAt,
  });

  final String id;
  final String rideId;
  final String authorId;
  final String authorName;
  final String targetUserId;
  final int rating;
  final String comment;
  final DateTime? createdAt;

  /// Identifiant déterministe : un seul avis par auteur, cible et trajet.
  static String idFor(String rideId, String authorId, String targetId) =>
      '${rideId}_${authorId}_$targetId';

  factory Review.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Review(
      id: doc.id,
      rideId: readString(d['rideId']),
      authorId: readString(d['authorId']),
      authorName: readString(d['authorName'], 'Membre'),
      targetUserId: readString(d['targetUserId']),
      rating: readInt(d['rating']),
      comment: readString(d['comment']),
      createdAt: readDate(d['createdAt']),
    );
  }
}

class RatingSummary {
  const RatingSummary({required this.average, required this.count});

  final double average;
  final int count;

  static RatingSummary from(List<Review> reviews) {
    if (reviews.isEmpty) return const RatingSummary(average: 0, count: 0);
    final total = reviews.fold<int>(0, (s, r) => s + r.rating);
    return RatingSummary(average: total / reviews.length, count: reviews.length);
  }
}
