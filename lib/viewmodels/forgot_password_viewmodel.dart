import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';

class ForgotPasswordViewModel extends ChangeNotifier {
  ForgotPasswordViewModel(this._auth);

  final AuthService _auth;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  Future<bool> enviarCorreo(String email) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _auth.sendPasswordReset(email);
      return true;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        _errorMessage = 'Este correo no está registrado';
      } else if (e.code == 'invalid-email') {
        _errorMessage = 'El formato del correo no es válido';
      } else {
        _errorMessage = 'Error al enviar el correo';
      }
      return false;
    } catch (_) {
      _errorMessage = 'Ocurrió un error inesperado';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
