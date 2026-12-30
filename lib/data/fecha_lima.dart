/// Fechas del comedor en hora de Lima (UTC-5, sin horario de verano).
/// firestore.rules hace el mismo cálculo con la hora del servidor.
class FechaLima {
  /// Día como entero AAAAMMDD.
  static int dia(DateTime instante) {
    final t = instante.toUtc().subtract(const Duration(hours: 5));
    return t.year * 10000 + t.month * 100 + t.day;
  }

  /// Fecha (sin hora) de un día AAAAMMDD.
  static DateTime fecha(int dia) =>
      DateTime(dia ~/ 10000, dia ~/ 100 % 100, dia % 100);

  /// El día AAAAMMDD [n] días después (o antes, si es negativo).
  static int sumarDias(int dia, int n) {
    final f = fecha(dia);
    final r = DateTime(f.year, f.month, f.day + n);
    return r.year * 10000 + r.month * 100 + r.day;
  }
}
