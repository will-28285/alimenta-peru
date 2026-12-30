import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:alimentaperu_app/data/mensajes_error.dart';
import 'package:alimentaperu_app/data/roles.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';

class LoginViewModel extends ChangeNotifier {
  LoginViewModel(
    this._auth, {
    void Function(String uid, String rol)? alIniciarSesion,
    Future<void> Function()? alCerrarSesion,
  }) : _alIniciar = alIniciarSesion,
       _alCerrar = alCerrarSesion;

  final AuthService _auth;

  /// Arranca la sincronización, el motor de alertas y el registro de uso.
  final void Function(String uid, String rol)? _alIniciar;
  final Future<void> Function()? _alCerrar;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String _errorMessage = '';
  String get errorMessage => _errorMessage;

  /// Rol de la sesión actual; null si no hay sesión o aún no se cargó.
  String? _rol;
  String? get rol => _rol;

  User? get currentUser => _auth.currentUser;

  /// Nombre para el saludo. Firebase puede devolver el nombre vacío ('').
  String get nombreParaSaludo {
    final user = _auth.currentUser;
    final nombre = user?.displayName?.trim() ?? '';
    if (nombre.isNotEmpty) return nombre;
    final correo = user?.email?.split('@').first.trim() ?? '';
    return correo.isNotEmpty ? correo : 'Usuario';
  }

  /// Cuenta de Google sin perfil en la app: se completa el registro con la
  /// sesión de Google ya abierta (sin volver a elegir la cuenta).
  static const rutaCompletarRegistro = '/registro';

  bool puedeAcceder(String ruta) =>
      _rol != null && Roles.puedeAcceder(_rol!, ruta);

  /// Carga el rol de la sesión guardada y devuelve el panel que corresponde.
  Future<String> rutaSegunSesion() async {
    final user = _auth.currentUser;
    if (user == null) return '/login';
    try {
      final rol = await _auth.getRol(user.uid);
      if (rol == null) return '/login';
      _fijarRol(rol);
      return Roles.panelDe(_rol!);
    } catch (_) {
      return '/login';
    }
  }

  /// Devuelve la ruta del panel del rol, o null si falló (ver [errorMessage]).
  Future<String?> iniciarSesion(String email, String password) async {
    _isLoading = true;
    _errorMessage = '';
    notifyListeners();

    try {
      final credential = await _auth.signIn(email, password);
      final user = credential.user;
      if (user == null) {
        _errorMessage = 'Usuario no encontrado en la base de datos.';
        return null;
      }

      final rol = await _auth.getRol(user.uid);
      if (rol == null) {
        _errorMessage = 'Usuario no encontrado en la base de datos.';
        await _auth.signOut();
        return null;
      }
      _fijarRol(rol);
      return Roles.panelDe(_rol!);
    } on FirebaseAuthException catch (e) {
      // Mismo mensaje para correo y contraseña: no revela qué cuentas existen.
      if (const {
        'user-not-found',
        'wrong-password',
        'invalid-credential',
        'invalid-email',
      }.contains(e.code)) {
        _errorMessage = 'Correo o contraseña incorrectos.';
      } else if (e.code == 'network-request-failed') {
        _errorMessage = 'Sin conexión. Revisa tu internet e intenta de nuevo.';
      } else if (e.code == 'too-many-requests') {
        _errorMessage = 'Demasiados intentos. Espera unos minutos.';
      } else {
        _errorMessage = MensajesError.auth(e);
      }
    } catch (_) {
      _errorMessage = 'Ocurrió un error inesperado.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
    return null;
  }

  /// Devuelve la ruta del panel, o null si se canceló o falló (ver
  /// [errorMessage], vacío si el usuario cerró el selector de cuentas).
  Future<String?> iniciarSesionConGoogle() async {
    _isLoading = true;
    _errorMessage = '';
    notifyListeners();

    try {
      final credential = await _auth.signInWithGoogle();
      final user = credential?.user;
      if (user == null) return null;

      final rol = await _auth.getRol(user.uid);
      if (rol == null) return rutaCompletarRegistro;
      _fijarRol(rol);
      return Roles.panelDe(_rol!);
    } on FirebaseAuthException catch (e) {
      _errorMessage = e.code == 'network-request-failed'
          ? 'Sin conexión. Revisa tu internet e intenta de nuevo.'
          : 'No se pudo ingresar con Google (${e.code}).';
    } on GoogleSignInException catch (e) {
      // Con el código se distingue un problema de configuración (huella
      // SHA-1 no registrada en Firebase) de uno de red o de la cuenta.
      _errorMessage = 'No se pudo ingresar con Google (${e.code.name}).';
    } catch (e) {
      _errorMessage = 'No se pudo ingresar con Google.';
      debugPrint('Google: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
    return null;
  }

  void _fijarRol(String rol) {
    _rol = Roles.normalizar(rol);
    final uid = _auth.currentUid;
    if (uid != null) _alIniciar?.call(uid, _rol!);
    notifyListeners();
  }

  Future<void> cerrarSesion() async {
    await _alCerrar?.call();
    await _auth.signOut();
    _rol = null;
    notifyListeners();
  }
}
