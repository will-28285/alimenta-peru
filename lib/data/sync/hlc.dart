/// Reloj lógico híbrido (HLC) para ordenar escrituras de varios teléfonos.
///
/// El valor es `milisegundos * 1000 + contador`: se compara como entero,
/// cabe en un int de Firestore y conserva la hora aproximada. Si un teléfono
/// tiene la hora atrasada, al recibir un valor remoto mayor avanza con él y
/// sus escrituras siguientes no quedan "en el pasado".
class Hlc {
  Hlc({int ultimo = 0, DateTime Function()? reloj})
    : _ultimo = ultimo,
      _reloj = reloj ?? DateTime.now;

  final DateTime Function() _reloj;
  int _ultimo;

  /// Un valor remoto más de este tiempo en el futuro se ignora: viene de un
  /// teléfono con la hora adelantada y arrastraría a todos los demás.
  static const desfaseMaximo = Duration(minutes: 5);

  int get ultimo => _ultimo;

  int _fisico() => _reloj().millisecondsSinceEpoch * 1000;

  /// Marca para una escritura local: siempre mayor que la anterior.
  int ahora() {
    final fisico = _fisico();
    _ultimo = fisico > _ultimo ? fisico : _ultimo + 1;
    return _ultimo;
  }

  /// Ajusta el reloj con una marca recibida del servidor.
  void recibir(int remoto) {
    final limite = _fisico() + desfaseMaximo.inMilliseconds * 1000;
    if (remoto > _ultimo && remoto <= limite) _ultimo = remoto;
  }

  static DateTime fecha(int hlc) =>
      DateTime.fromMillisecondsSinceEpoch(hlc ~/ 1000);

  /// Orden total de dos escrituras: gana la de mayor HLC; si empatan, la
  /// del dispositivo con id mayor (así todos los teléfonos deciden igual).
  static int comparar(int hlcA, String deviceA, int hlcB, String deviceB) {
    final c = hlcA.compareTo(hlcB);
    return c != 0 ? c : deviceA.compareTo(deviceB);
  }
}
