import 'package:firebase_auth/firebase_auth.dart';

/// Mensajes de Firebase Authentication en español y en palabras simples.
/// (Firebase los devuelve en inglés.)
class MensajesError {
  static String auth(FirebaseAuthException e) => switch (e.code) {
    'email-already-in-use' => 'Ese correo ya tiene una cuenta. Inicia sesión.',
    'invalid-email' => 'El correo no es válido. Revísalo.',
    'weak-password' => 'La contraseña es muy corta: usa al menos 6 caracteres.',
    'user-not-found' ||
    'wrong-password' ||
    'invalid-credential' => 'Correo o contraseña incorrectos.',
    'user-disabled' =>
      'Esta cuenta está desactivada. Habla con la administración.',
    'too-many-requests' => 'Demasiados intentos. Espera unos minutos.',
    'network-request-failed' =>
      'Sin conexión. Revisa tu internet e intenta de nuevo.',
    'operation-not-allowed' => 'Este tipo de ingreso no está habilitado.',
    _ => 'No se pudo completar. Intenta de nuevo.',
  };
}
