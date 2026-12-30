import 'dart:math' as math;
import 'package:intl/intl.dart';
import 'package:alimentaperu_app/data/algorithm/detector_quiebres.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';
import 'package:alimentaperu_app/data/models/conteo_model.dart';
import 'package:alimentaperu_app/data/models/encuesta_tam.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/models/salida_model.dart';
import 'package:alimentaperu_app/data/services/actividad_service.dart';
import 'package:alimentaperu_app/data/sync/operacion.dart';

/// Error de un modelo de regresión.
class MetricaRegresion {
  final int n;
  final double? rmse;
  final double? mae;

  /// Coeficiente de determinación. Null si el consumo real no varía.
  final double? r2;

  const MetricaRegresion({required this.n, this.rmse, this.mae, this.r2});

  static MetricaRegresion calcular(List<double> real, List<double> pred) {
    final n = real.length;
    if (n == 0) return const MetricaRegresion(n: 0);
    var se = 0.0, ae = 0.0;
    for (var i = 0; i < n; i++) {
      final e = real[i] - pred[i];
      se += e * e;
      ae += e.abs();
    }
    final media = real.reduce((a, b) => a + b) / n;
    final sst = real.fold<double>(0, (s, y) => s + (y - media) * (y - media));
    return MetricaRegresion(
      n: n,
      rmse: math.sqrt(se / n),
      mae: ae / n,
      r2: sst > 0 ? 1 - se / sst : null,
    );
  }
}

/// Operación de `sync_ops`.
class RegistroSync {
  final String resultado;
  final DateTime creadaEn;
  final DateTime? sincronizadaEn;
  const RegistroSync(this.resultado, this.creadaEn, this.sincronizadaEn);
}

/// Predicción guardada de `predicciones_consumo`.
class PrediccionGuardada {
  final String producto;
  final String unidad;
  final DateTime dia;
  final double predicho;
  final String metodo;
  const PrediccionGuardada(
    this.producto,
    this.unidad,
    this.dia,
    this.predicho,
    this.metodo,
  );
}

double? _pct(int parte, int total) => total == 0 ? null : parte / total * 100;

/// Indicadores de la matriz de operacionalización para un periodo.
class IndicadoresInvestigacion {
  final DateTime desde;
  final DateTime hasta;

  // ── VI · D1: arquitectura offline-first ──
  final bool moduloOffline;
  final int operacionesTotal;
  final int operacionesCorrectas;
  final double? latenciaSyncMinutos;
  double? get pctSincronizadas => _pct(operacionesCorrectas, operacionesTotal);

  // ── VI · D2: módulo predictivo ──
  final Map<String, num> metricasEntrenamiento;
  final Map<String, MetricaRegresion> metricasProduccion;
  final int alertasCriticas;
  final int alertasCriticas48h;
  double? get pctAlertas48h => _pct(alertasCriticas48h, alertasCriticas);
  final int quiebresConAlerta48h;

  /// Quiebres precedidos por una alerta crítica con ≥ 48 h.
  double? get pctQuiebresAnticipados => _pct(quiebresConAlerta48h, quiebres);

  // ── VD · D1: exactitud del inventario ──
  final int conteos;
  final double? errorInventarioPct;

  // ── VD · D2: desabastecimiento crítico ──
  final int quiebres;
  final int quiebresMas48h;
  final Map<String, int> quiebresPorTrimestre;

  // ── VD · D3: merma por caducidad ──
  final double mermaCaducidadKg;
  final Map<String, double> mermaKgPorMes;
  final double vencidoSinRegistrarKg;

  // ── VD · D4: adopción ──
  final int encuestas;
  final Map<String, double?> tamPorConstructo;
  final double? tamGeneral;
  final int usuariosActivos;
  final int usuariosRecurrentes;
  double? get pctRecurrentes => _pct(usuariosRecurrentes, usuariosActivos);

