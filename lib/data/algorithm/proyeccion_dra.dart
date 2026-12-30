import 'dart:math' as math;
import 'package:alimentaperu_app/data/algorithm/dra_calculator.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/ml/predictor_consumo.dart';

/// Parámetros de la alerta temprana (RF-04). Ver [PoliticaAlerta.umbralHoras].
class ConfigAlertas {
  const ConfigAlertas({
    this.anticipacionHoras = 48,
    this.reposicionDefectoHoras = 24,
    this.reposicionPorInsumo = const {},
    this.deteccionHoras = 1,
    this.z = 1.65,
    this.margenMaximoHoras = 48,
  });

  /// Requisito: la alerta llega al menos 48 h antes del desabastecimiento.
  final double anticipacionHoras;

  /// Lo que se tarda en conseguir el insumo (compra o donación).
  final double reposicionDefectoHoras;
  final Map<String, double> reposicionPorInsumo;

  /// Peor demora entre dos evaluaciones (tarea en segundo plano).
  final double deteccionHoras;

  /// 1,65 → 95 % de confianza de que el consumo real no supere la
  /// proyección más el margen.
  final double z;
  final double margenMaximoHoras;

  double reposicion(String producto) =>
      reposicionPorInsumo[producto] ?? reposicionDefectoHoras;

  Map<String, dynamic> toMap() => {
    'anticipacion_horas': anticipacionHoras,
    'reposicion_defecto_horas': reposicionDefectoHoras,
    'reposicion_por_insumo': reposicionPorInsumo,
    'deteccion_horas': deteccionHoras,
    'z': z,
    'margen_maximo_horas': margenMaximoHoras,
  };

  factory ConfigAlertas.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const ConfigAlertas();
    double n(String k, double d) => (m[k] as num?)?.toDouble() ?? d;
    return ConfigAlertas(
      anticipacionHoras: n('anticipacion_horas', 48),
      reposicionDefectoHoras: n('reposicion_defecto_horas', 24),
      reposicionPorInsumo: {
        for (final e in ((m['reposicion_por_insumo'] as Map?) ?? {}).entries)
          e.key as String: (e.value as num).toDouble(),
      },
      deteccionHoras: n('deteccion_horas', 1),
      z: n('z', 1.65),
      margenMaximoHoras: n('margen_maximo_horas', 48),
    );
  }
}

/// Resultado de la proyección de un insumo.
class ProyeccionDra {
  final String producto;
  final String unidad;

  /// Stock utilizable hoy: lotes disponibles y no vencidos.
  final double stockActual;

  /// Consumo diario proyectado (promedio de los próximos días).
  final double consumoDiario;

  /// Desviación estándar del consumo diario reciente.
  final double desviacion;

  /// Consumo previsto para mañana. Se guarda para medir el error real del
  /// modelo (RMSE y R² con datos de producción).
  final double consumoProximoDia;

  /// Días hasta agotar el stock, contando lo que vencerá antes de usarse.
  /// Null: sin consumo, o dura más que el horizonte simulado.
  final double? draEfectivo;

  /// Cantidad que vencerá en el almacén antes de consumirse.
  final double perdidaPorVencimiento;
  final double umbralHoras;
  final double margenHoras;
  final String metodo;
  final DateTime calculadoEn;

  const ProyeccionDra({
    required this.producto,
    required this.unidad,
    required this.stockActual,
    required this.consumoDiario,
    required this.desviacion,
    this.consumoProximoDia = 0,
    required this.draEfectivo,
    required this.perdidaPorVencimiento,
    required this.umbralHoras,
    required this.margenHoras,
    required this.metodo,
    required this.calculadoEn,
  });

  double? get horasRestantes => draEfectivo == null ? null : draEfectivo! * 24;

  DateTime? get fechaAgotamiento => horasRestantes == null
      ? null
      : calculadoEn.add(Duration(minutes: (horasRestantes! * 60).round()));

  /// Crítico: hay que reponer ya para que la alerta llegue con ≥ 48 h.
  NivelRiesgo get nivel {
    // Sin stock: reposición inmediata, aunque no haya consumo reciente.
    if (agotado) return NivelRiesgo.critico;
    final h = horasRestantes;
    if (h == null) return NivelRiesgo.optimo;
    if (h <= umbralHoras) return NivelRiesgo.critico;
    if (h <= IndicadorDra.umbralMedioDias * 24) return NivelRiesgo.medio;
    return NivelRiesgo.optimo;
  }

  bool get debeAlertar => nivel == NivelRiesgo.critico;

  /// El insumo se acabó: no queda stock utilizable.
  bool get agotado => stockActual <= 0;

  String get clave => '$producto|$unidad';

  /// Vista compatible con el indicador anterior (pantallas y reportes).
  IndicadorDra get indicador => IndicadorDra(
    producto: producto,
    unidad: unidad,
    stockActual: stockActual,
    consumoDiarioPromedio: consumoDiario,
    dra: draEfectivo,
  );
}

