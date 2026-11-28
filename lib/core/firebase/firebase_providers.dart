import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../errors/app_exception.dart';

/// Région des Cloud Functions (doit correspondre à `functions/src/index.ts`).
const kFunctionsRegion = 'europe-west1';

final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);

final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

final functionsProvider = Provider<FirebaseFunctions>(
  (ref) => FirebaseFunctions.instanceFor(region: kFunctionsRegion),
);

/// Injecté dans `main.dart`.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider non injecté'),
);

final cloudApiProvider = Provider<CloudApi>(
  (ref) => CloudApi(ref.watch(functionsProvider)),
);

/// Appels aux Cloud Functions (logique serveur de confiance, RG-12).
///
/// Toutes les fonctions côté serveur sont idempotentes : en cas de coupure
/// réseau, l'utilisateur peut réessayer sans risque de double attribution
/// (RG-14, NFR-09).
class CloudApi {
  CloudApi(this._functions);

  final FirebaseFunctions _functions;

  static const _timeout = Duration(seconds: 25);

  Future<Map<String, dynamic>> call(
    String name, [
    Map<String, dynamic> data = const {},
  ]) async {
    try {
      final result = await _functions
          .httpsCallable(
            name,
            options: HttpsCallableOptions(timeout: _timeout),
          )
          .call<Object?>(data)
          .timeout(_timeout + const Duration(seconds: 5));
      final value = result.data;
      if (value is Map<Object?, Object?>) {
        return value.map((k, v) => MapEntry(k.toString(), v));
      }
      return const {};
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
