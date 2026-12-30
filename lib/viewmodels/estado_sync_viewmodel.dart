import 'dart:async';
import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';
import 'package:alimentaperu_app/data/sync/operacion.dart';
import 'package:alimentaperu_app/data/sync/sync_engine.dart';

/// Cola sin conexión y resultado de la última sincronización.
class EstadoSyncViewModel extends ChangeNotifier {
  EstadoSyncViewModel(this._sync, this._almacen) {
    _estado = _sync.estadoActual;
    _sub = _sync.estado.listen((e) {
      _estado = e;
      notifyListeners();
    });
    _subCola = _almacen.cambios
        .where((c) => c == 'outbox')
        .listen((_) => _sync.actualizarEstado());
    _sync.actualizarEstado();
  }

  final SyncEngine _sync;
  final AlmacenLocal _almacen;
  StreamSubscription<EstadoSync>? _sub;
  StreamSubscription<String>? _subCola;

  late EstadoSync _estado;
  EstadoSync get estado => _estado;

  String? _mensaje;
  String? get mensaje => _mensaje;

  Future<List<Operacion>> pendientes() => _almacen.pendientes();
  Future<List<Operacion>> rechazadas() => _almacen.rechazadas();
  Future<List<ConflictoLocal>> conflictos() => _almacen.conflictos();
  Future<Map<String, int>> historial() => _almacen.resumenHistorial();

  Future<void> sincronizarAhora() async {
    _mensaje = null;
    try {
      // A pedido de la usuaria se descarga todo: así también desaparece lo
      // que se borró en la nube (p. ej. los datos de ejemplo).
      final r = await _sync.sincronizar(completa: true);
      _mensaje = r.interrumpida
          ? 'No hay conexión con la nube. Se reintentará sola.'
          : 'Sincronizado: ${r.enviadas} enviados, '
                '${r.descargadas} actualizados'
                '${r.conflictos > 0 ? ', ${r.conflictos} conflictos resueltos' : ''}.';
    } catch (_) {
      _mensaje = 'No se pudo sincronizar. Revisa la conexión.';
    }
    notifyListeners();
  }

  Future<void> reintentar(Operacion op) async {
    await _sync.reintentar(op);
    notifyListeners();
  }

  /// Vuelve a encolar todos los rechazados de una vez.
  Future<void> reintentarTodos() async {
    for (final op in await _almacen.rechazadas()) {
      await _sync.reintentar(op);
    }
    notifyListeners();
  }

  static String descripcion(Operacion op) {
    final p = op.payload;
    switch (op.tipo) {
      case TipoOperacion.registrarMenu:
        return 'Menú: ${p['plato'] ?? ''}';
      case TipoOperacion.salidaExtraordinaria:
        return 'Salida (${p['tipo'] ?? ''}): ${p['producto'] ?? ''}';
      default:
        final que = switch (op.coleccion) {
          'Productos' => 'Ingreso de lote',
          'alertas_prediccion' => 'Alerta',
          'quiebres_stock' => 'Quiebre de stock',
          'conteos_inventario' => 'Conteo físico',
          'predicciones_consumo' => 'Predicción',
          _ => op.coleccion,
        };
        final nombre = p['nombre'] ?? p['producto'] ?? '';
        return '$que${nombre == '' ? '' : ': $nombre'}';
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _subCola?.cancel();
    super.dispose();
  }
}