  const IndicadoresInvestigacion({
    required this.desde,
    required this.hasta,
    required this.moduloOffline,
    required this.operacionesTotal,
    required this.operacionesCorrectas,
    required this.latenciaSyncMinutos,
    required this.metricasEntrenamiento,
    required this.metricasProduccion,
    required this.alertasCriticas,
    required this.alertasCriticas48h,
    required this.quiebresConAlerta48h,
    required this.conteos,
    required this.errorInventarioPct,
    required this.quiebres,
    required this.quiebresMas48h,
    required this.quiebresPorTrimestre,
    required this.mermaCaducidadKg,
    required this.mermaKgPorMes,
    required this.vencidoSinRegistrarKg,
    required this.encuestas,
    required this.tamPorConstructo,
    required this.tamGeneral,
    required this.usuariosActivos,
    required this.usuariosRecurrentes,
  });
}

/// Definiciones operacionales (ver README, sección Indicadores):
///
/// - **% transacciones sincronizadas**: operaciones de `sync_ops` aplicadas
///   o resueltas por LWW ÷ total registradas en el periodo.
/// - **% alertas con ≥ 48 h**: alertas críticas cuyo agotamiento proyectado,
///   al dispararse, estaba a 48 h o más.
/// - **Error de inventario**: promedio de |físico − digital| / físico de los
///   conteos físicos del periodo.
/// - **Quiebres**: episodios en que un insumo con consumo en los últimos 30
///   días se quedó sin stock utilizable. "> 48 h": duraron más de 48 h.
/// - **Merma por caducidad**: kg de mermas con causa vencimiento.
/// - **TAM**: promedio Likert 1–5 por constructo y general.
/// - **Usuarios recurrentes**: activos en 2 o más semanas distintas del
///   periodo ÷ usuarios activos en el periodo.
/// - **RMSE / R² en producción**: predicción del día siguiente guardada por
///   el motor vs. consumo real registrado en los menús de ese día.
class CalculadoraIndicadores {
  static bool _en(DateTime? f, DateTime desde, DateTime hasta) =>
      f != null && !f.isBefore(desde) && f.isBefore(hasta);

  static String trimestre(DateTime f) => '${f.year}-T${(f.month - 1) ~/ 3 + 1}';

