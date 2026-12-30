import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/formato.dart';
import 'package:alimentaperu_app/data/algorithm/semaforo_vencimiento.dart';
import 'package:alimentaperu_app/data/algorithm/validacion_lote.dart';
import 'package:alimentaperu_app/data/models/menu_registrado_model.dart';
import 'package:alimentaperu_app/data/models/reserva_model.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/repositories/inventario_repository.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/models/salida_model.dart';
import 'package:alimentaperu_app/data/services/correccion_nombres_service.dart';
import 'package:alimentaperu_app/data/services/inventario_service.dart';

class InventarioViewModel extends ChangeNotifier {
  InventarioViewModel(this._repository, this._auth, {this.correccion});

  /// Corrige en la nube los nombres mal escritos (null en las pruebas).
  final CorreccionNombresService? correccion;

  bool _nombresRevisados = false;

  /// Corrige en la nube los lotes con el nombre mal escrito, en silencio
  /// (en pantalla ya se ven corregidos) y una vez por sesión. Sin conexión
  /// o sin permiso no hace nada y se intenta la próxima vez. Devuelve
  /// cuántos corrigió.
  Future<int> corregirNombres() async {
    final servicio = correccion;
    if (servicio == null || _nombresRevisados) return 0;
    try {
      final porCorregir = await _repository.nombresPorCorregir();
      final n = await servicio.corregir(porCorregir);
      await _repository.aplicarNombresCorregidos(porCorregir);
      _nombresRevisados = true;
      if (n > 0) debugPrint('Inventario: $n nombres de lotes corregidos');
      return n;
    } catch (e) {
      debugPrint('Inventario: no se pudieron corregir nombres ($e)');
      return 0;
    }
  }

  final InventarioRepository _repository;
  final AuthService _auth;

  bool _guardando = false;
  bool get guardando => _guardando;

  /// Todos los lotes con stock, del que vence antes al que vence después.
  Stream<List<LoteModel>> lotesConStock() => _repository
      .todosLosLotesStream()
      .map((lotes) => ordenarPorVencimiento(lotes.where((l) => l.disponible)));

  static List<LoteModel> ordenarPorVencimiento(Iterable<LoteModel> lotes) =>
      lotes.toList()..sort((a, b) {
        final fa = a.fechaVencimiento, fb = b.fechaVencimiento;
        if (fa == null) return fb == null ? 0 : 1;
        if (fb == null) return -1;
        return fa.compareTo(fb);
      });

  /// Filtro del panel de reportes; [semaforo] null = todos.
  static List<LoteModel> filtrarPorSemaforo(
    List<LoteModel> lotes,
    Semaforo? semaforo,
    DateTime hoy,
  ) {
    if (semaforo == null) return lotes;
    return lotes.where((l) => l.semaforo(hoy: hoy) == semaforo).toList();
  }

  /// Stock total por insumo y unidad. Un mismo insumo escrito distinto
  /// ("Arroz", "arroz ") se suma en una sola fila, y una unidad que quedó en
  /// cero no se muestra si el insumo tiene stock en otra. Un insumo sin
  /// stock en ninguna unidad aparece una sola vez, en 0 (agotado).
  static List<({String nombre, String unidad, double total})> stockTotal(
    List<LoteModel> lotes,
  ) {
    final nombres = <String, String>{};
    final conNombre = <String>{};
    final totales = <String, Map<String, double>>{};
    for (final l in lotes) {
      final nombre = l.nombre.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (nombre.isEmpty) continue;
      final clave = nombre.toLowerCase();
      // Se muestra el nombre escrito en el primer lote con stock.
      if (!nombres.containsKey(clave) ||
          (l.disponible && !conNombre.contains(clave))) {
        nombres[clave] = nombre;
        if (l.disponible) conNombre.add(clave);
      }
      final porUnidad = totales.putIfAbsent(clave, () => {});
      final unidad = l.unidad.trim();
      porUnidad[unidad] =
          (porUnidad[unidad] ?? 0) + (l.disponible ? l.cantidad : 0);
    }
    final filas = <({String nombre, String unidad, double total})>[];
    for (final e in totales.entries) {
      final conStock = e.value.entries.where((u) => u.value > 0).toList();
      final unidades = conStock.isEmpty ? [e.value.entries.first] : conStock;
      for (final u in unidades) {
        filas.add((
          nombre: nombres[e.key]!,
          unidad: u.key,
          total: Formato.redondear(u.value),
        ));
      }
    }
    return filas..sort(
      (x, y) => x.nombre.toLowerCase().compareTo(y.nombre.toLowerCase()),
    );
  }

