import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:alimentaperu_app/data/formato.dart';
import 'package:alimentaperu_app/data/algorithm/dra_calculator.dart';
import 'package:alimentaperu_app/data/algorithm/fifo_algorithm.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';
import 'package:alimentaperu_app/data/models/conteo_model.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/models/menu_registrado_model.dart';
import 'package:alimentaperu_app/data/models/reserva_model.dart';
import 'package:alimentaperu_app/data/models/salida_model.dart';
import 'package:alimentaperu_app/data/services/inventario_service.dart';
import 'package:alimentaperu_app/data/sync/escritor_local.dart';
import 'package:alimentaperu_app/data/sync/operacion.dart';
import 'package:alimentaperu_app/data/sync/reloj_dispositivo.dart';

/// Acceso al inventario para los ViewModels (offline-first).
///
/// Lee y escribe en la base local del teléfono, con o sin conexión. Cada
/// escritura deja una operación en la cola y el SyncEngine la envía a
/// Firestore cuando hay red. Los descuentos FEFO hechos sin conexión son
/// provisionales: el stock que se muestra es el último conocido de la nube
/// menos esos descuentos, hasta que la nube los confirma.
class InventarioRepository {
  InventarioRepository({
    required EscritorLocal escritor,
    DateTime Function()? ahora,
  }) : _escritor = escritor,
       _almacen = escritor.almacen,
       _ahora = ahora ?? DateTime.now;

  final EscritorLocal _escritor;
  final AlmacenLocal _almacen;
  final DateTime Function() _ahora;

  static const _tablasLotes = {Collections.productos, 'descuentos_pendientes'};

  // ── Lotes ─────────────────────────────────────────────────────

  /// Lotes con los descuentos aún no confirmados ya restados.
  Future<List<LoteModel>> _lotes(AlmacenLocal a) async {
    final descuentos = await a.descuentosPorLote();
    return [
      for (final d in await a.todos(Collections.productos))
        _aplicarDescuento(LoteModel.fromMap(d.id, d.data), descuentos[d.id]),
    ];
  }

  static LoteModel _aplicarDescuento(LoteModel l, double? descontado) {
    if (descontado == null || descontado <= 0) return l;
    final queda = l.cantidad - descontado;
    return queda <= 1e-9
        ? l.copyWith(cantidad: 0, estado: LoteModel.estadoAgotado)
        : l.copyWith(cantidad: queda);
  }

  Future<List<LoteModel>> obtenerLotes() => _lotes(_almacen);

  Stream<List<LoteModel>> todosLosLotesStream() =>
      _almacen.observar(_tablasLotes, obtenerLotes);

  /// Lotes guardados con el nombre mal escrito ("arroz ", "Arros") y el
  /// nombre correcto de cada uno. En pantalla ya se ven corregidos; esto
  /// sirve para arreglar también el dato en la nube.
  Future<Map<String, String>> nombresPorCorregir() async {
    final porCorregir = <String, String>{};
    for (final d in await _almacen.todos(Collections.productos)) {
      // Un lote aún no enviado a la nube se corrige al enviarse.
      if (d.dirty) continue;
      final actual = d.data['nombre'];
      if (actual is! String) continue;
      final correcto = CatalogoInsumos.normalizar(actual);
      if (correcto.isNotEmpty && correcto != actual) {
        porCorregir[d.id] = correcto;
      }
    }
    return porCorregir;
  }

  /// Deja en el teléfono el nombre ya corregido en la nube, para no volver
  /// a corregirlo antes de la próxima sincronización. Un lote con cambios
  /// propios sin enviar no se toca.
  Future<void> aplicarNombresCorregidos(Map<String, String> corregidos) async {
    if (corregidos.isEmpty) return;
    await _almacen.transaccion((tx) async {
      final docs = <DocParaGuardar>[];
      for (final e in corregidos.entries) {
        final d = await tx.obtener(Collections.productos, e.key);
        if (d == null || d.dirty) continue;
        docs.add(
          DocParaGuardar(
            d.id,
            {
              ...d.data,
              'nombre': e.value,
              'nombre_busqueda': e.value.toUpperCase(),
            },
            d.hlc,
            d.deviceId,
          ),
        );
      }
      await tx.guardarVarios(Collections.productos, docs);
    });
  }

