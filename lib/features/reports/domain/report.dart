import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/utils/firestore_parsing.dart';

enum ReportTargetType { user, ride }

enum ReportStatus { open, reviewing, closed }

/// Catégories de signalement (F-23).
const Map<String, String> kReportCategories = {
  'no_show': 'Absence au rendez-vous',
  'behavior': 'Comportement inapproprié',
  'safety': 'Conduite dangereuse / sécurité',
  'fraud': 'Arnaque ou fausse annonce',
  'payment': 'Litige sur la contribution',
  'other': 'Autre',
};

class Report {
  const Report({
    required this.id,
    required this.reporterId,
    required this.targetType,
    required this.targetId,
    required this.targetLabel,
    required this.category,
    required this.description,
    required this.status,
    this.adminNote,
    this.createdAt,
    this.reviewedAt,
  });

  final String id;
  final String reporterId;
  final ReportTargetType targetType;
  final String targetId;
  final String targetLabel;
  final String category;
  final String description;
  final ReportStatus status;
  final String? adminNote;
  final DateTime? createdAt;
  final DateTime? reviewedAt;

  String get categoryLabel => kReportCategories[category] ?? category;

  static ReportStatus statusFrom(String s) => switch (s) {
    'reviewing' => ReportStatus.reviewing,
    'closed' => ReportStatus.closed,
    _ => ReportStatus.open,
  };

  factory Report.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Report(
      id: doc.id,
      reporterId: readString(d['reporterId']),
      targetType: readString(d['targetType']) == 'ride'
          ? ReportTargetType.ride
          : ReportTargetType.user,
      targetId: readString(d['targetId']),
      targetLabel: readString(d['targetLabel']),
      category: readString(d['category'], 'other'),
      description: readString(d['description']),
      status: statusFrom(readString(d['status'], 'open')),
      adminNote: d['adminNote'] as String?,
      createdAt: readDate(d['createdAt']),
      reviewedAt: readDate(d['reviewedAt']),
    );
  }
}