/// Umbral de disparo:
///
///   umbral = anticipación (48 h) + reposición + detección + margen
///   margen = z · σ · √n / μ · 24 h, con n = días del horizonte base
///
/// Si las horas hasta el agotamiento son ≤ umbral, la alerta se dispara.
/// Como el motor evalúa al menos cada [ConfigAlertas.deteccionHoras], en el
/// peor caso la alerta llega con anticipación + reposición antes del
/// agotamiento, siempre que el consumo real no supere μ + z·σ.
class PoliticaAlerta {
  static double margenHoras({
    required double media,
    required double desviacion,
    required double horizonteHoras,
    required ConfigAlertas config,
  }) {
    if (media <= 0) return 0;
    final n = math.max(1.0, horizonteHoras / 24);
    final m = config.z * desviacion * math.sqrt(n) / media * 24;
    return math.min(m, config.margenMaximoHoras);
  }

  static double umbralHoras(
    String producto, {
    required double media,
    required double desviacion,
    required ConfigAlertas config,
  }) {
    final base =
        config.anticipacionHoras +
        config.reposicion(producto) +
        config.deteccionHoras;
    return base +
        margenHoras(
          media: media,
          desviacion: desviacion,
          horizonteHoras: base,
          config: config,
        );
  }
}

/// Calcula el DRA efectivo de cada insumo simulando los próximos días:
/// cada día se descartan los lotes que vencieron y se consume por FEFO la
/// cantidad proyectada. Así un lote que vencerá antes de usarse no cuenta
/// como reserva (el DRA simple lo contaba y retrasaba la alerta).
class MotorProyeccionDra {
  MotorProyeccionDra({
    required this.predictor,
    this.config = const ConfigAlertas(),
    this.horizonteDias = 60,
    this.ventanaHistoriaDias = 90,
  });

  final PredictorConsumo predictor;
  final ConfigAlertas config;
  final int horizonteDias;
  final int ventanaHistoriaDias;

  static DateTime _dia(DateTime t) => DateTime(t.year, t.month, t.day);

  /// Consumo por día de cada insumo, desde su primer consumo hasta [hasta]
  /// (sin incluir). Días sin menú = 0.
  static Map<String, List<double>> seriesDiarias(
    List<ConsumoEvento> consumos,
    DateTime desde,
    DateTime hasta,
  ) {
    final porClave = <String, Map<DateTime, double>>{};
    for (final c in consumos) {
      final d = _dia(c.fecha);
      if (d.isBefore(_dia(desde)) || !d.isBefore(_dia(hasta))) continue;
      final m = porClave.putIfAbsent('${c.producto}|${c.unidad}', () => {});
      m[d] = (m[d] ?? 0) + c.cantidad;
    }
    final series = <String, List<double>>{};
    for (final e in porClave.entries) {
      final conConsumo = e.value.entries.where((x) => x.value > 0);
      if (conConsumo.isEmpty) continue;
      final primero = conConsumo
          .map((x) => x.key)
          .reduce((a, b) => a.isBefore(b) ? a : b);
      final serie = <double>[];
      for (
        var d = primero;
        d.isBefore(_dia(hasta));
        d = DateTime(d.year, d.month, d.day + 1)
      ) {
        serie.add(e.value[d] ?? 0);
      }
      series[e.key] = serie;
    }
    return series;
  }