  /// Lotes de un insumo (incluye los guardados con nombres antiguos).
  Stream<List<LoteModel>> lotesStream(String nombre) {
    final nombres = CatalogoInsumos.nombresEquivalentes(nombre).toSet();
    return todosLosLotesStream().map(
      (lotes) => lotes.where((l) => nombres.contains(l.nombre)).toList(),
    );
  }

  /// RF-02. Sin conexión queda guardado en el teléfono.
  Future<void> registrarIngreso({
    required String nombre,
    required String categoria,
    required double cantidad,
    required String unidad,
    required DateTime fechaVencimiento,
    required String procedencia,
  }) {
    final lote = LoteModel(
      id: RelojDispositivo.nuevoId(),
      nombre: CatalogoInsumos.normalizar(nombre),
      categoria: categoria,
      cantidad: cantidad,
      unidad: unidad,
      fechaVencimiento: fechaVencimiento,
      fechaIngreso: _ahora(),
      procedencia: procedencia.trim(),
    );
    return _escritor.escribir(
      coleccion: Collections.productos,
      docId: lote.id,
      data: lote.toMap(),
    );
  }

  // ── Menús ─────────────────────────────────────────────────────

  Future<List<MenuRegistradoModel>> menus({DateTime? desde}) async {
    final lista =
        [
              for (final d in await _almacen.todos(Collections.menues))
                MenuRegistradoModel.fromMap(d.id, d.data, pendiente: d.dirty),
            ]
            .where(
              (m) =>
                  desde == null ||
                  (m.fecha != null && !m.fecha!.isBefore(desde)),
            )
            .toList();
    lista.sort(
      (a, b) => (b.fecha ?? DateTime(0)).compareTo(a.fecha ?? DateTime(0)),
    );
    return lista;
  }

  Stream<List<MenuRegistradoModel>> historialMenusStream({int limite = 5}) =>
      _almacen.observar({
        Collections.menues,
      }, () async => (await menus()).take(limite).toList());

  Stream<List<MenuDelDia>> menusDelDiaStream(DateTime dia) {
    final inicio = DateTime(dia.year, dia.month, dia.day);
    final fin = inicio.add(const Duration(days: 1));
    return _almacen.observar({Collections.menues}, () async {
      return [
        for (final m in await menus(desde: inicio))
          if (m.fecha!.isBefore(fin))
            MenuDelDia(id: m.id, plato: m.plato, raciones: m.raciones.toInt()),
      ];
    });
  }

  Stream<void> cambiosEnMenus() => _almacen.cambios
      .where((c) => c == Collections.menues || c == Collections.salidas)
      .map((_) {});

  /// FEFO por fecha de vencimiento (RF-03). Funciona sin conexión: valida y
  /// descuenta con el stock del teléfono; la nube lo confirma al sincronizar.
  /// Retorna el error para la usuaria o null.
  Future<String?> registrarMenuConFifo({
    required List<Map<String, dynamic>> insumos,
    required String plato,
    required String cocinera,
    required num raciones,
    required DateTime fechaMenu,
  }) {
    final pedidos = [
      for (final i in insumos)
        {
          'producto': CatalogoInsumos.normalizar(i['producto'] as String),
          'cantidad': Formato.redondear(i['cantidad'] as num),
          'unidad': i['unidad'] as String? ?? 'kg',
        },
    ];
    return _conDescuento(
      coleccion: Collections.menues,
      tipo: TipoOperacion.registrarMenu,
      pedidos: [for (final p in pedidos) PedidoInsumo.fromMap(p)],
      incluirVencidos: false,
      data: {
        'plato': plato,
        'cocinera': cocinera,
        'raciones': raciones,
        // Platos cocinados: el tablero del mostrador los compara con los
        // servidos y los que faltan recoger.
        'preparadas': raciones,
        'fecha': Timestamp.fromDate(fechaMenu),
        'insumos': pedidos,
      },
    );
  }

