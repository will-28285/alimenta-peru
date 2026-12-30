import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:alimentaperu_app/data/algorithm/fifo_algorithm.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/sync/hlc.dart';
import 'package:alimentaperu_app/data/sync/operacion.dart';

/// Lo que dejó una operación en la nube.
class ResultadoRemoto {
  final String resultado;

  /// Documentos tal como quedaron en Firestore: colección → id → datos.
  /// El motor los copia al teléfono sin esperar la siguiente descarga.
  final Map<String, Map<String, Map<String, dynamic>>> docs;
  final List<Map<String, dynamic>> faltantes;

  const ResultadoRemoto(
    this.resultado, {
    this.docs = const {},
    this.faltantes = const [],
  });
}

/// Documento descargado de Firestore.
class DocRemoto {
  final String id;
  final Map<String, dynamic> data;
  const DocRemoto(this.id, this.data);

  int get hlc => (data['hlc'] as num?)?.toInt() ?? 0;
  String get deviceId => data['device_id'] as String? ?? '';
  DateTime? get syncTs => data['_sync_ts'] is Timestamp
      ? (data['_sync_ts'] as Timestamp).toDate()
      : null;
}

/// Error que no se arregla reintentando (permisos o datos inválidos).
bool esErrorPermanente(Object e) =>
    e is FirebaseException &&
    (e.code == 'permission-denied' || e.code == 'invalid-argument');

