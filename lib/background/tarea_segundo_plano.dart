import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';
import 'package:alimentaperu_app/data/roles.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/services/notificacion_service.dart';
import 'package:alimentaperu_app/data/services/servicios_offline.dart';
import 'package:alimentaperu_app/firebase_options.dart';

/// Tarea periódica: sincroniza y evalúa las alertas DRA aunque la app esté
/// cerrada. Android la ejecuta cada 15 minutos como mínimo (el sistema puede
/// demorarla en modo de ahorro de batería). Sin conexión igual evalúa con
/// los datos del teléfono y avisa con una notificación local.
class TareaSegundoPlano {
  static const nombre = 'alimentaperu.sync_alertas';
  static const frecuencia = Duration(minutes: 15);

  static Future<void> registrar() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      nombre,
      nombre,
      frequency: frecuencia,
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  }

  static Future<void> cancelar() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await Workmanager().cancelByUniqueName(nombre);
  }
}

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((tarea, _) async {
    ServiciosOffline? servicios;
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      // Mismo servidor que la app (emuladores en pruebas, si no producción).
      const usarEmulador = bool.fromEnvironment('USE_EMULATOR');
      if (usarEmulador) {
        const host = String.fromEnvironment(
          'EMULATOR_HOST',
          defaultValue: '10.0.2.2',
        );
        FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
        await FirebaseAuth.instance.useAuthEmulator(host, 9099);
      }
      final usuario = await FirebaseAuth.instance.authStateChanges().first;
      if (usuario == null) return true;
      servicios = await ServiciosOffline.crear(
        uid: () => usuario.uid,
        notificador: NotificacionService(),
        origen:
            '${usarEmulador ? 'emulador' : 'produccion'}:'
            '${Firebase.app().options.projectId}',
      );
      if (!Roles.esPersonal(await servicios.almacen.meta('rol'))) return true;
      // Con la app abierta, ella misma sincroniza y evalúa.
      if (await servicios.appActiva()) return true;
      await servicios.ejecutarCiclo(
        online: await ConnectivityService().isOnline,
      );
      return true;
    } catch (e) {
      debugPrint('Tarea en segundo plano: $e');
      return false; // workmanager la reintenta
    } finally {
      await servicios?.cerrar();
    }
  });
}