  // ── Salidas extraordinarias ───────────────────────────────────

  /// Merma, transferencia o ajuste con FEFO (incluye vencidos).
  Future<String?> registrarSalidaExtraordinaria({
    required String producto,
    required double cantidad,
    required String unidad,
    required String tipo,
    required String motivo,
    required String usuarioId,
    String? causa,
  }) {
    return _conDescuento(
      coleccion: Collections.salidas,
      tipo: TipoOperacion.salidaExtraordinaria,
      pedidos: [
        PedidoInsumo(producto: producto, cantidad: cantidad, unidad: unidad),
      ],
      incluirVencidos: true,
      data: {
        'producto': CatalogoInsumos.normalizar(producto),
        // Nombre de campo existente.
        'cantidad_utilizada': Formato.redondear(cantidad),
        'unidad': unidad,
        'tipo': tipo,
        'motivo': motivo.trim(),
        if (tipo == TipoSalida.merma) 'causa': causa ?? CausaMerma.otra,
        'usuario_id': usuarioId,
        'fecha': Timestamp.fromDate(_ahora()),
      },
    );
  }

  Future<String?> _conDescuento({
    required String coleccion,
    required String tipo,
    required List<PedidoInsumo> pedidos,
    required bool incluirVencidos,
    required Map<String, dynamic> data,
  }) async {
    String? error;
    final docId = RelojDispositivo.nuevoId();
    try {
      await _escritor.escribir(
        coleccion: coleccion,
        docId: docId,
        data: data,
        tipo: tipo,
        antes: (tx, opId) async {
          final lotes = await _lotes(tx);
          final descuentos = <FifoDeduction>[];
          for (final p in pedidos) {
            final nombres = CatalogoInsumos.nombresEquivalentes(
              p.producto,
            ).toSet();
            final r = FifoAlgorithm.descontar(
              lotesDelProducto: [
                for (final l in lotes)
                  if (nombres.contains(l.nombre)) l,
              ],
              cantidad: p.cantidad,
              unidad: p.unidad,
              incluirVencidos: incluirVencidos,
              ahora: _ahora(),
            );
            if (!r.ok) {
              throw StockInsuficienteException('${r.error} de ${p.producto}');
            }
            // Dos insumos del menú pueden tocar el mismo lote.
            for (final d in r.deductions) {
              final i = lotes.indexWhere((l) => l.id == d.loteId);
              lotes[i] = lotes[i].copyWith(cantidad: d.nuevaCantidad);
            }
            descuentos.addAll(r.deductions);
          }
          final porLote = <String, double>{};
          for (final d in descuentos) {
            porLote[d.loteId] = (porLote[d.loteId] ?? 0) + d.descontado;
          }
          for (final e in porLote.entries) {
            await tx.guardarDescuento(opId, e.key, e.value);
          }
        },
      );
    } on StockInsuficienteException catch (e) {
      error = e.mensaje;
    }
    return error;
  }

  Future<List<SalidaModel>> salidasExtraordinarias() async => [
    for (final d in await _almacen.todos(Collections.salidas))
      SalidaModel.fromMap(d.id, d.data, pendiente: d.dirty),
  ];

