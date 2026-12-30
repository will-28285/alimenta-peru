/// Nivel de riesgo de desabastecimiento (RF-04).
enum NivelRiesgo { critico, medio, optimo }

class IndicadorDra {
  final String producto;
  final String unidad;
  final double stockActual;
  final double consumoDiarioPromedio;

  /// Días de reserva. Null si no hubo consumo (no se divide entre cero).
  final double? dra;

  const IndicadorDra({
    required this.producto,
    required this.unidad,
    required this.stockActual,
    required this.consumoDiarioPromedio,
    required this.dra,
  });

  static const double umbralCriticoDias = 3;
  static const double umbralMedioDias = 7;

  /// DRA ≤ 3: crítico; 3 < DRA ≤ 7: medio; DRA > 7 o sin consumo: óptimo.
  NivelRiesgo get nivel => DraCalculator.clasificar(dra);

  bool get esCritico => nivel == NivelRiesgo.critico;
}

class ConsumoEvento {
  final String producto;
  final String unidad;
  final double cantidad;
  final DateTime fecha;

  const ConsumoEvento({
    required this.producto,
    required this.cantidad,
    required this.fecha,
    this.unidad = 'kg',
  });
}

/// Existencias de un insumo en una unidad.
class StockInsumo {
  final String producto;
  final String unidad;
  final double cantidad;

  const StockInsumo({
    required this.producto,
    required this.unidad,
    required this.cantidad,
  });
}

/// DRA = Stock actual / Consumo diario promedio.
///
/// El promedio se calcula sobre los días transcurridos desde el primer consumo
/// dentro de la ventana (mínimo 1, máximo [ventanaDias]). Con pocos días de
/// historial, dividir siempre entre 30 subestima el consumo y la alerta no
/// salta.
class DraCalculator {
  static const int ventanaDias = 30;

  /// Días de historial de un insumo: del primer consumo a hoy, ambos
  /// incluidos, entre 1 y [ventanaDias]. Cuenta días calendario.
  static int diasDeHistorial(DateTime primerConsumo, DateTime ahora) {
    final p = DateTime.utc(
      primerConsumo.year,
      primerConsumo.month,
      primerConsumo.day,
    );
    final h = DateTime.utc(ahora.year, ahora.month, ahora.day);
    final dias = h.difference(p).inDays + 1;
    if (dias < 1) return 1;
    return dias > ventanaDias ? ventanaDias : dias;
  }

  static NivelRiesgo clasificar(double? dra) {
    if (dra == null) return NivelRiesgo.optimo;
    if (dra <= IndicadorDra.umbralCriticoDias) return NivelRiesgo.critico;
    if (dra <= IndicadorDra.umbralMedioDias) return NivelRiesgo.medio;
    return NivelRiesgo.optimo;
  }

  /// Un indicador por insumo y unidad. Ordenados del más urgente al menos.
  static List<IndicadorDra> calcular({
    required List<StockInsumo> stock,
    required List<ConsumoEvento> consumos,
    DateTime? ahora,
  }) {
    final now = ahora ?? DateTime.now();
    final inicio = now.subtract(const Duration(days: ventanaDias));
    String clave(String producto, String unidad) => '$producto|$unidad';

    final stockPorClave = <String, double>{};
    for (final s in stock) {
      final k = clave(s.producto, s.unidad);
      stockPorClave[k] = (stockPorClave[k] ?? 0) + s.cantidad;
    }

    final consumoPorClave = <String, double>{};
    final primerConsumoPorClave = <String, DateTime>{};
    for (final c in consumos) {
      if (c.fecha.isBefore(inicio) || c.fecha.isAfter(now)) continue;
      final k = clave(c.producto, c.unidad);
      consumoPorClave[k] = (consumoPorClave[k] ?? 0) + c.cantidad;
      if (c.cantidad > 0) {
        final previo = primerConsumoPorClave[k];
        if (previo == null || c.fecha.isBefore(previo)) {
          primerConsumoPorClave[k] = c.fecha;
        }
      }
    }

    final resultado = <IndicadorDra>[];
    for (final k in {...stockPorClave.keys, ...consumoPorClave.keys}) {
      final partes = k.split('|');
      final stockActual = stockPorClave[k] ?? 0;
      final primerConsumo = primerConsumoPorClave[k];
      final promedio = primerConsumo == null
          ? 0.0
          : (consumoPorClave[k] ?? 0) / diasDeHistorial(primerConsumo, now);
      resultado.add(
        IndicadorDra(
          producto: partes[0],
          unidad: partes[1],
          stockActual: stockActual,
          consumoDiarioPromedio: promedio,
          dra: promedio > 0 ? stockActual / promedio : null,
        ),
      );
    }

    resultado.sort((a, b) {
      final porNivel = a.nivel.index.compareTo(b.nivel.index);
      if (porNivel != 0) return porNivel;
      return (a.dra ?? double.infinity).compareTo(b.dra ?? double.infinity);
    });
    return resultado;
  }
}