  static IndicadoresInvestigacion calcular({
    required DateTime desde,
    required DateTime hasta,
    required DateTime ahora,
    required List<RegistroSync> syncOps,
    required List<ConteoModel> conteos,
    required List<QuiebreModel> quiebres,
    required List<AlertaModel> alertas,
    required List<SalidaModel> salidas,
    required List<LoteModel> lotes,
    required List<EncuestaTam> encuestas,
    required List<DiaActivo> actividad,
    required List<PrediccionGuardada> predicciones,
    required Map<String, double> consumoRealPorDia,
    Map<String, num> metricasEntrenamiento = const {},
  }) {
    // Sincronización
    final ops = syncOps.where((o) => _en(o.creadaEn, desde, hasta)).toList();
    final correctas = ops
        .where((o) => ResultadoOperacion.esCorrecta(o.resultado))
        .toList();
    final latencias = [
      for (final o in correctas)
        if (o.sincronizadaEn != null)
          o.sincronizadaEn!.difference(o.creadaEn).inSeconds / 60,
    ];

    // Alertas críticas del periodo
    final criticas = alertas
        .where((a) => _en(a.criticaDesde, desde, hasta))
        .toList();
    final criticas48 = criticas
        .where((a) => (a.horasAlDispararCritica ?? -1) >= 48)
        .length;

    // Quiebres
    final qs = quiebres.where((q) => _en(q.inicio, desde, hasta)).toList();
    final porTrimestre = <String, int>{};
    for (final q in qs) {
      final t = trimestre(q.inicio);
      porTrimestre[t] = (porTrimestre[t] ?? 0) + 1;
    }

    // Conteos
    final cs = conteos.where((c) => _en(c.fecha, desde, hasta)).toList();
    final errorInv = cs.isEmpty
        ? null
        : cs.map((c) => c.errorPorcentual).reduce((a, b) => a + b) / cs.length;

    // Merma por caducidad (solo kg: otras unidades no se pueden sumar)
    final mermaMes = <String, double>{};
    var merma = 0.0;
    for (final s in salidas) {
      if (!s.esPorCaducidad || s.unidad != 'kg') continue;
      if (!_en(s.fecha, desde, hasta)) continue;
      merma += s.cantidad;
      final m = DateFormat('yyyy-MM').format(s.fecha!);
      mermaMes[m] = (mermaMes[m] ?? 0) + s.cantidad;
    }
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    final finVenc = hasta.isBefore(hoy) ? hasta : hoy;
    final vencido = lotes
        .where(
          (l) =>
              l.disponible &&
              l.unidad == 'kg' &&
              _en(l.fechaVencimiento, desde, finVenc),
        )
        .fold<double>(0, (s, l) => s + l.cantidad);

    // TAM
    final tam = <String, double?>{};
    for (final c in Tam.constructos.keys) {
      final v = [
        for (final e in encuestas)
          if (e.promedio(c) != null) e.promedio(c)!,
      ];
      tam[c] = v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
    }
    final generales = [
      for (final e in encuestas)
        if (e.promedioGeneral != null) e.promedioGeneral!,
    ];

    // Usuarios recurrentes: semanas (lunes) distintas con actividad
    final semanas = <String, Set<DateTime>>{};
    for (final a in actividad) {
      final f = a.fecha;
      if (!_en(f, desde, hasta)) continue;
      final lunes = DateTime(f.year, f.month, f.day - (f.weekday - 1));
      semanas.putIfAbsent(a.uid, () => {}).add(lunes);
    }

    // Error del modelo en producción (días ya cerrados)
    final porMetodo = <String, ({List<double> real, List<double> pred})>{};
    for (final p in predicciones) {
      if (!_en(p.dia, desde, hasta) || !p.dia.isBefore(hoy)) continue;
      final k =
          '${DateFormat('yyyyMMdd').format(p.dia)}|${p.producto}|${p.unidad}';
      final par = porMetodo.putIfAbsent(p.metodo, () => (real: [], pred: []));
      par.real.add(consumoRealPorDia[k] ?? 0);
      par.pred.add(p.predicho);
    }

    return IndicadoresInvestigacion(
      desde: desde,
      hasta: hasta,
      moduloOffline: true,
      operacionesTotal: ops.length,
      operacionesCorrectas: correctas.length,
      latenciaSyncMinutos: latencias.isEmpty
          ? null
          : latencias.reduce((a, b) => a + b) / latencias.length,
      metricasEntrenamiento: metricasEntrenamiento,
      metricasProduccion: {
        for (final e in porMetodo.entries)
          e.key: MetricaRegresion.calcular(e.value.real, e.value.pred),
      },
      alertasCriticas: criticas.length,
      alertasCriticas48h: criticas48,
      quiebresConAlerta48h: qs.where((q) => q.conAlerta48h).length,
      conteos: cs.length,
      errorInventarioPct: errorInv,
      quiebres: qs.length,
      quiebresMas48h: qs.where((q) => q.duracionHoras(ahora) > 48).length,
      quiebresPorTrimestre: porTrimestre,
      mermaCaducidadKg: merma,
      mermaKgPorMes: mermaMes,
      vencidoSinRegistrarKg: vencido,
      encuestas: encuestas.length,
      tamPorConstructo: tam,
      tamGeneral: generales.isEmpty
          ? null
          : generales.reduce((a, b) => a + b) / generales.length,
      usuariosActivos: semanas.length,
      usuariosRecurrentes: semanas.values.where((s) => s.length >= 2).length,
    );
  }

  /// Clave de [consumoRealPorDia]: AAAAMMDD|producto|unidad.
  static String claveConsumo(DateTime dia, String producto, String unidad) =>
      '${DateFormat('yyyyMMdd').format(dia)}|$producto|$unidad';
}
