import 'package:flutter/foundation.dart';
import 'dart:async';
import 'package:alimentaperu_app/data/algorithm/motor_reglas_menu.dart';
import 'package:alimentaperu_app/data/repositories/inventario_repository.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/services/gemini_menu_service.dart';

class ResultadoSugerencia {
  final List<SugerenciaMenu> sugerencias;

  /// Insumos próximos a vencer (se muestran aunque ningún plato los use).
  final List<InsumoDisponible> porVencer;

  /// Todo el stock disponible (para precargar cantidades y unidades).
  final List<InsumoDisponible> stock;

  /// Por qué se usó el motor local en vez de Gemini; null si respondió la IA.
  final String? motivoRespaldo;

  const ResultadoSugerencia(
    this.sugerencias, {
    this.motivoRespaldo,
    this.porVencer = const [],
    this.stock = const [],
  });

  bool get usoRespaldo => motivoRespaldo != null;
}

/// RF-05: pide la sugerencia a Gemini con un tiempo máximo de 3,5 s y, si no
/// hay conexión, tarda, falla o no propone nada válido, usa el motor local.
class SugerenciaMenuRepository {
  SugerenciaMenuRepository({
    required InventarioRepository inventario,
    required ConnectivityService connectivity,
    GeneradorMenuIA? ia,
    this.timeout = const Duration(seconds: 20),
    this.pausaTrasFalla = const Duration(minutes: 2),
    this.pausaTrasDemora = const Duration(minutes: 1),
    DateTime Function()? ahora,
  }) : _inventario = inventario,
       _connectivity = connectivity,
       _ia = ia,
       _ahora = ahora ?? DateTime.now;

  final InventarioRepository _inventario;
  final ConnectivityService _connectivity;

  /// Null cuando la IA está desactivada (p. ej. al usar el emulador).
  final GeneradorMenuIA? _ia;
  final Duration timeout;

  /// Tras un error de la IA se usa directo el motor local durante este
  /// tiempo, para no hacer esperar a la usuaria en cada intento (p. ej. un
  /// APK que App Check rechaza). Tras una demora la pausa es más corta.
  final Duration pausaTrasFalla;
  final Duration pausaTrasDemora;
  final DateTime Function() _ahora;
  DateTime? _iaPausadaHasta;
  String? _ultimoMotivo;

  /// Explicación corta de por qué no respondió la IA.
  static String motivoDeError(Object e) {
    final t = e.toString().toLowerCase();
    if (t.contains('has not been used') ||
        t.contains('it is disabled') ||
        t.contains('service_disabled')) {
      return 'La IA no está activada en Firebase (falta habilitar '
          'Firebase AI Logic)';
    }
    if (t.contains('app check') ||
        t.contains('appcheck') ||
        t.contains('permission') ||
        t.contains('403') ||
        t.contains('unauthenticated')) {
      return 'La IA no está autorizada en este teléfono';
    }
    if (t.contains('quota') || t.contains('429') || t.contains('exhausted')) {
      return 'La IA está ocupada en este momento';
    }
    if (t.contains('network') ||
        t.contains('socket') ||
        t.contains('unavailable') ||
        t.contains('host')) {
      return 'La conexión con la IA falló';
    }
    return 'La IA no está disponible por ahora';
  }

  Future<ResultadoSugerencia> sugerir({DateTime? hoy}) async {
    final stock = InsumoDisponible.desdeLotes(
      await _inventario.obtenerLotes(),
      hoy ?? DateTime.now(),
    );
    if (stock.isEmpty) return const ResultadoSugerencia([]);
    final porVencer = MotorReglasMenu.porVencer(stock);

    String? motivo;
    if (_ia == null) {
      motivo = 'Sugerencia automática desactivada';
    } else if (_iaPausadaHasta != null && _ahora().isBefore(_iaPausadaHasta!)) {
      motivo = _ultimoMotivo ?? 'La IA no está disponible por ahora';
    } else if (!await _connectivity.isOnline) {
      motivo = 'Sin conexión';
    } else {
      try {
        final ia = await _ia.sugerir(stock).timeout(timeout);
        _iaPausadaHasta = null;
        _ultimoMotivo = null;
        if (ia.isNotEmpty) {
          return ResultadoSugerencia(ia, porVencer: porVencer, stock: stock);
        }
        motivo = 'La IA no propuso platos con el stock actual';
      } on TimeoutException {
        debugPrint('IA: Gemini tardó más de ${timeout.inSeconds} s');
        _iaPausadaHasta = _ahora().add(pausaTrasDemora);
        motivo = _ultimoMotivo = 'La IA tardó más de ${timeout.inSeconds} s';
      } catch (e) {
        // El error real queda en Sincronización → Diagnóstico.
        debugPrint('IA: Gemini falló ($e)');
        _iaPausadaHasta = _ahora().add(pausaTrasFalla);
        motivo = _ultimoMotivo = motivoDeError(e);
      }
    }
    return ResultadoSugerencia(
      MotorReglasMenu.sugerir(stock),
      motivoRespaldo: motivo,
      porVencer: porVencer,
      stock: stock,
    );
  }
}