/// Lado Firestore de la sincronización. Cada operación se aplica en una
/// transacción que también crea `sync_ops/{opId}`: si la operación llega dos
/// veces (reintento tras un corte), la segunda ve la marca y no hace nada.
///
/// Con el plan Spark no hay Cloud Functions: esta lógica corre en el
/// teléfono que sincroniza, y firestore.rules valida LWW y la marca.
class SyncRemoto {
  SyncRemoto({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Campo con la hora del servidor de la última escritura; la descarga
  /// incremental pide los documentos con un valor mayor al último visto.
  static const campoSync = '_sync_ts';

  CollectionReference<Map<String, dynamic>> _col(String c) => _db.collection(c);

  Future<ResultadoRemoto> aplicar(Operacion op) {
    switch (op.tipo) {
      case TipoOperacion.upsert:
        return _upsert(op);
      case TipoOperacion.registrarMenu:
      case TipoOperacion.salidaExtraordinaria:
        return _comandoFefo(op);
      default:
        throw ArgumentError('Operación desconocida: ${op.tipo}');
    }
  }

  Map<String, dynamic> _marca(Operacion op, String resultado, [List? falt]) => {
    'tipo': op.tipo,
    'coleccion': op.coleccion,
    'doc_id': op.docId,
    'device_id': op.deviceId,
    'uid': op.uid,
    'creada_en': Timestamp.fromDate(op.creadaEn),
    'sincronizada_en': FieldValue.serverTimestamp(),
    'intentos': op.intentos + 1,
    'resultado': resultado,
    if (falt != null && falt.isNotEmpty) 'faltantes': falt,
  };

  /// Last-write-wins: se escribe solo si la versión local es más reciente
  /// que la de la nube (HLC y, si empatan, id del dispositivo).
  Future<ResultadoRemoto> _upsert(Operacion op) {
    final marcaRef = _col(Collections.syncOps).doc(op.id);
    final ref = _col(op.coleccion).doc(op.docId);
    return _db.runTransaction((tx) async {
      final lecturas = await Future.wait([tx.get(marcaRef), tx.get(ref)]);
      final marca = lecturas[0];
      if (_yaProcesada(marca)) {
        return ResultadoRemoto(marca.data()!['resultado'] as String);
      }
      final remoto = lecturas[1];
      if (remoto.exists) {
        final r = DocRemoto(remoto.id, remoto.data()!);
        if (Hlc.comparar(r.hlc, r.deviceId, op.hlc, op.deviceId) > 0) {
          tx.set(marcaRef, _marca(op, ResultadoOperacion.descartadaLww));
          return ResultadoRemoto(
            ResultadoOperacion.descartadaLww,
            docs: {
              op.coleccion: {op.docId: r.data},
            },
          );
        }
      }
      final data = {
        ...op.payload,
        'hlc': op.hlc,
        'device_id': op.deviceId,
        campoSync: FieldValue.serverTimestamp(),
      };
      tx.set(ref, data);
      tx.set(marcaRef, _marca(op, ResultadoOperacion.aplicada));
      return ResultadoRemoto(
        ResultadoOperacion.aplicada,
        docs: {
          op.coleccion: {op.docId: data},
        },
      );
    });
  }

  /// Menú o salida extraordinaria: el teléfono ya descontó de forma
  /// provisional; aquí se vuelve a calcular FEFO con el stock real de la
  /// nube. Si no alcanza (otro teléfono usó el stock), se descuenta lo que
  /// hay y el resto queda como faltante: la comida ya se preparó.
  Future<ResultadoRemoto> _comandoFefo(Operacion op) async {
    final esMenu = op.tipo == TipoOperacion.registrarMenu;
    final pedidos = esMenu
        ? [
            for (final raw in (op.payload['insumos'] as List? ?? const []))
              Map<String, dynamic>.from(raw as Map),
          ]
        : [
            {
              'producto': op.payload['producto'],
              'cantidad': op.payload['cantidad_utilizada'],
              'unidad': op.payload['unidad'],
            },
          ];

    // Las consultas no pueden ir dentro de la transacción: primero se
    // buscan los lotes candidatos y luego se releen dentro de ella.
    final snaps = await Future.wait(
      pedidos.map(
        (p) => _col(Collections.productos)
            .where(
              'nombre',
              whereIn: CatalogoInsumos.nombresEquivalentes(
                p['producto'] as String,
              ),
            )
            .get(),
      ),
    );
    final idsPorPedido = [
      for (final snap in snaps)
        [
          for (final d in snap.docs)
            if (LoteModel.fromMap(d.id, d.data()).disponible) d.id,
        ],
    ];
    final todos = idsPorPedido.expand((x) => x).toSet();
    final marcaRef = _col(Collections.syncOps).doc(op.id);
    final docRef = _col(op.coleccion).doc(op.docId);

    return _db.runTransaction((tx) async {
      final lotes = <String, LoteModel>{};
      final leidos = await Future.wait([
        tx.get(marcaRef),
        for (final id in todos) tx.get(_col(Collections.productos).doc(id)),
      ]);
      final marca = leidos.first;
      if (_yaProcesada(marca)) {
        return ResultadoRemoto(marca.data()!['resultado'] as String);
      }
      for (final s in leidos.skip(1)) {
        if (s.exists) lotes[s.id] = LoteModel.fromMap(s.id, s.data()!);
      }

      final faltantes = <Map<String, dynamic>>[];
      final modificados = <String>{};
      for (var i = 0; i < pedidos.length; i++) {
        final p = pedidos[i];
        final r = FifoAlgorithm.descontar(
          lotesDelProducto: [
            for (final id in idsPorPedido[i])
              if (lotes[id] != null) lotes[id]!,
          ],
          cantidad: (p['cantidad'] as num).toDouble(),
          unidad: p['unidad'] as String? ?? 'kg',
          incluirVencidos: !esMenu,
          permitirFaltante: true,
          ahora: op.creadaEn,
        );
        for (final d in r.deductions) {
          lotes[d.loteId] = lotes[d.loteId]!.copyWith(
            cantidad: d.nuevaCantidad,
            estado: d.agota ? LoteModel.estadoAgotado : null,
          );
          modificados.add(d.loteId);
        }
        if (r.faltante > 0) {
          faltantes.add({
            'producto': CatalogoInsumos.normalizar(p['producto'] as String),
            'cantidad': r.faltante,
            'unidad': p['unidad'] ?? 'kg',
          });
        }
      }

      final docsLotes = <String, Map<String, dynamic>>{};
      for (final id in modificados) {
        final l = lotes[id]!;
        final cambios = {
          'cantidad': l.cantidad,
          'estado': l.estado,
          campoSync: FieldValue.serverTimestamp(),
        };
        tx.update(_col(Collections.productos).doc(id), cambios);
        docsLotes[id] = l.toMap();
      }
      final data = {
        ...op.payload,
        'faltantes': faltantes,
        'hlc': op.hlc,
        'device_id': op.deviceId,
        campoSync: FieldValue.serverTimestamp(),
      };
      tx.set(docRef, data);
      final resultado = faltantes.isEmpty
          ? ResultadoOperacion.aplicada
          : ResultadoOperacion.aplicadaConFaltante;
      tx.set(marcaRef, _marca(op, resultado, faltantes));
      return ResultadoRemoto(
        resultado,
        faltantes: faltantes,
        docs: {
          Collections.productos: docsLotes,
          op.coleccion: {op.docId: data},
        },
      );
    });
  }

  /// La operación ya se aplicó (o se descartó por LWW). Una marca
  /// "rechazada" no cuenta: al reintentar se vuelve a aplicar.
  static bool _yaProcesada(DocumentSnapshot<Map<String, dynamic>> marca) =>
      marca.exists &&
      marca.data()!['resultado'] != ResultadoOperacion.rechazada;

  /// Deja constancia de una operación que no se pudo aplicar.
  Future<void> registrarRechazo(Operacion op, String error) =>
      _col(Collections.syncOps).doc(op.id).set({
        ..._marca(op, ResultadoOperacion.rechazada),
        'error': error,
      });

  /// Documentos de [coleccion] escritos después de [desde] (todos si es
  /// null). Siempre consulta el servidor, nunca la caché.
  Future<List<DocRemoto>> cambiosDesde(
    String coleccion,
    DateTime? desde,
  ) async {
    Query<Map<String, dynamic>> q = _col(coleccion);
    if (desde != null) {
      q = q.where(campoSync, isGreaterThan: Timestamp.fromDate(desde));
    }
    final snap = await q.get(const GetOptions(source: Source.server));
    return [for (final d in snap.docs) DocRemoto(d.id, d.data())];
  }
}
