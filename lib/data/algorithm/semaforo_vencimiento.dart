/// Semáforo de vencimiento (RF-03):
/// rojo < 15 días (incluye vencidos), amarillo 15–30, verde > 30.
enum Semaforo { rojo, amarillo, verde, sinFecha }

class SemaforoVencimiento {
  static const diasRojo = 15;
  static const diasAmarillo = 30;

  /// Días calendario que faltan; negativo si ya venció.
  static int diasRestantes(DateTime vencimiento, DateTime hoy) {
    // Solo la fecha, en UTC, para que la hora y el horario de verano no
    // alteren la cuenta de días.
    final v = DateTime.utc(
      vencimiento.year,
      vencimiento.month,
      vencimiento.day,
    );
    final h = DateTime.utc(hoy.year, hoy.month, hoy.day);
    return v.difference(h).inDays;
  }

  static Semaforo de(DateTime? vencimiento, {DateTime? hoy}) {
    if (vencimiento == null) return Semaforo.sinFecha;
    final dias = diasRestantes(vencimiento, hoy ?? DateTime.now());
    if (dias < diasRojo) return Semaforo.rojo;
    if (dias <= diasAmarillo) return Semaforo.amarillo;
    return Semaforo.verde;
  }
}
