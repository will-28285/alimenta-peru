import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:alimentaperu_app/data/mensajes_error.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';

class RegistroUsuarioViewModel extends ChangeNotifier {
  RegistroUsuarioViewModel(this._auth);

  final AuthService _auth;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  /// Llegó desde "Ingresar con Google" con una cuenta sin perfil: la sesión
  /// de Google ya está abierta y solo faltan los datos personales.
  bool _completarGoogle = false;
  bool get completarGoogle => _completarGoogle;
  String? get correoGoogle => _auth.currentUser?.email;

  /// Revisa si hay una sesión de Google sin perfil. Devuelve el nombre de la
  /// cuenta para prellenar el formulario, o null.
  String? prepararDesdeSesion() {
    final user = _auth.currentUser;
    _completarGoogle =
        user != null &&
        user.providerData.any((p) => p.providerId == 'google.com');
    notifyListeners();
    return _completarGoogle ? user!.displayName : null;
  }

  /// La persona eligió no completar el registro: se cierra la sesión.
  Future<void> cancelarGoogle() async {
    if (_completarGoogle) await _auth.signOut();
    _completarGoogle = false;
  }

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  /// Ley N.° 29733: sin aceptación expresa no se crea la cuenta.
  static const mensajeConsentimiento =
      'Para registrarte debes aceptar el uso de tus datos personales.';

  bool _sinConsentimiento(bool aceptaDatos) {
    if (aceptaDatos) return false;
    _errorMessage = mensajeConsentimiento;
    notifyListeners();
    return true;
  }

  Future<bool> registrar({
    required String nombre,
    required String apellido,
    required String dni,
    required String edad,
    required String email,
    required String password,
    required String? comedor,
    required bool aceptaDatos,
  }) async {
    if (_sinConsentimiento(aceptaDatos)) return false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _auth.registrar(
        email: email,
        password: password,
        nombre: nombre,
        apellido: apellido,
        dni: dni,
        edad: int.tryParse(edad.trim()) ?? 0,
        comedor: comedor,
      );
      return true;
    } on FirebaseAuthException catch (e) {
      _errorMessage = MensajesError.auth(e);
      return false;
    } catch (_) {
      _errorMessage = 'Ocurrió un error inesperado.';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Registro con la cuenta de Google: el correo sale de Google y los datos
  /// personales del formulario. Si el usuario cierra el selector devuelve
  /// false con [errorMessage] en null.
  Future<bool> registrarConGoogle({
    required String nombre,
    required String apellido,
    required String dni,
    required String edad,
    required String? comedor,
    required bool aceptaDatos,
  }) async {
    if (_sinConsentimiento(aceptaDatos)) return false;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final user = _completarGoogle && _auth.currentUser != null
          ? _auth.currentUser
          : (await _auth.signInWithGoogle())?.user;
      if (user == null) return false;

      if (await _auth.getRol(user.uid) != null) {
        _errorMessage =
            'Esta cuenta de Google ya está registrada. Inicia sesión.';
        await _auth.signOut();
        return false;
      }
      await _auth.crearPerfil(
        uid: user.uid,
        email: user.email ?? '',
        nombre: nombre,
        apellido: apellido,
        dni: dni,
        edad: int.tryParse(edad.trim()) ?? 0,
        comedor: comedor,
      );
      _completarGoogle = false;
      return true;
    } on FirebaseAuthException catch (e) {
      _errorMessage = e.code == 'network-request-failed'
          ? 'Sin conexión. Revisa tu internet e intenta de nuevo.'
          : 'No se pudo registrar con Google (${e.code}).';
      return false;
    } catch (_) {
      _errorMessage = 'No se pudo registrar con Google.';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
