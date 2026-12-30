import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:alimentaperu_app/data/algorithm/proyeccion_dra.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';
import 'package:alimentaperu_app/data/ml/predictor_consumo.dart';
import 'package:alimentaperu_app/data/ml/random_forest.dart';

/// Configuración de alertas y modelo de consumo (`Configuracion`).
///
/// El motor de alertas nunca espera a la red: usa la copia en memoria o la
/// guardada en el teléfono, y la consulta a Firestore se hace en segundo
/// plano como máximo cada [refresco]. Sin conexión, una lectura de Firestore
/// puede tardar varios segundos en rendirse; antes eso dejaba la pantalla
/// de alertas cargando.
class ConfiguracionDraService {
  ConfiguracionDraService({
    required AlmacenLocal almacen,
    FirebaseFirestore? firestore,
    DateTime Function()? ahora,
    this.refresco = const Duration(hours: 6),
  }) : _almacen = almacen,
       _db = firestore,
       _ahora = ahora ?? DateTime.now;

  final AlmacenLocal _almacen;
  final FirebaseFirestore? _db;
  final DateTime Function() _ahora;
  final Duration refresco;

  static const docAlertas = 'alertas_dra';
  static const docModelo = 'modelo_consumo';

  FirebaseFirestore get _fs => _db ?? FirebaseFirestore.instance;

  ConfigAlertas? _config;
  PredictorConsumo? _predictor;
  String? _versionModelo;
  DateTime? _ultimaConsulta;
  Future<void>? _consultando;

  Future<ConfigAlertas> config() async {
    _config ??= ConfigAlertas.fromMap(await _almacen.metaJson(docAlertas));
    _refrescarSiToca();
    return _config!;
  }

  /// Random Forest si hay un modelo publicado; si no, promedio exponencial.
  Future<PredictorConsumo> predictor() async {
    if (_predictor == null) {
      final guardado = await _almacen.meta(docModelo);
      if (guardado == null) {
        // Primera vez en este teléfono: se espera la descarga del modelo
        // (máximo unos segundos) para no calcular la primera alerta con el
        // promedio exponencial. Sin conexión sigue con el respaldo.
        _consultando ??= actualizar().whenComplete(() => _consultando = null);
        try {
          await _consultando!.timeout(const Duration(seconds: 8));
        } catch (_) {}
      }
      _predictor ??= _crearPredictor(
        guardado ?? await _almacen.meta(docModelo),
      );
    }
    _refrescarSiToca();
    return _predictor!;
  }

  PredictorConsumo _crearPredictor(String? json) {
    if (json == null) return PredictorEwma();
    try {
      final m = RandomForestRegresor.fromJson(
        jsonDecode(json) as Map<String, dynamic>,
      );
      _versionModelo = m.version;
      return PredictorRandomForest(m);
    } catch (e) {
      debugPrint('Modelo de consumo inválido: $e');
      return PredictorEwma();
    }
  }

  void _refrescarSiToca() {
    final u = _ultimaConsulta;
    if (_consultando != null ||
        (u != null && _ahora().difference(u) < refresco)) {
      return;
    }
    _consultando = actualizar().whenComplete(() => _consultando = null);
  }

  /// Consulta Firestore y guarda en el teléfono lo nuevo. No lanza errores.
  Future<void> actualizar() async {
    _ultimaConsulta = _ahora();
    CollectionReference<Map<String, dynamic>> col;
    try {
      col = _fs.collection(Collections.configuracion);
    } catch (e) {
      debugPrint('Configuración: $e');
      return;
    }
    try {
      final a =
          (await col.doc(docAlertas).get().timeout(const Duration(seconds: 8)))
              .data();
      if (a != null) {
        await _almacen.guardarMetaJson(docAlertas, a);
        _config = ConfigAlertas.fromMap(a);
      }
    } catch (e) {
      debugPrint('Configuración de alertas: $e');
    }
    try {
      final m =
          (await col.doc(docModelo).get().timeout(const Duration(seconds: 15)))
              .data();
      final json = m?['modelo_json'] as String?;
      if (json != null && m?['version'] != _versionModelo) {
        await _almacen.guardarMeta(docModelo, json);
        _predictor = _crearPredictor(json);
      }
    } catch (e) {
      debugPrint('Modelo de consumo: $e');
    }
  }

  /// Solo admin (firestore.rules). Sin conexión queda en la cola nativa de
  /// Firestore y se aplica al volver la señal.
  Future<void> guardarReposicion(String producto, double horas) async {
    final actual = await config();
    final nuevo = ConfigAlertas(
      anticipacionHoras: actual.anticipacionHoras,
      reposicionDefectoHoras: actual.reposicionDefectoHoras,
      reposicionPorInsumo: {...actual.reposicionPorInsumo, producto: horas},
      deteccionHoras: actual.deteccionHoras,
      z: actual.z,
      margenMaximoHoras: actual.margenMaximoHoras,
    );
    _config = nuevo;
    await _almacen.guardarMetaJson(docAlertas, nuevo.toMap());
    unawaited(
      _fs
          .collection(Collections.configuracion)
          .doc(docAlertas)
          .set(nuevo.toMap())
          .catchError((Object e) => debugPrint('Reposición: $e')),
    );
  }
}
