import 'package:alimentaperu_app/data/formato.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';

class FifoDeduction {
  final String loteId;
  final double descontado;
  final double nuevaCantidad;

  const FifoDeduction({
    required this.loteId,
    required this.descontado,
    required this.nuevaCantidad,
  });

  /// RF-03: el lote que llega a cero pasa a "Agotado".
  bool get agota => nuevaCantidad <= _epsilon;
}

class FifoResult {
  final bool ok;
  final String? error;
  final List<FifoDeduction> deductions;

  /// Cantidad que no se pudo cubrir (solo con `permitirFaltante`).
  final double faltante;

  const FifoResult.ok(this.deductions, {this.faltante = 0})
    : ok = true,
      error = null;
  const FifoResult.error(this.error)
    : ok = false,
      deductions = const [],
      faltante = 0;
}

const _epsilon = 1e-9;

/// Salida FIFO/FEFO: primero el lote con [LoteModel.fechaVencimiento] más
/// próxima. Si el lote no alcanza, sigue con el siguiente. Si el stock total
/// no alcanza, no descuenta nada; con [permitirFaltante] descuenta todo lo
/// que hay y devuelve el resto en [FifoResult.faltante]. Se usa al
/// sincronizar un menú ya cocinado sin conexión: no se puede "deshacer".
class FifoAlgorithm {
  static FifoResult descontar({
    required List<LoteModel> lotesDelProducto,
    required double cantidad,
    String? unidad,
    bool incluirVencidos = false,
    bool permitirFaltante = false,
    DateTime? ahora,
  }) {
    if (cantidad.isNaN || cantidad <= 0) {
      return const FifoResult.error(
        'La cantidad a descontar debe ser positiva',
      );
    }

    final now = ahora ?? DateTime.now();
    final hoy = DateTime(now.year, now.month, now.day);
    final candidatos =
        lotesDelProducto
            .where(
              (l) =>
                  l.disponible &&
                  (unidad == null || l.unidad == unidad) &&
                  (incluirVencidos ||
                      l.fechaVencimiento == null ||
                      !l.fechaVencimiento!.isBefore(hoy)),
            )
            .toList()
          ..sort(_porVencimiento);

    final disponible = candidatos.fold<double>(0, (s, l) => s + l.cantidad);
    if (!permitirFaltante && disponible + _epsilon < cantidad) {
      final en = unidad == null ? '' : ' en $unidad';
      return FifoResult.error(
        'Stock insuficiente$en: hay ${_fmt(disponible)} y se piden ${_fmt(cantidad)}',
      );
    }

    var pendiente = cantidad;
    final deductions = <FifoDeduction>[];
    for (final lote in candidatos) {
      if (pendiente <= _epsilon) break;
      final tomar = lote.cantidad >= pendiente ? pendiente : lote.cantidad;
      pendiente -= tomar;
      // Redondeo a 2 decimales: evita restos como 7,000000001 en el stock.
      final nueva = Formato.redondear(lote.cantidad - tomar);
      deductions.add(
        FifoDeduction(
          loteId: lote.id,
          descontado: tomar,
          nuevaCantidad: nueva <= _epsilon ? 0 : nueva,
        ),
      );
    }
    return FifoResult.ok(
      deductions,
      faltante: pendiente > _epsilon ? pendiente : 0,
    );
  }

  /// Vencimiento ascendente; los lotes sin fecha van al final.
  static int _porVencimiento(LoteModel a, LoteModel b) {
    final fa = a.fechaVencimiento, fb = b.fechaVencimiento;
    if (fa == null && fb == null) return 0;
    if (fa == null) return 1;
    if (fb == null) return -1;
    return fa.compareTo(fb);
  }

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}
