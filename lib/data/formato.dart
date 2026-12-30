/// Formato de números para mostrar en pantalla y en los reportes.
class Formato {
  /// Cantidad con hasta 2 decimales, sin ceros sobrantes y con coma decimal:
  /// 3 → "3"; 2.5 → "2,5"; 1.333333 → "1,33".
  static String cantidad(num v) {
    final r = redondear(v);
    var s = r.toStringAsFixed(2);
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return s.replaceAll('.', ',');
  }

  /// Cantidad con su unidad: "2,5 kg".
  static String conUnidad(num v, String unidad) => '${cantidad(v)} $unidad';

  /// Redondeo a 2 decimales para guardar (evita 7,000000001 en el stock).
  static double redondear(num v) => (v * 100).roundToDouble() / 100;
}
