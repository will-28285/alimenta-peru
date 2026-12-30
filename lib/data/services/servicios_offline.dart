import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';
import 'package:alimentaperu_app/data/repositories/inventario_repository.dart';
import 'package:alimentaperu_app/data/roles.dart';
import 'package:alimentaperu_app/data/services/alerta_service.dart';
import 'package:alimentaperu_app/data/services/configuracion_dra_service.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/services/motor_alertas.dart';
import 'package:alimentaperu_app/data/services/notificacion_service.dart';
import 'package:alimentaperu_app/data/sync/escritor_local.dart';
import 'package:alimentaperu_app/data/sync/reloj_dispositivo.dart';
import 'package:alimentaperu_app/data/sync/sync_engine.dart';
import 'package:alimentaperu_app/data/sync/sync_remoto.dart';

/// Arma la base local, la sincronización y el motor de alertas. Lo usan la
/// app y la tarea en segundo plano (que corre en otro isolate).
class ServiciosOffline {
  ServiciosOffline._({
    required this.almacen,
    required this.reloj,
    required this.escritor,
    required this.sync,
    required this.inventario,
    required this.configuracion,
    required this.motor,
    required this.alertas,
  });

  final AlmacenLocal almacen;
  final RelojDispositivo reloj;
  final EscritorLocal escritor;
  final SyncEngine sync;
  final InventarioRepository inventario;
  final ConfiguracionDraService configuracion;
  final MotorAlertas motor;
  final AlertaService alertas;

  static Future<ServiciosOffline> crear({
    required String? Function() uid,
    FirebaseFirestore? firestore,
    ConnectivityService? conexion,
    NotificadorAlertas? notificador,
    DatabaseFactory? factory,
    String? rutaDb,
    DateTime Function()? ahora,
    String? origen,
  }) async {
    final almacen = await AlmacenLocal.abrir(factory: factory, ruta: rutaDb);
    // Antes de leer nada: la copia local debe ser de este mismo servidor.
    if (origen != null && await almacen.asegurarOrigen(origen)) {
      debugPrint('Base local: cambió el servidor; se descarga todo de nuevo');
    }
    final reloj = await RelojDispositivo.cargar(almacen, reloj: ahora);
    final escritor = EscritorLocal(almacen: almacen, reloj: reloj, uid: uid);
    final sync = SyncEngine(
      almacen: almacen,
      remoto: SyncRemoto(firestore: firestore),
      conexion: conexion ?? ConnectivityService(),
      reloj: reloj,
      ahora: ahora,
    );
    escritor.alEscribir = sync.solicitarEnvio;
    final inventario = InventarioRepository(escritor: escritor, ahora: ahora);
    final configuracion = ConfiguracionDraService(
      almacen: almacen,
      firestore: firestore,
    );
    final motor = MotorAlertas(
      inventario: inventario,
      escritor: escritor,
      predictor: configuracion.predictor,
      config: configuracion.config,
      notificador: notificador,
      ahora: ahora,
    );
    return ServiciosOffline._(
      almacen: almacen,
      reloj: reloj,
      escritor: escritor,
      sync: sync,
      inventario: inventario,
      configuracion: configuracion,
      motor: motor,
      alertas: AlertaService(almacen),
    );
  }

  /// Al fijarse el rol de la sesión. Solo el personal (admin y cocina)
  /// sincroniza el inventario: firestore.rules no deja leerlo al comensal.
  Future<void> alIniciarSesion(String rol) async {
    await almacen.guardarMeta('rol', rol);
    if (!Roles.esPersonal(rol)) return;
    sync.iniciar();
    motor.iniciar();
    _latido ??= Timer.periodic(
      const Duration(minutes: 1),
      (_) => marcarActiva(),
    );
    await marcarActiva();
  }

  Future<void> alCerrarSesion() async {
    await almacen.guardarMeta('rol', null);
    sync.detener();
    motor.detener();
    _latido?.cancel();
    _latido = null;
    await almacen.guardarMeta(claveActiva, null);
  }

  /// Mientras la app está abierta ya sincroniza y evalúa por su cuenta; la
  /// tarea en segundo plano revisa esta marca y no corre en paralelo (dos
  /// procesos escribiendo la misma base pueden trabarse).
  static const claveActiva = 'app_activa';
  static const vigenciaActiva = Duration(minutes: 3);
  Timer? _latido;

  Future<void> marcarActiva() => almacen.guardarMeta(
    claveActiva,
    '${DateTime.now().millisecondsSinceEpoch}',
  );

  /// Al pasar a segundo plano se quita la marca: la tarea puede correr.
  Future<void> marcarInactiva() => almacen.guardarMeta(claveActiva, null);

  Future<bool> appActiva() async {
    final v = int.tryParse(await almacen.meta(claveActiva) ?? '');
    if (v == null) return false;
    return DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(v)) <
        vigenciaActiva;
  }

  /// Una vuelta completa: sincroniza (si hay red) y evalúa las alertas.
  /// La usa la tarea en segundo plano.
  Future<void> ejecutarCiclo({required bool online}) async {
    if (online) {
      try {
        await sync.sincronizar();
      } catch (e) {
        debugPrint('Ciclo: sincronización fallida: $e');
      }
    }
    await motor.evaluar();
    if (online) {
      // Sube las alertas y quiebres que acaba de generar la evaluación.
      try {
        await sync.sincronizar();
      } catch (_) {}
    }
  }

  Future<void> cerrar() async {
    _latido?.cancel();
    sync.dispose();
    motor.dispose();
    await almacen.cerrar();
  }
}
