import 'package:uuid/uuid.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';
import 'package:alimentaperu_app/data/sync/hlc.dart';

/// Identidad del teléfono y su reloj HLC, guardados en la base local para
/// que sobrevivan al cierre de la app.
class RelojDispositivo {
  RelojDispositivo(this.deviceId, this.hlc);

  final String deviceId;
  final Hlc hlc;

  static Future<RelojDispositivo> cargar(
    AlmacenLocal almacen, {
    DateTime Function()? reloj,
  }) async {
    var id = await almacen.meta('device_id');
    if (id == null) {
      id = const Uuid().v4();
      await almacen.guardarMeta('device_id', id);
    }
    final ultimo = int.tryParse(await almacen.meta('hlc') ?? '') ?? 0;
    return RelojDispositivo(id, Hlc(ultimo: ultimo, reloj: reloj));
  }

  /// Marca HLC para una escritura local; queda guardada en [tx].
  Future<int> marcar(AlmacenLocal tx) async {
    final v = hlc.ahora();
    await tx.guardarMeta('hlc', '$v');
    return v;
  }

  static String nuevoId() => const Uuid().v4();
}
