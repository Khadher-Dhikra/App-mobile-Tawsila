import 'package:flutter_riverpod/flutter_riverpod.dart';

extension AsyncValueX<T> on AsyncValue<T> {
  /// Valeur si disponible, sinon `null` (sans relancer l'erreur).
  T? get dataOrNull => switch (this) {
    AsyncData<T>(:final value) => value,
    _ => null,
  };
}
