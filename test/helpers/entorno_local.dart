import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/repositories/inventario_repository.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/services/notificacion_service.dart';
import 'package:alimentaperu_app/data/services/servicios_offline.dart';

class MockConnectivity extends Mock implements ConnectivityService {}

/// Base local en memoria + Firestore falso, armados igual que en la app.
class EntornoLocal {
  EntornoLocal._(this.db, this.servicios, this.conexion, this._online);

  final FakeFirebaseFirestore db;
  final ServiciosOffline servicios;
  final MockConnectivity conexion;
  final StreamController<bool> _online;

  InventarioRepository get inventario => servicios.inventario;

  static Future<EntornoLocal> crear({
    FakeFirebaseFirestore? db,
    bool online = true,
    DateTime Function()? ahora,
    String uid = 'cocina1',
    NotificadorAlertas? notificador,
  }) async {
    sqfliteFfiInit();
    final fs = db ?? FakeFirebaseFirestore();
    final conexion = MockConnectivity();
    final estado = StreamController<bool>.broadcast();
    when(() => conexion.isOnline).thenAnswer((_) async => online);
    when(() => conexion.onStatus).thenAnswer((_) => estado.stream);
    final servicios = await ServiciosOffline.crear(
      uid: () => uid,
      firestore: fs,
      conexion: conexion,
      notificador: notificador,
      factory: databaseFactoryFfi,
      rutaDb: inMemoryDatabasePath,
      ahora: ahora,
    );
    return EntornoLocal._(fs, servicios, conexion, estado);
  }

  /// Descarga lo que haya en Firestore y envía la cola.
  Future<void> sincronizar() => servicios.sync.sincronizar();

  Future<String> crearLoteRemoto(
    String nombre,
    double cantidad,
    DateTime? vence, {
    String unidad = 'kg',
    String? id,
  }) async {
    final ref = id == null
        ? db.collection(Collections.productos).doc()
        : db.collection(Collections.productos).doc(id);
    await ref.set({
      'nombre': nombre,
      'categoria': 'Abarrotes',
      'cantidad': cantidad,
      'unidad': unidad,
      'estado': 'Disponible',
      'fecha_vencimiento': vence == null ? null : Timestamp.fromDate(vence),
    });
    return ref.id;
  }

  Future<double> cantidadRemota(String id) async {
    final d = await db.collection(Collections.productos).doc(id).get();
    return (d.data()!['cantidad'] as num).toDouble();
  }

  Future<void> cerrar() async {
    await _online.close();
    await servicios.cerrar();
  }
}
