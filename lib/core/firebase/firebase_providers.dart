import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../errors/app_exception.dart';

final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);

final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

/// Injecté dans `main.dart`.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider non injecté'),
);

/// Exécute une opération Firestore (transaction, écriture…) avec délai
/// maximal et conversion de toute erreur en [AppException] lisible.
///
/// Mode Spark (gratuit, sans Cloud Functions) : la logique métier s'exécute
/// dans l'application via des transactions ; les règles Firestore valident
/// chaque écriture côté serveur.
Future<T> guardOp<T>(
  Future<T> Function() action, {
  Duration timeout = const Duration(seconds: 25),
}) async {
  try {
    return await action().timeout(timeout);
  } catch (e) {
    throw AppException.from(e);
  }
}

/// Exécute une transaction Firestore dont le corps vérifie les conditions
/// métier (en lecture) avant d'écrire. Une [AppException] levée par une
/// vérification est renvoyée telle quelle à l'appelant, sans écriture.
Future<void> runChecked(
  FirebaseFirestore db,
  Future<void> Function(Transaction tx) body,
) async {
  AppException? failure;
  await db.runTransaction<void>((tx) async {
    try {
      await body(tx);
    } on AppException catch (e) {
      failure = e;
    }
  });
  final f = failure;
  if (f != null) throw f;
}
