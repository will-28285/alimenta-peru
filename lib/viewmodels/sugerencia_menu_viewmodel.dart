import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/algorithm/motor_reglas_menu.dart';
import 'package:alimentaperu_app/data/repositories/sugerencia_menu_repository.dart';

/// RF-05: sugerencia de menús según el stock.
class SugerenciaMenuViewModel extends ChangeNotifier {
  SugerenciaMenuViewModel(this._repo);

  final SugerenciaMenuRepository _repo;

  bool _cargando = false;
  bool get cargando => _cargando;

  List<SugerenciaMenu> _sugerencias = [];
  List<SugerenciaMenu> get sugerencias => _sugerencias;

  List<InsumoDisponible> _porVencer = [];
  Map<String, InsumoDisponible> _stock = {};

  /// Stock disponible por insumo (de la última sugerencia).
  Map<String, InsumoDisponible> get stock => _stock;

  /// Insumos que vencen en 15 días o menos.
  List<InsumoDisponible> get porVencer => _porVencer;

  String? _aviso;

  /// Mensaje para la usuaria cuando se usó el respaldo local o no hubo datos.
  String? get aviso => _aviso;

  Future<void> sugerir() async {
    _cargando = true;
    _aviso = null;
    notifyListeners();
    try {
      final r = await _repo.sugerir();
      _sugerencias = r.sugerencias;
      _porVencer = r.porVencer;
      _stock = {for (final i in r.stock) i.nombre: i};
      if (r.sugerencias.isEmpty && r.porVencer.isNotEmpty) {
        _aviso =
            'Ningún plato del recetario se completa con el stock '
            'actual. Prioriza los insumos por vencer de la lista.';
      } else if (r.sugerencias.isEmpty) {
        _aviso = 'No hay insumos suficientes para sugerir un plato.';
      } else if (r.usoRespaldo) {
        _aviso = '${r.motivoRespaldo}: se usaron las reglas del comedor.';
      }
    } catch (_) {
      _sugerencias = [];
      _porVencer = [];
      _aviso = 'No se pudo leer el inventario. Intenta de nuevo.';
    } finally {
      _cargando = false;
      notifyListeners();
    }
  }
}
