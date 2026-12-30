import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/donacion_model.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';

class DonacionYaProcesadaException implements Exception {
  const DonacionYaProcesadaException();

  @override
  String toString() => 'Esta donación ya fue procesada.';
}

class DonacionService {
  DonacionService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference get _col => _db.collection(Collections.donaciones);

  static const estadoPendiente = 'Pendiente';
  static const estadoCompletada = 'Completada';

  Stream<List<DonacionModel>> pendientesStream() {
    return _col
        .where('estado', isEqualTo: estadoPendiente)
        .snapshots()
        .map((s) => _masRecientesPrimero(s.docs));
  }

  Stream<List<DonacionModel>> porDonanteStream(String uid) {
    return _col
        .where('donanteID', isEqualTo: uid)
        .snapshots()
        .map((s) => _masRecientesPrimero(s.docs));
  }

  /// Las que aún no confirma el servidor (fecha nula) van primero.
  static List<DonacionModel> _masRecientesPrimero(
    List<QueryDocumentSnapshot> docs,
  ) {
    final lista = docs.map(DonacionModel.fromFirestore).toList();
    final futuro = DateTime(9999);
    lista.sort(
      (a, b) =>
          (b.fechaRegistro ?? futuro).compareTo(a.fechaRegistro ?? futuro),
    );
    return lista;
  }

  /// Donaciones registradas en [desde, hasta) — reporte de RF-07.
  Future<List<DonacionModel>> donacionesEntre(
    DateTime desde,
    DateTime hasta,
  ) async {
    final snap = await _col
        .where(
          'fecha_registro',
          isGreaterThanOrEqualTo: Timestamp.fromDate(desde),
        )
        .where('fecha_registro', isLessThan: Timestamp.fromDate(hasta))
        .orderBy('fecha_registro')
        .get();
    return snap.docs.map(DonacionModel.fromFirestore).toList();
  }

  Future<void> registrar({
    required String donanteId,
    required String productoNombre,
    required num cantidadDonada,
    required String unidad,
    required String categoria,
    required DateTime fechaVencimiento,
    required String procedencia,
  }) {
    return _col.add({
      'donanteID': donanteId,
      'producto': CatalogoInsumos.normalizar(productoNombre),
      'procedencia': procedencia,
      'cantidad': cantidadDonada,
      'unidad': unidad,
      'categoria': categoria,
      'fecha_vencimiento': Timestamp.fromDate(fechaVencimiento),
      'fecha_registro': FieldValue.serverTimestamp(),
      'estado': estadoPendiente,
    });
  }

  /// Aprueba la donación y la ingresa al inventario como lote. Relee la
  /// donación dentro de la transacción: si dos personas la aprueban a la
  /// vez, solo una la ingresa (la otra recibe [DonacionYaProcesadaException]).
  Future<void> validarEIngresarInventario(String donacionId) {
    final ref = _col.doc(donacionId);
    return _db.runTransaction((transaction) async {
      final snap = await transaction.get(ref);
      final data = snap.data() as Map<String, dynamic>?;
      if (data == null || data['estado'] != estadoPendiente) {
        throw const DonacionYaProcesadaException();
      }
      final producto = CatalogoInsumos.normalizar(
        data['producto'] as String? ?? 'Otros',
      );
      final cantidadDonada = (data['cantidad'] ?? 0).toDouble();

      transaction.update(ref, {'estado': estadoCompletada});

      final nuevoProductoRef = _db.collection(Collections.productos).doc();
      transaction.set(nuevoProductoRef, {
        'nombre': producto,
        'categoria': data['categoria'] ?? 'General',
        'cantidad': cantidadDonada,
        'unidad': data['unidad'] ?? 'kg',
        'fecha_vencimiento': data['fecha_vencimiento'],
        'fecha_ingreso': FieldValue.serverTimestamp(),
        'procedencia': data['procedencia'] ?? 'Donación',
        'estado': LoteModel.estadoDisponible,
        // Para que los teléfonos lo descarguen en la sincronización.
        '_sync_ts': FieldValue.serverTimestamp(),
      });

      final movRef = _db.collection(Collections.movimientos).doc();
      transaction.set(movRef, {
        'tipo': 'INGRESO',
        'producto': producto,
        'cantidad': cantidadDonada,
        'fecha': FieldValue.serverTimestamp(),
        'detalle': 'Donación - Lote individual',
        'unidad': data['unidad'] ?? 'kg',
      });
    });
  }
}
