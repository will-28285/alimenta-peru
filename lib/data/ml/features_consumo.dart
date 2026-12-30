import 'dart:math' as math;

/// Variables del modelo de consumo diario. **Deben calcularse igual que en
/// ml/features.py**; la prueba test/data/ml_paridad_test.dart lo verifica
/// con los vectores que exporta el script de entrenamiento.
///
/// [historia] es el consumo de un insumo por día (días sin menú = 0), del
/// más antiguo al más reciente, y termina el día anterior a [diaObjetivo].
class FeaturesConsumo {
  static const nombres = [
    'dia_semana',
    'lag_1',
    'lag_2',
    'lag_7',
    'media_7',
    'media_14',
    'media_28',
    'desv_7',
    'frac_dias_consumo_7',
  ];

  /// Con menos días de historia se usa el promedio exponencial.
  static const historiaMinima = 7;

  static List<double> calcular(List<double> historia, DateTime diaObjetivo) {
    double lag(int k) =>
        historia.length >= k ? historia[historia.length - k] : 0;
    final u7 = _ultimos(historia, 7);
    return [
      diaObjetivo.weekday.toDouble(), // lunes = 1 … domingo = 7
      lag(1),
      lag(2),
      lag(7),
      _media(u7),
      _media(_ultimos(historia, 14)),
      _media(_ultimos(historia, 28)),
      _desviacion(u7),
      u7.isEmpty ? 0 : u7.where((v) => v > 0).length / u7.length,
    ];
  }

  static List<double> _ultimos(List<double> h, int n) =>
      h.length <= n ? h : h.sublist(h.length - n);

  static double _media(List<double> v) =>
      v.isEmpty ? 0 : v.reduce((a, b) => a + b) / v.length;

  /// Desviación estándar poblacional (ddof = 0, como numpy por defecto).
  static double _desviacion(List<double> v) {
    if (v.length < 2) return 0;
    final m = _media(v);
    return math.sqrt(
      v.map((x) => (x - m) * (x - m)).reduce((a, b) => a + b) / v.length,
    );
  }
}
