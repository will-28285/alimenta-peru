import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/models/cocinera_model.dart';
import 'package:alimentaperu_app/data/models/menu_registrado_model.dart';
import 'package:alimentaperu_app/data/repositories/inventario_repository.dart';
import 'package:alimentaperu_app/data/services/cocinera_service.dart';

class RegistroMenuViewModel extends ChangeNotifier {
  RegistroMenuViewModel(this._repository, this._cocineras);

  final InventarioRepository _repository;
  final CocineraService _cocineras;

  bool _guardando = false;
  bool get guardando => _guardando;

  Stream<List<CocineraModel>> cocinerasStream() => _cocineras.cocinerasStream();
  Stream<List<MenuRegistradoModel>> historialRecienteStream() =>
      _repository.historialMenusStream();

  Future<String?> guardarMenu({
    required List<Map<String, dynamic>> insumos,
    required String plato,
    required String cocinera,
    required num raciones,
    required DateTime fechaMenu,
  }) async {
    _guardando = true;
    notifyListeners();
    try {
      final error = await _repository.registrarMenuConFifo(
        insumos: insumos,
        plato: plato,
        cocinera: cocinera,
        raciones: raciones,
        fechaMenu: fechaMenu,
      );
      return error;
    } catch (_) {
      return 'Error al guardar';
    } finally {
      _guardando = false;
      notifyListeners();
    }
  }
}