  List<ProyeccionDra> calcular({
    required List<LoteModel> lotes,
    required List<ConsumoEvento> consumos,
    required DateTime ahora,
  }) {
    final hoy = _dia(ahora);
    final manana = DateTime(hoy.year, hoy.month, hoy.day + 1);
    final series = seriesDiarias(
      consumos,
      hoy.subtract(Duration(days: ventanaHistoriaDias)),
      manana,
    );

    final lotesPorClave = <String, List<LoteModel>>{};
    for (final l in lotes) {
      if (!l.disponible) continue;
      if (l.fechaVencimiento != null && l.fechaVencimiento!.isBefore(hoy)) {
        continue;
      }
      lotesPorClave.putIfAbsent('${l.nombre}|${l.unidad}', () => []).add(l);
    }

    // Insumos que tuvieron lotes y hoy no tienen stock (agotados o
    // vencidos): también se evalúan, como reposición inmediata. Un nombre
    // escrito distinto ("arroz ") no crea una segunda fila si ya existe.
    final claves = {...lotesPorClave.keys, ...series.keys};
    String comparable(String clave) => clave.toLowerCase();
    final vistas = {for (final c in claves) comparable(c)};
    for (final l in lotes) {
      final clave =
          '${CatalogoInsumos.normalizar(l.nombre)}|${l.unidad.trim()}';
      final nombre = CatalogoInsumos.normalizar(l.nombre).toLowerCase();
      final yaEsta = vistas.any((v) => v.split('|').first == nombre);
      if (!yaEsta && vistas.add(comparable(clave))) claves.add(clave);
    }

    final resultado = <ProyeccionDra>[];
    for (final clave in claves) {
      final partes = clave.split('|');
      final producto = partes[0], unidad = partes[1];
      // Si el menú de hoy ya se registró, hoy entra en la historia y lo que
      // queda del día no consume más. Si no, hoy aún no cuenta (sería un 0
      // que baja el promedio y atrasa la alerta) y se proyecta desde hoy.
      var historia = series[clave] ?? const <double>[];
      final consumioHoy = historia.isNotEmpty && historia.last > 0;
      if (!consumioHoy && historia.isNotEmpty) {
        historia = historia.sublist(0, historia.length - 1);
      }
      final reciente = historia.length > 28
          ? historia.sublist(historia.length - 28)
          : historia;
      final desv = _desviacion(reciente);
      final proy = predictor.proyectar(
        historia,
        consumioHoy ? manana : hoy,
        horizonteDias,
      );
      final media = proy.porDia.isEmpty
          ? 0.0
          : proy.porDia.reduce((a, b) => a + b) / proy.porDia.length;
      // Demanda por día desde hoy (índice 0 = hoy).
      final demandas = consumioHoy ? [0.0, ...proy.porDia] : proy.porDia;
      final stockLotes = lotesPorClave[clave] ?? const <LoteModel>[];
      final stock = stockLotes.fold<double>(0, (s, l) => s + l.cantidad);
      final sim = _simular(stockLotes, demandas, ahora);
      resultado.add(
        ProyeccionDra(
          producto: producto,
          unidad: unidad,
          stockActual: stock,
          consumoDiario: media,
          desviacion: desv,
          consumoProximoDia: demandas.length > 1 ? demandas[1] : 0,
          draEfectivo: stock <= 0 ? 0 : (media > 0 ? sim.dias : null),
          perdidaPorVencimiento: sim.vencido,
          umbralHoras: PoliticaAlerta.umbralHoras(
            producto,
            media: media,
            desviacion: desv,
            config: config,
          ),
          margenHoras: PoliticaAlerta.margenHoras(
            media: media,
            desviacion: desv,
            horizonteHoras:
                config.anticipacionHoras +
                config.reposicion(producto) +
                config.deteccionHoras,
            config: config,
          ),
          metodo: proy.metodo,
          calculadoEn: ahora,
        ),
      );
    }
    resultado.sort((a, b) {
      final n = a.nivel.index.compareTo(b.nivel.index);
      if (n != 0) return n;
      return (a.draEfectivo ?? double.infinity).compareTo(
        b.draEfectivo ?? double.infinity,
      );
    });
    return resultado;
  }

  /// [demandas]: consumo de cada día desde hoy. El día 0 empieza ahora y
  /// dura lo que queda de hoy; los siguientes son días completos. Un lote
  /// vence al terminar su fecha de vencimiento.
  ({double? dias, double vencido}) _simular(
    List<LoteModel> lotes,
    List<double> demandas,
    DateTime ahora,
  ) {
    final restantes =
        [
          for (final l in lotes)
            (cantidad: l.cantidad, vence: l.fechaVencimiento),
        ]..sort((a, b) {
          if (a.vence == null) return b.vence == null ? 0 : 1;
          if (b.vence == null) return -1;
          return a.vence!.compareTo(b.vence!);
        });
    final cantidades = [for (final r in restantes) r.cantidad];
    final hoy = _dia(ahora);
    final fraccionHoy =
        1 - ahora.difference(hoy).inMinutes / (24 * 60); // lo que queda de hoy
    var vencido = 0.0;
    var transcurrido = 0.0;

    for (var d = 0; d < demandas.length; d++) {
      final dia = DateTime(hoy.year, hoy.month, hoy.day + d);
      for (var i = 0; i < restantes.length; i++) {
        final v = restantes[i].vence;
        if (v != null && _dia(v).isBefore(dia) && cantidades[i] > 0) {
          vencido += cantidades[i];
          cantidades[i] = 0;
        }
      }
      final duracion = d == 0 ? fraccionHoy : 1.0;
      final demandaDia = demandas[d];

      var pendiente = demandaDia;
      for (var i = 0; i < cantidades.length && pendiente > 1e-9; i++) {
        final tomar = math.min(cantidades[i], pendiente);
        cantidades[i] -= tomar;
        pendiente -= tomar;
      }
      if (pendiente > 1e-9) {
        final cubierto = demandaDia - pendiente;
        return (
          dias: transcurrido + duracion * (cubierto / demandaDia),
          vencido: vencido,
        );
      }
      transcurrido += duracion;
      if (cantidades.every((c) => c <= 1e-9) && demandaDia > 0) {
        return (dias: transcurrido, vencido: vencido);
      }
    }
    return (dias: null, vencido: vencido);
  }

  static double _desviacion(List<double> v) {
    if (v.length < 2) return 0;
    final m = v.reduce((a, b) => a + b) / v.length;
    final s = v.map((x) => (x - m) * (x - m)).reduce((a, b) => a + b);
    return math.sqrt(s / (v.length - 1));
  }
}
