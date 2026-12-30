/// Tipos de operación de la cola sin conexión (outbox).
class TipoOperacion {
  /// Crea o reemplaza un documento completo. Conflictos: gana el HLC mayor.
  static const upsert = 'upsert';

  /// Menú con descuento FEFO. El servidor vuelve a asignar los lotes.
  static const registrarMenu = 'registrar_menu';

  /// Merma, transferencia o ajuste con descuento FEFO.
  static const salidaExtraordinaria = 'salida_extraordinaria';
}

/// Cómo terminó una operación al llegar a la nube. Se guarda en `sync_ops`
/// y es la base del indicador de transacciones sincronizadas.
class ResultadoOperacion {
  static const aplicada = 'aplicada';

  /// El stock del servidor no alcanzó: se descontó lo que había y el resto
  /// quedó registrado como faltante (otro teléfono lo usó antes).
  static const aplicadaConFaltante = 'aplicada_con_faltante';

  /// En la nube había una versión más reciente del documento (LWW).
  static const descartadaLww = 'descartada_lww';

  /// Error permanente (permisos o datos inválidos): no se reintenta.
  static const rechazada = 'rechazada';

  /// Sincronizada sin pérdida de datos: aplicada o resuelta por LWW.
  static bool esCorrecta(String r) =>
      r == aplicada || r == aplicadaConFaltante || r == descartadaLww;
}

class EstadoOperacion {
  static const pendiente = 'pendiente';
  static const rechazada = 'rechazada';
}

/// Una escritura hecha en el teléfono que falta enviar a Firestore.
class Operacion {
  final String id;
  final String tipo;
  final String coleccion;
  final String docId;
  final Map<String, dynamic> payload;
  final int hlc;
  final String deviceId;
  final String uid;
  final int intentos;
  final String estado;
  final String? ultimoError;

  /// Milisegundos desde época; antes de esa hora no se reintenta.
  final int proximoIntento;

  const Operacion({
    required this.id,
    required this.tipo,
    required this.coleccion,
    required this.docId,
    required this.payload,
    required this.hlc,
    required this.deviceId,
    required this.uid,
    this.intentos = 0,
    this.estado = EstadoOperacion.pendiente,
    this.ultimoError,
    this.proximoIntento = 0,
  });

  DateTime get creadaEn => DateTime.fromMillisecondsSinceEpoch(hlc ~/ 1000);

  /// Espera antes del reintento n: 30 s, 1 min, 2 min… hasta 30 min.
  static Duration espera(int intentos) {
    final s = 30 * (1 << (intentos.clamp(0, 6)));
    return Duration(seconds: s > 1800 ? 1800 : s);
  }
}
