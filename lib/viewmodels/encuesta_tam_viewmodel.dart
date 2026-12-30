import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/models/encuesta_tam.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/services/encuesta_tam_service.dart';

class EncuestaTamViewModel extends ChangeNotifier {
  EncuestaTamViewModel(this._service, this._auth, {String? Function()? rol})
    : _rol = rol ?? (() => null);

  final EncuestaTamService _service;
  final AuthService _auth;
  final String? Function() _rol;

  final Map<String, int> respuestas = {};
  bool _guardando = false;
  bool get guardando => _guardando;
  bool _yaRespondio = false;
  bool get yaRespondio => _yaRespondio;

  bool get completa => Tam.preguntas.every((p) => respuestas[p.id] != null);

  /// Usuario al que pertenecen [respuestas]. El ViewModel vive mientras la
  /// app está abierta: si entra otra persona, no debe ver lo marcado antes.
  String? _uid;

  Future<void> cargar() async {
    final uid = _auth.currentUid;
    if (uid != _uid) {
      _uid = uid;
      respuestas.clear();
      _yaRespondio = false;
      notifyListeners();
    }
    if (uid == null) return;
    // El formulario siempre empieza en blanco; solo se avisa si la persona
    // ya respondió este mes (una nueva respuesta reemplaza la anterior).
    respuestas.clear();
    try {
      _yaRespondio = await _service.mia(uid) != null;
    } catch (_) {}
    notifyListeners();
  }

  void responder(String preguntaId, int valor) {
    respuestas[preguntaId] = valor;
    notifyListeners();
  }

  /// Retorna el error o null.
  Future<String?> enviar() async {
    if (!completa) return 'Responde todas las preguntas.';
    final uid = _auth.currentUid;
    if (uid == null) return 'Inicia sesión de nuevo.';
    _guardando = true;
    notifyListeners();
    try {
      await _service.guardar(
        uid: uid,
        rol: _rol() ?? '',
        respuestas: Map.of(respuestas),
      );
      _yaRespondio = true;
      respuestas.clear(); // se desmarca todo al enviar
      return null;
    } catch (_) {
      return 'No se pudo guardar. Intenta de nuevo.';
    } finally {
      _guardando = false;
      notifyListeners();
    }
  }
}
