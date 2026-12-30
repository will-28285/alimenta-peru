import 'package:alimentaperu_app/data/catalogo_insumos.dart';

/// Validación de RF-02 para donaciones e ingresos por lote.
/// Devuelve el mensaje para la usuaria, o null si los datos son válidos.
class ValidacionLote {
  static String? validar({
    required String? insumo,
    required double? cantidad,
    required String? unidad,
    required String? procedencia,
    required DateTime? fechaVencimiento,
    DateTime? hoy,
  }) {
    if (insumo == null || insumo.trim().isEmpty) {
      return 'Elige el insumo.';
    }
    if (cantidad == null) return 'Escribe la cantidad.';
    if (cantidad.isNaN || cantidad <= 0) {
      return 'La cantidad debe ser mayor que cero.';
    }
    if (unidad == null || !CatalogoInsumos.unidades.contains(unidad)) {
      return 'Elige la unidad.';
    }
    if (procedencia == null || procedencia.trim().isEmpty) {
      return 'Indica la procedencia (de dónde viene).';
    }
    if (fechaVencimiento == null) return 'Elige la fecha de vencimiento.';
    final h = hoy ?? DateTime.now();
    final hoySinHora = DateTime(h.year, h.month, h.day);
    if (fechaVencimiento.isBefore(hoySinHora)) {
      return 'La fecha de vencimiento ya pasó.';
    }
    return null;
  }
}
