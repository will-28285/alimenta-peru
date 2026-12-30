import 'package:alimentaperu_app/data/local/almacen_local.dart';
import 'package:alimentaperu_app/data/sync/operacion.dart';
import 'package:alimentaperu_app/data/sync/reloj_dispositivo.dart';

/// Una escritura para [EscritorLocal.escribirVarios].
class EscrituraLocal {
  final String coleccion;
  final String docId;
  final Map<String, dynamic> data;
  const EscrituraLocal(this.coleccion, this.docId, this.data);
}

/// Toda escritura de la app pasa por aquí: guarda el documento en el
/// teléfono y encola la operación en la misma transacción SQLite. Así nunca
/// queda un cambio local sin su operación, ni una operación sin su cambio.
class EscritorLocal {
  EscritorLocal({
    required this.almacen,
    required this.reloj,
    required String? Function() uid,
    void Function()? alEscribir,
  }) : _uid = uid,
       _alEscribir = alEscribir;

  final AlmacenLocal almacen;
  final RelojDispositivo reloj;
  final String? Function() _uid;

  /// Normalmente `SyncEngine.solicitar`.
  void Function()? _alEscribir;
  set alEscribir(void Function()? f) => _alEscribir = f;

  String get deviceId => reloj.deviceId;
  String get uid => _uid() ?? '';

  /// Guarda [data] en [coleccion]/[docId] y encola su envío.
  ///
  /// [tipo] y [payload] permiten encolar un comando (p. ej. registrar menú)
  /// en lugar de un upsert. [antes] corre dentro de la transacción con el
  /// id de la operación, para guardar datos asociados.
  Future<void> escribir({
    required String coleccion,
    required String docId,
    required Map<String, dynamic> data,
    String tipo = TipoOperacion.upsert,
    Map<String, dynamic>? payload,
    Future<void> Function(AlmacenLocal tx, String opId)? antes,
  }) async {
    await almacen.transaccion((tx) async {
      final hlc = await reloj.marcar(tx);
      final opId = RelojDispositivo.nuevoId();
      await antes?.call(tx, opId);
      await tx.guardar(
        coleccion,
        docId,
        data,
        hlc: hlc,
        deviceId: deviceId,
        dirty: true,
      );
      await tx.encolar(
        Operacion(
          id: opId,
          tipo: tipo,
          coleccion: coleccion,
          docId: docId,
          payload: payload ?? data,
          hlc: hlc,
          deviceId: deviceId,
          uid: uid,
        ),
      );
    });
    _alEscribir?.call();
  }

  /// Varios upserts en una sola transacción y un solo aviso de envío. El
  /// motor de alertas guarda así sus 15–30 documentos de cada evaluación;
  /// de a uno, cada uno era una transacción y un envío aparte.
  Future<void> escribirVarios(List<EscrituraLocal> escrituras) async {
    if (escrituras.isEmpty) return;
    await almacen.transaccion((tx) async {
      for (final e in escrituras) {
        final hlc = reloj.hlc.ahora();
        await tx.guardar(
          e.coleccion,
          e.docId,
          e.data,
          hlc: hlc,
          deviceId: deviceId,
          dirty: true,
        );
        await tx.encolar(
          Operacion(
            id: RelojDispositivo.nuevoId(),
            tipo: TipoOperacion.upsert,
            coleccion: e.coleccion,
            docId: e.docId,
            payload: e.data,
            hlc: hlc,
            deviceId: deviceId,
            uid: uid,
          ),
        );
      }
      await tx.guardarMeta('hlc', '${reloj.hlc.ultimo}');
    });
    _alEscribir?.call();
  }
}
