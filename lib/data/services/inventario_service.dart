// Tipos compartidos del inventario. El descuento FEFO se hace en
// InventarioRepository (en el teléfono) y SyncRemoto (al sincronizar).

/// Pedido de salida de un insumo.
class PedidoInsumo {
  final String producto;
  final double cantidad;
  final String unidad;

  const PedidoInsumo({
    required this.producto,
    required this.cantidad,
    required this.unidad,
  });

  factory PedidoInsumo.fromMap(Map<String, dynamic> m) => PedidoInsumo(
    producto: m['producto'] as String,
    cantidad: (m['cantidad'] as num).toDouble(),
    unidad: m['unidad'] as String? ?? 'kg',
  );
}

class StockInsuficienteException implements Exception {
  const StockInsuficienteException(this.mensaje);
  final String mensaje;

  @override
  String toString() => mensaje;
}

/// Tipos de salida extraordinaria (RF-03).
class TipoSalida {
  static const merma = 'MERMA';
  static const transferencia = 'TRANSFERENCIA';
  static const ajuste = 'AJUSTE';
  static const todos = [merma, transferencia, ajuste];
}
