import 'dart:async';
import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/algorithm/dra_calculator.dart';
import 'package:alimentaperu_app/data/algorithm/proyeccion_dra.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';
import 'package:alimentaperu_app/data/services/configuracion_dra_service.dart';
import 'package:alimentaperu_app/data/services/motor_alertas.dart';

/// RF-04: alertas de desabastecimiento con el DRA efectivo.
class PrediccionDraViewModel extends ChangeNotifier {
  PrediccionDraViewModel(
    this._motor, {
    ConfiguracionDraService? configuracion,
    String? Function()? uid,
  }) : _configuracion = configuracion,
       _uid = uid ?? (() => null) {
    final previo = _motor.ultimo;
    if (previo != null) _aplicar(previo);
    _sub = _motor.resultados.listen((r) {
      _aplicar(r);
      notifyListeners();
    });
  }

  final MotorAlertas _motor;
  final ConfiguracionDraService? _configuracion;
  final String? Function() _uid;
  StreamSubscription<ResultadoEvaluacion>? _sub;

  bool _loading = false;
  bool get loading => _loading;

  String? _error;
  String? get error => _error;

  List<ProyeccionDra> _proyecciones = [];
  List<ProyeccionDra> get proyecciones => _proyecciones;

  Map<String, AlertaModel> _alertas = {};
  Map<String, num> _metricas = {};
  Map<String, num> get metricasModelo => _metricas;
  DateTime? _calculadoEn;
  DateTime? get calculadoEn => _calculadoEn;

  /// Vista simple para pantallas y reportes que usan el indicador anterior.
  List<IndicadorDra> get indicadores => [
    for (final p in _proyecciones) p.indicador,
  ];

  List<ProyeccionDra> get criticos =>
      _proyecciones.where((p) => p.nivel == NivelRiesgo.critico).toList();
  List<ProyeccionDra> get medios =>
      _proyecciones.where((p) => p.nivel == NivelRiesgo.medio).toList();

  String get metodo => _proyecciones.isEmpty ? '' : _proyecciones.first.metodo;

  AlertaModel? alertaDe(ProyeccionDra p) => _alertas[p.clave];

  /// Resumen para el panel principal; null si ningún insumo está en riesgo.
  String? get resumenAlertas => textoResumen(criticos.length, medios.length);

  static String? textoResumen(int criticos, int medios) {
    if (criticos <= 0 && medios <= 0) return null;
    String insumos(int n) => n == 1 ? '1 insumo' : '$n insumos';
    return [
      if (criticos > 0) '${insumos(criticos)} en riesgo crítico',
      if (medios > 0) '${insumos(medios)} en riesgo medio',
    ].join(' · ');
  }

  void _aplicar(ResultadoEvaluacion r) {
    _proyecciones = r.proyecciones;
    _alertas = {
      for (final a in r.alertasAbiertas) '${a.producto}|${a.unidad}': a,
    };
    _metricas = r.metricasModelo;
    _calculadoEn = r.calculadoEn;
  }

  Future<void> cargar() async {
    // Con un resultado anterior se muestra ese mientras se recalcula.
    _loading = _proyecciones.isEmpty;
    _error = null;
    notifyListeners();
    try {
      _aplicar(await _motor.evaluar());
    } catch (_) {
      _error = 'No se pudo calcular el riesgo. Intenta de nuevo.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> reconocer(ProyeccionDra p) async {
    final a = alertaDe(p);
    if (a == null) return;
    await _motor.reconocer(a, _uid() ?? '');
    await cargar();
  }

  /// Horas que tarda en conseguirse el insumo (solo admin).
  Future<void> guardarReposicion(String producto, double horas) async {
    await _configuracion?.guardarReposicion(producto, horas);
    await cargar();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
