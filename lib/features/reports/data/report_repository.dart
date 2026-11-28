import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../domain/report.dart';

/// Signalements (F-23, F-24, RG-11).
class ReportRepository {
  ReportRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _reports =>
      _db.collection('reports');

  String newId() => _reports.doc().id;

  /// Création idempotente (identifiant généré avant l'envoi).
  Future<void> create({
    required String id,
    required String reporterId,
    required ReportTargetType targetType,
    required String targetId,
    required String targetLabel,
    required String category,
    required String description,
  }) async {
    try {
      await _reports
          .doc(id)
          .set({
            'reporterId': reporterId,
            'targetType': targetType.name,
            'targetId': targetId,
            'targetLabel': targetLabel,
            'category': category,
            'description': description.trim(),
            'status': 'open',
            'createdAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      // Nouvelle tentative après une coupure : le signalement a peut-être
      // déjà été enregistré (la règle « create » refuse alors l'écriture).
      if (await _alreadySaved(id, reporterId)) return;
      throw AppException.from(e);
    }
  }

  Future<bool> _alreadySaved(String id, String reporterId) async {
    try {
      final snap = await _reports.doc(id).get();
      return snap.exists && snap.data()?['reporterId'] == reporterId;
    } catch (_) {
      return false;
    }
  }

  /// Réservé aux administrateurs (règles Firestore).
  Stream<List<Report>> watchAll() => _reports
      .orderBy('createdAt', descending: true)
      .limit(200)
      .snapshots()
      .map((s) => s.docs.map(Report.fromDoc).toList());

  Future<void> review(String id, ReportStatus status, String note) async {
    try {
      await _reports
          .doc(id)
          .update({
            'status': status.name,
            'adminNote': note.trim(),
            'reviewedAt': FieldValue.serverTimestamp(),
          })
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw AppException.from(e);
    }
  }
}

final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => ReportRepository(ref.watch(firestoreProvider)),
);

final allReportsProvider = StreamProvider.autoDispose<List<Report>>(
  (ref) => ref.watch(reportRepositoryProvider).watchAll(),
);
