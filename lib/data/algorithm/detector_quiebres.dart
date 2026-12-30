import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';

/// Quiebre de stock: un insumo que se usa con regularidad se quedó sin
/// existencias utilizables (`quiebres_stock`).
class QuiebreModel {
  final String id;
  final String producto;
  final String unidad;
  final DateTime inicio;
  final DateTime? fin;

  /// Alerta crítica previa y cuántas horas antes del quiebre se disparó.
  final String? alertaId;
  final double? horasAnticipacion;

  const QuiebreModel({
    required this.id,
    required this.producto,
    required this.unidad,
    required this.inicio,
    this.fin,
    this.alertaId,
    this.horasAnticipacion,
  });

  bool get abierto => fin == null;
  bool get conAlerta48h => (horasAnticipacion ?? -1) >= 48;

  double duracionHoras(DateTime ahora) =>
      (fin ?? ahora).difference(inicio).inMinutes / 60;

  QuiebreModel cerrar(DateTime ahora) => QuiebreModel(
    id: id,
    producto: producto,
    unidad: unidad,
    inicio: inicio,
    fin: ahora,
    alertaId: alertaId,
    horasAnticipacion: horasAnticipacion,
  );

  Map<String, dynamic> toMap() => {
    'producto': producto,
    'unidad': unidad,
    'inicio': Timestamp.fromDate(inicio),
    'fin': fin == null ? null : Timestamp.fromDate(fin!),
    'alerta_id': alertaId,
    'horas_anticipacion': horasAnticipacion,
    'con_alerta_48h': conAlerta48h,
  };

  factory QuiebreModel.fromMap(String id, Map<String, dynamic> d) =>
      QuiebreModel(
        id: id,
        producto: d['producto'] as String? ?? '',
        unidad: d['unidad'] as String? ?? 'kg',
        inicio: (d['inicio'] as Timestamp).toDate(),
        fin: d['fin'] is Timestamp ? (d['fin'] as Timestamp).toDate() : null,
        alertaId: d['alerta_id'] as String?,
        horasAnticipacion: (d['horas_anticipacion'] as num?)?.toDouble(),
      );
}

/// Abre un quiebre cuando un insumo con consumo reciente queda sin stock
/// utilizable, y lo cierra cuando vuelve a tenerlo.
class DetectorQuiebres {
  /// Devuelve los quiebres nuevos o cerrados que hay que guardar.
  ///
  /// [ultimoConsumo]: fecha del último menú que usó el insumo. Si es
  /// posterior a [ultimaEvaluacion], ese menú fue el que lo agotó y es el
  /// inicio del quiebre; si no (se agotó por vencimiento), el inicio es ahora.
  static List<QuiebreModel> evaluar({
    required Map<String, double> stockPorClave,
    required Map<String, DateTime> ultimoConsumo,
    required List<QuiebreModel> abiertos,
    required List<AlertaModel> alertas,
    required DateTime ahora,
    DateTime? ultimaEvaluacion,
    Duration consumoReciente = const Duration(days: 30),
  }) {
    final cambios = <QuiebreModel>[];
    final abiertoPorClave = {
      for (final q in abiertos)
        if (q.abierto) '${q.producto}|${q.unidad}': q,
    };

    for (final e in ultimoConsumo.entries) {
      final clave = e.key;
      final stock = stockPorClave[clave] ?? 0;
      final abierto = abiertoPorClave[clave];
      if (stock > 1e-9) {
        if (abierto != null) cambios.add(abierto.cerrar(ahora));
        continue;
      }
      if (abierto != null) continue;
      if (ahora.difference(e.value) > consumoReciente) continue;

      final partes = clave.split('|');
      final inicio =
          ultimaEvaluacion != null &&
              e.value.isAfter(ultimaEvaluacion) &&
              !e.value.isAfter(ahora)
          ? e.value
          : ahora;
      final previa = _alertaPrevia(alertas, partes[0], partes[1], inicio);
      cambios.add(
        QuiebreModel(
          id:
              '${partes[0]}_${partes[1]}_'
                      '${DateFormat('yyyyMMddHHmm').format(inicio)}'
                  .replaceAll('/', '-'),
          producto: partes[0],
          unidad: partes[1],
          inicio: inicio,
          alertaId: previa?.id,
          horasAnticipacion: previa == null
              ? null
              : inicio.difference(previa.criticaDesde!).inMinutes / 60,
        ),
      );
    }
    return cambios;
  }

  /// Alerta crítica más reciente que estaba vigente al momento del quiebre.
  static AlertaModel? _alertaPrevia(
    List<AlertaModel> alertas,
    String producto,
    String unidad,
    DateTime inicio,
  ) {
    AlertaModel? mejor;
    for (final a in alertas) {
      if (a.producto != producto || a.unidad != unidad) continue;
      final c = a.criticaDesde;
      if (c == null || c.isAfter(inicio)) continue;
      if (a.resueltaEn != null && a.resueltaEn!.isBefore(inicio)) continue;
      if (mejor == null || c.isAfter(mejor.criticaDesde!)) mejor = a;
    }
    return mejor;
  }
}
