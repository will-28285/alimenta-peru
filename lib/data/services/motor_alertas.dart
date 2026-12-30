import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:alimentaperu_app/data/algorithm/detector_quiebres.dart';
import 'package:alimentaperu_app/data/algorithm/maquina_alertas.dart';
import 'package:alimentaperu_app/data/algorithm/proyeccion_dra.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/ml/predictor_consumo.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';
import 'package:alimentaperu_app/data/repositories/inventario_repository.dart';
import 'package:alimentaperu_app/data/services/notificacion_service.dart';
import 'package:alimentaperu_app/data/sync/escritor_local.dart';

class ResultadoEvaluacion {
  final List<ProyeccionDra> proyecciones;
  final List<AlertaModel> alertasAbiertas;
  final List<DecisionAlerta> decisiones;
  final List<QuiebreModel> quiebres;
  final DateTime calculadoEn;
  final Map<String, num> metricasModelo;

  const ResultadoEvaluacion({
    required this.proyecciones,
    required this.alertasAbiertas,
    required this.decisiones,
    required this.quiebres,
    required this.calculadoEn,
    this.metricasModelo = const {},
  });
}

/// RF-04: evalúa el riesgo de desabastecimiento y gestiona las alertas.
///
/// Corre en el teléfono, con o sin conexión: al cambiar el inventario
/// (menú, salida, ingreso), cada 30 minutos con la app abierta y en la
/// tarea en segundo plano. Guarda alertas, quiebres y predicciones en la
/// base local; el SyncEngine los sube a la nube.
class MotorAlertas {
  MotorAlertas({
    required InventarioRepository inventario,
    required EscritorLocal escritor,
    required Future<PredictorConsumo> Function() predictor,
    required Future<ConfigAlertas> Function() config,
    NotificadorAlertas? notificador,
    DateTime Function()? ahora,
  }) : _inventario = inventario,
       _escritor = escritor,
       _predictor = predictor,
       _config = config,
       _notificador = notificador,
       _ahora = ahora ?? DateTime.now;

  final InventarioRepository _inventario;
  final EscritorLocal _escritor;
  final Future<PredictorConsumo> Function() _predictor;
  final Future<ConfigAlertas> Function() _config;
  final NotificadorAlertas? _notificador;
  final DateTime Function() _ahora;

  final _resultados = StreamController<ResultadoEvaluacion>.broadcast();
  Stream<ResultadoEvaluacion> get resultados => _resultados.stream;
  ResultadoEvaluacion? _ultimo;
  ResultadoEvaluacion? get ultimo => _ultimo;

  Future<ResultadoEvaluacion>? _enCurso;
  bool _repetir = false;
  StreamSubscription<String>? _sub;
  Timer? _debounce;
  Timer? _periodico;

  // Un menú o salida nuevos cambian Menues/Salidas; un ingreso o una
  // descarga, Productos. Los descuentos confirmados no cambian el riesgo.
  static const _disparadores = {
    Collections.productos,
    Collections.menues,
    Collections.salidas,
  };

  /// Reevalúa cuando cambia el inventario (agrupando cambios seguidos).
  void iniciar() {
    _sub ??= _escritor.almacen.cambios
        .where(_disparadores.contains)
        .listen((_) => _programar());
    _periodico ??= Timer.periodic(
      const Duration(minutes: 30),
      (_) => _programar(),
    );
  }