  /// Salidas del periodo: insumos de los menús y salidas extraordinarias,
  /// de la más reciente a la más antigua.
  Future<List<SalidaRegistro>> salidasEntre(
    DateTime desde,
    DateTime hasta,
  ) async {
    bool enRango(DateTime f) => !f.isBefore(desde) && f.isBefore(hasta);
    final filas = <SalidaRegistro>[];

    for (final s in await salidasExtraordinarias()) {
      if (s.fecha == null || !enRango(s.fecha!)) continue;
      final tipo = s.tipo.isEmpty
          ? 'Salida'
          : s.tipo[0].toUpperCase() + s.tipo.substring(1).toLowerCase();
      filas.add(
        SalidaRegistro(
          hora: s.fecha!,
          producto: s.producto,
          cantidad: s.cantidad,
          unidad: s.unidad,
          motivo: s.motivo.isEmpty ? tipo : '$tipo: ${s.motivo}',
          esExtraordinaria: true,
        ),
      );
    }

    for (final menu in await menus(desde: desde)) {
      if (!enRango(menu.fecha!)) continue;
      for (final i in menu.insumos) {
        filas.add(
          SalidaRegistro(
            hora: menu.fecha!,
            producto: CatalogoInsumos.normalizar(i.producto),
            cantidad: i.cantidad,
            unidad: i.unidad,
            motivo: menu.plato.toUpperCase(),
            esExtraordinaria: false,
          ),
        );
      }
    }

    filas.sort((a, b) => b.hora.compareTo(a.hora));
    return filas;
  }

  /// Insumos usados en los menús desde [desde] (consumo para el DRA).
  /// Las mermas y transferencias no son consumo.
  Future<List<ConsumoEvento>> obtenerConsumosDesde(DateTime desde) async => [
    for (final m in await menus(desde: desde))
      for (final i in m.insumos)
        ConsumoEvento(
          producto: CatalogoInsumos.normalizar(i.producto),
          unidad: i.unidad,
          cantidad: i.cantidad.toDouble(),
          fecha: m.fecha!,
        ),
  ];

  // ── Conteo físico (exactitud del inventario) ───────────────────

  /// Stock digital de un insumo: lotes con existencias, vencidos incluidos
  /// (en el almacén también se cuentan).
  Future<double> stockDigital(String producto, String unidad) async {
    final nombres = CatalogoInsumos.nombresEquivalentes(producto).toSet();
    return (await obtenerLotes())
        .where(
          (l) =>
              l.disponible && l.unidad == unidad && nombres.contains(l.nombre),
        )
        .fold<double>(0, (s, l) => s + l.cantidad);
  }

  /// Registra el conteo y, si [ajustar] y falta producto, una salida de
  /// ajuste por la diferencia para que la app vuelva a cuadrar.
  Future<ConteoModel> registrarConteo({
    required String producto,
    required String unidad,
    required double fisico,
    required bool ajustar,
  }) async {
    final canonico = CatalogoInsumos.normalizar(producto);
    final digital = await stockDigital(canonico, unidad);
    final faltan = Formato.redondear(digital - fisico);
    final ajusta = ajustar && faltan > 1e-9;
    final conteo = ConteoModel(
      id: RelojDispositivo.nuevoId(),
      producto: canonico,
      unidad: unidad,
      fisico: fisico,
      digital: digital,
      fecha: _ahora(),
      usuarioId: _escritor.uid,
      ajustado: ajusta,
    );
    await _escritor.escribir(
      coleccion: Collections.conteosInventario,
      docId: conteo.id,
      data: conteo.toMap(),
    );
    if (ajusta) {
      await registrarSalidaExtraordinaria(
        producto: canonico,
        cantidad: faltan,
        unidad: unidad,
        tipo: TipoSalida.ajuste,
        motivo: 'Conteo físico',
        usuarioId: _escritor.uid,
      );
    }
    return conteo;
  }

  Future<List<ConteoModel>> conteos() async => [
    for (final d in await _almacen.todos(Collections.conteosInventario))
      ConteoModel.fromMap(d.id, d.data),
  ]..sort((a, b) => b.fecha.compareTo(a.fecha));
}
