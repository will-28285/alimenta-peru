import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/models/conteo_model.dart';
import 'package:alimentaperu_app/data/repositories/inventario_repository.dart';

/// Conteo físico del almacén contra el registro de la app.
class ConteoFisicoViewModel extends ChangeNotifier {
  ConteoFisicoViewModel(this._repository);

  final InventarioRepository _repository;

  bool _guardando = false;
  bool get guardando => _guardando;

  Future<double> stockDigital(String producto, String unidad) =>
      _repository.stockDigital(producto, unidad);

  Future<List<ConteoModel>> historial() => _repository.conteos();

  /// Retorna el conteo guardado, o lanza [ArgumentError] con el mensaje.
  Future<ConteoModel> registrar({
    required String? producto,
    required String? unidad,
    required double? fisico,
    required bool ajustar,
  }) async {
    if (producto == null) throw ArgumentError('Elige el insumo.');
    if (unidad == null) throw ArgumentError('Elige la unidad.');
    if (fisico == null || fisico.isNaN || fisico < 0) {
      throw ArgumentError('Escribe la cantidad contada (0 o más).');
    }
    _guardando = true;
    notifyListeners();
    try {
      return await _repository.registrarConteo(
        producto: producto,
        unidad: unidad,
        fisico: fisico,
        ajustar: ajustar,
      );
    } finally {
      _guardando = false;
      notifyListeners();
    }
  }
}