  void _programar() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 5), () async {
      try {
        await evaluar();
      } catch (e) {
        debugPrint('Motor de alertas: $e');
      }
    });
  }

  void detener() {
    _sub?.cancel();
    _sub = null;
    _periodico?.cancel();
    _periodico = null;
    _debounce?.cancel();
  }

  /// Una evaluación completa. Si ya hay una en curso, se repite al terminar
  /// para no perder un cambio que llegó a la mitad.
  Future<ResultadoEvaluacion> evaluar() {
    if (_enCurso != null) {
      _repetir = true;
      return _enCurso!;
    }
    final f = _evaluar().whenComplete(() {
      _enCurso = null;
      if (_repetir) {
        _repetir = false;
        _programar();
      }
    });
    _enCurso = f;
    return f;
  }

  Future<List<AlertaModel>> alertasLocales() async => [
    for (final d in await _escritor.almacen.todos(
      Collections.alertasPrediccion,
    ))
      AlertaModel.fromMap(d.id, d.data),
  ];

  Future<List<QuiebreModel>> quiebresLocales() async => [
    for (final d in await _escritor.almacen.todos(Collections.quiebresStock))
      QuiebreModel.fromMap(d.id, d.data),
  ];

  Future<ResultadoEvaluacion> _evaluar() async {
    final reloj = Stopwatch()..start();
    final ahora = _ahora();
    final predictor = await _predictor();
    final motor = MotorProyeccionDra(
      predictor: predictor,
      config: await _config(),
    );
    final consumos = await _inventario.obtenerConsumosDesde(
      ahora.subtract(Duration(days: motor.ventanaHistoriaDias)),
    );
    final proyecciones = motor.calcular(
      lotes: await _inventario.obtenerLotes(),
      consumos: consumos,
      ahora: ahora,
    );

    // Una alerta abierta por insumo. Si dos teléfonos abrieron la misma
    // alerta sin conexión en días distintos, se conserva la más antigua.
    final alertas = await alertasLocales();
    final abiertas = <String, AlertaModel>{};
    final decisiones = <DecisionAlerta>[];
    final ordenadas = alertas.where((a) => a.abierta).toList()
      ..sort((a, b) => (a.fecha ?? ahora).compareTo(b.fecha ?? ahora));
    for (final a in ordenadas) {
      final k = '${a.producto}|${a.unidad}';
      if (abiertas.containsKey(k)) {
        decisiones.add(
          DecisionAlerta(
            a.copyWith(
              estado: EstadoAlerta.resuelta,
              resueltaEn: ahora,
              actualizadaEn: ahora,
            ),
            EventoAlerta.resolucion,
          ),
        );
      } else {
        abiertas[k] = a;
      }
    }

    final vistas = <String>{};
    for (final p in proyecciones) {
      vistas.add(p.clave);
      final d = MaquinaAlertas.evaluar(abiertas[p.clave], p, ahora);
      if (d != null) decisiones.add(d);
    }
    // Insumo sin lotes ni consumo en la ventana: ya no hay riesgo que medir.
    for (final e in abiertas.entries) {
      if (vistas.contains(e.key)) continue;
      decisiones.add(
        DecisionAlerta(
          e.value.copyWith(
            estado: EstadoAlerta.resuelta,
            resueltaEn: ahora,
            actualizadaEn: ahora,
          ),
          EventoAlerta.resolucion,
        ),
      );
    }

    final porId = {for (final a in alertas) a.id: a};
    final escrituras = <EscrituraLocal>[];
    for (final d in decisiones) {
      porId[d.alerta.id] = d.alerta;
      escrituras.add(
        EscrituraLocal(
          Collections.alertasPrediccion,
          d.alerta.id,
          d.alerta.toMap(),
        ),
      );
    }

    final quiebres = await _detectarQuiebres(
      proyecciones,
      consumos.map((c) => (clave: '${c.producto}|${c.unidad}', fecha: c.fecha)),
      porId.values.toList(),
      ahora,
    );
    for (final q in quiebres) {
      escrituras.add(
        EscrituraLocal(Collections.quiebresStock, q.id, q.toMap()),
      );
    }
    escrituras.addAll(await _predicciones(proyecciones, ahora));

    // La pantalla recibe el resultado ya; guardar y notificar va después.
    final r = ResultadoEvaluacion(
      proyecciones: proyecciones,
      alertasAbiertas: porId.values.where((a) => a.abierta).toList(),
      decisiones: decisiones,
      quiebres: quiebres,
      calculadoEn: ahora,
      metricasModelo: predictor.metricas,
    );
    _ultimo = r;
    if (!_resultados.isClosed) _resultados.add(r);

    await _escritor.escribirVarios(escrituras);
    await _escritor.almacen.guardarMeta(
      'ultima_evaluacion',
      '${ahora.millisecondsSinceEpoch}',
    );
    for (final d in decisiones) {
      if (d.notificar) await _notificar(d);
    }
    debugPrint(
      'Rendimiento: evaluación DRA ${reloj.elapsedMilliseconds} ms '
      '(${proyecciones.length} insumos, ${escrituras.length} escrituras)',
    );
    return r;
  }

  /// Un aviso por alerta y nivel, aunque se evalúe muchas veces.
  Future<void> _notificar(DecisionAlerta d) async {
    final n = _notificador;
    if (n == null) return;
    final clave = 'notif_${d.alerta.id}_${d.alerta.nivel}';
    final almacen = _escritor.almacen;
    if (await almacen.meta(clave) != null) return;
    try {
      await n.mostrar(d.alerta, d.evento);
      await almacen.guardarMeta(clave, '${_ahora().millisecondsSinceEpoch}');
    } catch (e) {
      debugPrint('Notificación: $e');
    }
  }

  Future<List<QuiebreModel>> _detectarQuiebres(
    List<ProyeccionDra> proyecciones,
    Iterable<({String clave, DateTime fecha})> consumos,
    List<AlertaModel> alertas,
    DateTime ahora,
  ) async {
    final ultimoConsumo = <String, DateTime>{};
    for (final c in consumos) {
      final previo = ultimoConsumo[c.clave];
      if (previo == null || c.fecha.isAfter(previo)) {
        ultimoConsumo[c.clave] = c.fecha;
      }
    }
    final ultimaEval = int.tryParse(
      await _escritor.almacen.meta('ultima_evaluacion') ?? '',
    );
    return DetectorQuiebres.evaluar(
      stockPorClave: {for (final p in proyecciones) p.clave: p.stockActual},
      ultimoConsumo: ultimoConsumo,
      abiertos: await quiebresLocales(),
      alertas: alertas,
      ahora: ahora,
      ultimaEvaluacion: ultimaEval == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(ultimaEval),
    );
  }

  /// La predicción de mañana, una sola vez por insumo y día, para
  /// compararla luego con el consumo real (RMSE y R² en producción).
  Future<List<EscrituraLocal>> _predicciones(
    List<ProyeccionDra> proyecciones,
    DateTime ahora,
  ) async {
    final manana = DateTime(ahora.year, ahora.month, ahora.day + 1);
    final dia = DateFormat('yyyyMMdd').format(manana);
    final ya = {
      for (final d in await _escritor.almacen.todos(
        Collections.prediccionesConsumo,
      ))
        d.id,
    };
    final r = <EscrituraLocal>[];
    for (final p in proyecciones) {
      if (p.consumoDiario <= 0) continue;
      final id = '${dia}_${p.producto}_${p.unidad}'.replaceAll('/', '-');
      if (ya.contains(id)) continue;
      r.add(
        EscrituraLocal(Collections.prediccionesConsumo, id, {
          'producto': p.producto,
          'unidad': p.unidad,
          'dia': Timestamp.fromDate(manana),
          'predicho': p.consumoProximoDia,
          'metodo': p.metodo,
          'creada_en': Timestamp.fromDate(ahora),
        }),
      );
    }
    return r;
  }

  /// La usuaria vio la alerta y está gestionando la reposición.
  Future<void> reconocer(AlertaModel a, String uid) async {
    final ahora = _ahora();
    await _escritor.escribir(
      coleccion: Collections.alertasPrediccion,
      docId: a.id,
      data: a
          .copyWith(
            estado: EstadoAlerta.reconocida,
            reconocidaPor: uid,
            reconocidaEn: ahora,
            actualizadaEn: ahora,
          )
          .toMap(),
    );
  }

  void dispose() {
    detener();
    _resultados.close();
  }
}
