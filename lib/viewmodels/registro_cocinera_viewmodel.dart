import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/models/cocinera_model.dart';
import 'package:alimentaperu_app/data/services/cocinera_service.dart';

class RegistroCocineraViewModel extends ChangeNotifier {
  RegistroCocineraViewModel(this._cocineras);

  final CocineraService _cocineras;

  Stream<List<CocineraModel>> cocinerasStream() => _cocineras.cocinerasStream();

  Future<void> registrar({
    required String comedor,
    required String nombre,
    required String apellido,
    required int edad,
  }) {
    return _cocineras.registrar(
      comedor: comedor,
      nombre: nombre,
      apellido: apellido,
      edad: edad,
    );
  }

  Future<void> eliminar(String id) => _cocineras.eliminar(id);
}
