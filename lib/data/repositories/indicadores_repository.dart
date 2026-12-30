import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:alimentaperu_app/data/algorithm/detector_quiebres.dart';
import 'package:alimentaperu_app/data/algorithm/indicadores_investigacion.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';
import 'package:alimentaperu_app/data/repositories/inventario_repository.dart';
import 'package:alimentaperu_app/data/services/actividad_service.dart';
import 'package:alimentaperu_app/data/services/alerta_service.dart';
import 'package:alimentaperu_app/data/services/configuracion_dra_service.dart';
import 'package:alimentaperu_app/data/services/encuesta_tam_service.dart';

/// Reúne los datos de los indicadores de la investigación (pre y
/// posprueba). El inventario, alertas, quiebres y conteos salen de la base
/// local; las operaciones sincronizadas, encuestas, actividad y
/// predicciones, de Firestore (son de todos los teléfonos).
class IndicadoresRepository {
  IndicadoresRepository({
    required InventarioRepository inventario,
    required AlertaService alertas,
    required AlmacenLocal almacen,
    required EncuestaTamService encuestas,
    required ActividadService actividad,
    required ConfiguracionDraService configuracion,
    FirebaseFirestore? firestore,
    DateTime Function()? ahora,
  }) : _inventario = inventario,
       _alertas = alertas,
       _almacen = almacen,
       _encuestas = encuestas,
       _actividad = actividad,
       _configuracion = configuracion,
       _db = firestore,
       _ahora = ahora ?? DateTime.now;

  final InventarioRepository _inventario;
  final AlertaService _alertas;
  final AlmacenLocal _almacen;
  final EncuestaTamService _encuestas;
  final ActividadService _actividad;
  final ConfiguracionDraService _configuracion;
  final FirebaseFirestore? _db;
  final DateTime Function() _ahora;

  FirebaseFirestore get _fs => _db ?? FirebaseFirestore.instance;

  /// Si una consulta remota falla (sin conexión), el indicador queda vacío
  /// en lugar de impedir el cálculo de los demás.
  Future<List<T>> _seguro<T>(Future<List<T>> Function() f, String que) async {
    try {
      return await f().timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('Indicadores ($que): $e');
      return [];
    }
  }

  Future<List<RegistroSync>> _syncOps(DateTime desde, DateTime hasta) async {
    final snap = await _fs
        .collection(Collections.syncOps)
        .where('creada_en', isGreaterThanOrEqualTo: Timestamp.fromDate(desde))
        .where('creada_en', isLessThan: Timestamp.fromDate(hasta))
        .get();
    return [
      for (final d in snap.docs)
        RegistroSync(
          d.data()['resultado'] as String? ?? '',
          (d.data()['creada_en'] as Timestamp).toDate(),
          d.data()['sincronizada_en'] is Timestamp
              ? (d.data()['sincronizada_en'] as Timestamp).toDate()
              : null,
        ),
    ];
  }

  Future<List<PrediccionGuardada>> _predicciones(
    DateTime desde,
    DateTime hasta,
  ) async {
    final snap = await _fs
        .collection(Collections.prediccionesConsumo)
        .where('dia', isGreaterThanOrEqualTo: Timestamp.fromDate(desde))
        .where('dia', isLessThan: Timestamp.fromDate(hasta))
        .get();
    return [
      for (final d in snap.docs)
        PrediccionGuardada(
          d.data()['producto'] as String? ?? '',
          d.data()['unidad'] as String? ?? 'kg',
          (d.data()['dia'] as Timestamp).toDate(),
          (d.data()['predicho'] as num?)?.toDouble() ?? 0,
          d.data()['metodo'] as String? ?? '',
        ),
    ];
  }

  Future<IndicadoresInvestigacion> calcular(
    DateTime desde,
    DateTime hasta,
  ) async {
    final consumoReal = <String, double>{};
    for (final c in await _inventario.obtenerConsumosDesde(desde)) {
      final k = CalculadoraIndicadores.claveConsumo(
        c.fecha,
        c.producto,
        c.unidad,
      );
      consumoReal[k] = (consumoReal[k] ?? 0) + c.cantidad;
    }
    final reloj = Stopwatch()..start();
    // Las consultas a la nube van a la vez; las locales no esperan a la red.
    final syncOps = _seguro(() => _syncOps(desde, hasta), 'sync_ops');
    final encuestas = _seguro(() => _encuestas.entre(desde, hasta), 'TAM');
    final actividad = _seguro(
      () => _actividad.entre(desde, hasta),
      'actividad',
    );
    final predicciones = _seguro(
      () => _predicciones(desde, hasta),
      'predicciones',
    );
    final predictor = await _configuracion.predictor();
    final r = CalculadoraIndicadores.calcular(
      desde: desde,
      hasta: hasta,
      ahora: _ahora(),
      syncOps: await syncOps,
      conteos: await _inventario.conteos(),
      quiebres: [
        for (final d in await _almacen.todos(Collections.quiebresStock))
          QuiebreModel.fromMap(d.id, d.data),
      ],
      alertas: await _alertas.todas(),
      salidas: await _inventario.salidasExtraordinarias(),
      lotes: await _inventario.obtenerLotes(),
      encuestas: await encuestas,
      actividad: await actividad,
      predicciones: await predicciones,
      consumoRealPorDia: consumoReal,
      metricasEntrenamiento: predictor.metricas,
    );
    debugPrint('Rendimiento: indicadores ${reloj.elapsedMilliseconds} ms');
    return r;
  }
}
