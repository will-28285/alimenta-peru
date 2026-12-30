import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';

/// Historial de alertas de desabastecimiento (RF-04, insumo de RF-07).
/// Lee la copia local: funciona sin conexión. Las alertas las crea y
/// actualiza el MotorAlertas.
class AlertaService {
  AlertaService(this._almacen);

  final AlmacenLocal _almacen;

  Future<List<AlertaModel>> todas() async => [
    for (final d in await _almacen.todos(Collections.alertasPrediccion))
      AlertaModel.fromMap(d.id, d.data),
  ];

  /// Alertas abiertas en [desde, hasta), las más recientes primero.
  Future<List<AlertaModel>> alertasEntre(DateTime desde, DateTime hasta) async {
    final r = (await todas())
        .where(
          (a) =>
              a.fecha != null &&
              !a.fecha!.isBefore(desde) &&
              a.fecha!.isBefore(hasta),
        )
        .toList();
    r.sort((a, b) => b.fecha!.compareTo(a.fecha!));
    return r;
  }

  Stream<List<AlertaModel>> abiertasStream() =>
      _almacen.observar({Collections.alertasPrediccion}, () async {
        final r = (await todas()).where((a) => a.abierta).toList();
        r.sort((a, b) {
          if (a.esCritica != b.esCritica) return a.esCritica ? -1 : 1;
          return (a.horasRestantes ?? double.infinity).compareTo(
            b.horasRestantes ?? double.infinity,
          );
        });
        return r;
      });
}
