import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Erreur métier présentable à l'utilisateur, en français (F-02, NFR-03).
class AppException implements Exception {
  const AppException(this.message, {this.isNetwork = false});

  final String message;

  /// Vrai si l'action a peut-être échoué à cause du réseau : l'interface doit
  /// alors inviter à vérifier l'état réel avant de réessayer (T-14).
  final bool isNetwork;

  static const network = AppException(
    'Connexion impossible. Vérifiez votre réseau : l’action n’a peut-être pas '
    'été enregistrée. L’état affiché sera mis à jour automatiquement.',
    isNetwork: true,
  );

  @override
  String toString() => message;

  /// Convertit n'importe quelle erreur en message clair.
  static AppException from(Object error) {
    if (error is AppException) return error;
    if (error is TimeoutException) return network;
    if (error is FirebaseAuthException) return _auth(error);
    if (error is FirebaseFunctionsException) return _functions(error);
    if (error is FirebaseException) return _firebase(error);
    return const AppException(
      'Une erreur inattendue est survenue. Réessayez dans un instant.',
    );
  }

  static AppException _auth(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return const AppException(
          'Cette adresse e-mail est déjà utilisée. Connectez-vous ou '
          'réinitialisez votre mot de passe.',
        );
      case 'invalid-email':
        return const AppException('Adresse e-mail invalide.');
      case 'weak-password':
        return const AppException('Mot de passe trop faible.');
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
        return const AppException('E-mail ou mot de passe incorrect.');
      case 'user-disabled':
        return const AppException('Ce compte a été désactivé.');
      case 'too-many-requests':
        return const AppException(
          'Trop de tentatives. Patientez quelques minutes avant de réessayer.',
        );
      case 'network-request-failed':
        return network;
      default:
        return AppException(
          'Authentification impossible (${e.code}). Réessayez.',
        );
    }
  }

  static AppException _functions(FirebaseFunctionsException e) {
    switch (e.code) {
      case 'unavailable':
      case 'deadline-exceeded':
        return network;
      case 'unauthenticated':
        return const AppException('Votre session a expiré. Reconnectez-vous.');
      case 'internal':
        return const AppException(
          'Le serveur a rencontré un problème. Réessayez plus tard.',
        );
      case 'not-found':
        if ((e.message ?? '').toUpperCase() == 'NOT_FOUND') {
          return const AppException(
            'Service serveur introuvable : les Cloud Functions ne sont pas '
            'déployées (voir README).',
          );
        }
        return AppException(e.message ?? 'Élément introuvable.');
      default:
        // Les Cloud Functions de Tawsila renvoient des messages en français.
        return AppException(e.message ?? 'Action refusée.');
    }
  }

  static AppException _firebase(FirebaseException e) {
    switch (e.code) {
      case 'permission-denied':
        return const AppException('Accès refusé.');
      case 'unavailable':
      case 'deadline-exceeded':
        return network;
      case 'not-found':
        return const AppException('Élément introuvable.');
      case 'failed-precondition':
        return const AppException(
          'Requête indisponible : un index Firestore est manquant '
          '(firebase deploy --only firestore:indexes).',
        );
      default:
        return AppException(e.message ?? 'Erreur Firebase (${e.code}).');
    }
  }
}
