import 'package:firebase_core/firebase_core.dart';

/// PLACEHOLDER: este archivo lo sobrescribe `flutterfire configure`.
/// Mientras no se ejecute, la app muestra una pantalla indicando que falta configurar Firebase.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => throw UnsupportedError(
        'Firebase no esta configurado. Ejecuta `flutterfire configure` en la raiz del proyecto.',
      );
}
