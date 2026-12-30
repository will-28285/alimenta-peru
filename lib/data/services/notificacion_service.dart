import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:alimentaperu_app/data/algorithm/maquina_alertas.dart';
import 'package:alimentaperu_app/data/formato.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';

/// Aviso a la usuaria de una alerta nueva o que escaló.
abstract class NotificadorAlertas {
  Future<void> mostrar(AlertaModel alerta, EventoAlerta evento);
}

/// Notificaciones locales del teléfono. Con el plan Spark no hay servidor
/// que envíe push: cada teléfono del personal calcula el DRA (también en
/// segundo plano) y se avisa a sí mismo.
class NotificacionService implements NotificadorAlertas {
  NotificacionService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _iniciado = false;

  static const canalCritico = AndroidNotificationChannel(
    'alertas_dra_critico',
    'Alertas críticas de desabastecimiento',
    description: 'Insumos que se agotan en menos de 3 días',
    importance: Importance.high,
  );
  static const canalMedio = AndroidNotificationChannel(
    'alertas_dra_medio',
    'Avisos de stock bajo',
    description: 'Insumos con menos de una semana de reserva',
    importance: Importance.defaultImportance,
  );

  /// [alTocar] recibe el id de la alerta (abre la pantalla de alertas).
  Future<void> iniciar({void Function(String? alertaId)? alTocar}) async {
    if (_iniciado || kIsWeb) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/launcher_icon'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) => alTocar?.call(r.payload),
    );
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(canalCritico);
    await android?.createNotificationChannel(canalMedio);
    _iniciado = true;
  }

  /// Android 13+ e iOS piden permiso explícito.
  Future<void> pedirPermiso() async {
    await iniciar();
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  static String titulo(AlertaModel a) => a.stockActual <= 0
      ? 'Sin stock de ${a.producto}'
      : a.esCritica
      ? 'Reponer ${a.producto} pronto'
      : 'Queda poco ${a.producto}';

  /// Texto corto y claro: cuánto dura, hasta cuándo y cuánto queda.
  static String cuerpo(AlertaModel a) {
    if (a.stockActual <= 0) {
      return 'Se acabó en el almacén. Reponer de inmediato. '
          'Toca para ver el detalle.';
    }
    final queda = Formato.conUnidad(a.stockActual, a.unidad);
    final h = a.horasRestantes;
    if (h == null) return 'Quedan $queda. Revisa el inventario.';
    final dura = h < 48
        ? 'unas ${h.round()} horas'
        : 'unos ${Formato.cantidad((h / 24 * 10).round() / 10)} días';
    final hasta = a.fechaAgotamiento == null
        ? ''
        : ' (hasta el ${DateFormat("dd/MM 'a las' HH:mm").format(a.fechaAgotamiento!)})';
    return 'Alcanza para $dura$hasta. Quedan $queda. '
        'Toca para ver el detalle.';
  }

  @override
  Future<void> mostrar(AlertaModel a, EventoAlerta evento) async {
    await iniciar();
    final canal = a.esCritica ? canalCritico : canalMedio;
    await _plugin.show(
      id: a.id.hashCode & 0x7fffffff,
      title: titulo(a),
      body: cuerpo(a),
      payload: a.id,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          canal.id,
          canal.name,
          channelDescription: canal.description,
          importance: canal.importance,
          priority: a.esCritica ? Priority.high : Priority.defaultPriority,
          category: AndroidNotificationCategory.reminder,
        ),
        iOS: const DarwinNotificationDetails(),
      ),
    );
  }
}