  Stream<List<LoteModel>> todosLosLotes() => _repository.todosLosLotesStream();

  /// Menús registrados para el día [dia].
  Stream<List<MenuDelDia>> menusDelDia(DateTime dia) =>
      _repository.menusDelDiaStream(dia);

  /// Lotes con stock del insumo, del que vence antes al que vence después.
  Stream<List<LoteModel>> lotesDisponibles(String nombre) => _repository
      .lotesStream(nombre)
      .map((lotes) => ordenarPorVencimiento(lotes.where((l) => l.disponible)));

  /// Avisa cuando cambian los menús, para recalcular el reporte de salidas.
  Stream<void> cambiosEnMenus() => _repository.cambiosEnMenus();

  /// RF-02. Retorna el mensaje de error, o null si se guardó.
  Future<String?> registrarIngreso({
    required String? nombre,
    required String? categoria,
    required double? cantidad,
    required String? unidad,
    required DateTime? fechaVencimiento,
    required String? procedencia,
  }) async {
    final error = ValidacionLote.validar(
      insumo: nombre,
      cantidad: cantidad,
      unidad: unidad,
      procedencia: procedencia,
      fechaVencimiento: fechaVencimiento,
    );
    if (error != null) return error;
    if (categoria == null) return 'Elige la categoría.';

    return _ejecutar(() async {
      await _repository.registrarIngreso(
        nombre: nombre!,
        categoria: categoria,
        cantidad: cantidad!,
        unidad: unidad!,
        fechaVencimiento: fechaVencimiento!,
        procedencia: procedencia!,
      );
      return null;
    });
  }

  /// Merma, transferencia o ajuste (RF-03). Retorna error o null.
  Future<String?> registrarSalidaExtraordinaria({
    required String? producto,
    required double? cantidad,
    required String? unidad,
    required String? tipo,
    required String? motivo,
    String? causa,
  }) async {
    final error = validarSalida(
      producto: producto,
      cantidad: cantidad,
      unidad: unidad,
      tipo: tipo,
      motivo: motivo,
      causa: causa,
    );
    if (error != null) return error;
    return _ejecutar(
      () => _repository.registrarSalidaExtraordinaria(
        producto: producto!,
        cantidad: cantidad!,
        unidad: unidad!,
        tipo: tipo!,
        motivo: motivo!,
        causa: causa,
        usuarioId: _auth.currentUid ?? '',
      ),
    );
  }

  String? validarSalida({
    required String? producto,
    required double? cantidad,
    required String? unidad,
    required String? tipo,
    required String? motivo,
    String? causa,
  }) {
    if (tipo == null || !TipoSalida.todos.contains(tipo)) {
      return 'Elige el tipo de salida.';
    }
    if (tipo == TipoSalida.merma && !CausaMerma.todas.contains(causa)) {
      return 'Elige la causa de la merma.';
    }
    if (producto == null) return 'Elige el insumo.';
    if (cantidad == null || cantidad.isNaN || cantidad <= 0) {
      return 'La cantidad debe ser mayor que cero.';
    }
    if (unidad == null) return 'Elige la unidad.';
    if (motivo == null || motivo.trim().isEmpty) {
      return 'Escribe el motivo de la salida.';
    }
    return null;
  }

  Future<String?> _ejecutar(Future<String?> Function() accion) async {
    _guardando = true;
    notifyListeners();
    try {
      return await accion();
    } catch (_) {
      return 'No se pudo guardar. Intenta de nuevo.';
    } finally {
      _guardando = false;
      notifyListeners();
    }
  }

  /// Reporte de salidas entre dos días, ambos incluidos.
  Future<List<SalidaRegistro>> salidasConsolidadas({
    required DateTime start,
    required DateTime end,
  }) {
    return _repository.salidasEntre(
      DateTime(start.year, start.month, start.day),
      DateTime(end.year, end.month, end.day).add(const Duration(days: 1)),
    );
  }
}
