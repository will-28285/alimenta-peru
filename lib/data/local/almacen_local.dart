import 'dart:async';
import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:alimentaperu_app/data/local/codec_firestore.dart';
import 'package:alimentaperu_app/data/sync/operacion.dart';

/// Documento guardado en el teléfono.
class DocLocal {
  final String coleccion;
  final String id;
  final Map<String, dynamic> data;

  /// HLC de la última escritura (0 si vino de un documento antiguo).
  final int hlc;
  final String deviceId;

  /// Tiene cambios locales que aún no llegan a la nube.
  final bool dirty;

  /// Datos tal como están guardados (JSON); sirve para saber si un
  /// documento descargado cambió sin decodificar nada.
  final String crudo;

  const DocLocal({
    required this.coleccion,
    required this.id,
    required this.data,
    this.hlc = 0,
    this.deviceId = '',
    this.dirty = false,
    this.crudo = '',
  });
}

/// Documento para [AlmacenLocal.guardarVarios].
class DocParaGuardar {
  final String id;
  final Map<String, dynamic> data;
  final int hlc;
  final String deviceId;
  final String? crudo;
  const DocParaGuardar(
    this.id,
    this.data,
    this.hlc,
    this.deviceId, {
    this.crudo,
  });
}

/// Conflicto resuelto por LWW, para auditoría.
class ConflictoLocal {
  final String coleccion;
  final String docId;
  final String ganador;
  final DateTime fecha;

  const ConflictoLocal(this.coleccion, this.docId, this.ganador, this.fecha);
}

/// Base SQLite del teléfono: copia de las colecciones del inventario, cola
/// de operaciones pendientes (outbox) y datos de la sincronización.
///
/// Es la fuente de verdad de las pantallas: se lee y escribe aquí, con o sin
/// conexión, y el [SyncEngine] la mantiene al día con Firestore.
class AlmacenLocal {
  AlmacenLocal._(this._ex, this._cambios, [this._enTransaccion]);

  final DatabaseExecutor _ex;
  final StreamController<String> _cambios;

  /// Colecciones cambiadas dentro de una transacción; se avisan al confirmar.
  final Set<String>? _enTransaccion;

  static const _version = 1;

  static Future<AlmacenLocal> abrir({
    DatabaseFactory? factory,
    String? ruta,
  }) async {
    final f = factory ?? databaseFactory;
    final path =
        ruta ?? p.join(await f.getDatabasesPath(), 'alimentaperu_local.db');
    final db = await f.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _version,
        // Cada apertura es independiente (la tarea en segundo plano abre
        // la suya; en pruebas, cada base en memoria es nueva).
        singleInstance: false,
        // La app y la tarea en segundo plano abren la base a la vez. Con WAL
        // las lecturas no esperan a las escrituras, y busy_timeout hace que
        // una escritura espere su turno en lugar de fallar al instante.
        onConfigure: (db) async {
          try {
            await db.rawQuery('PRAGMA journal_mode=WAL');
          } catch (_) {}
          try {
            await db.rawQuery('PRAGMA busy_timeout=5000');
          } catch (_) {}
        },
        onCreate: (db, _) => _crearEsquema(db),
      ),
    );
    return AlmacenLocal._(db, StreamController<String>.broadcast());
  }

  static Future<void> _crearEsquema(Database db) async {
    final b = db.batch()
      ..execute('''
        CREATE TABLE docs(
          coleccion TEXT NOT NULL,
          id TEXT NOT NULL,
          data TEXT NOT NULL,
          hlc INTEGER NOT NULL DEFAULT 0,
          device_id TEXT NOT NULL DEFAULT '',
          dirty INTEGER NOT NULL DEFAULT 0,
          PRIMARY KEY (coleccion, id))''')
      ..execute('''
        CREATE TABLE outbox(
          op_id TEXT PRIMARY KEY,
          tipo TEXT NOT NULL,
          coleccion TEXT NOT NULL,
          doc_id TEXT NOT NULL,
          payload TEXT NOT NULL,
          hlc INTEGER NOT NULL,
          device_id TEXT NOT NULL,
          uid TEXT NOT NULL,
          intentos INTEGER NOT NULL DEFAULT 0,
          estado TEXT NOT NULL DEFAULT 'pendiente',
          ultimo_error TEXT,
          proximo_intento INTEGER NOT NULL DEFAULT 0)''')
      ..execute('''
        CREATE TABLE descuentos_pendientes(
          op_id TEXT NOT NULL,
          lote_id TEXT NOT NULL,
          cantidad REAL NOT NULL,
          PRIMARY KEY (op_id, lote_id))''')
      ..execute('CREATE TABLE meta(clave TEXT PRIMARY KEY, valor TEXT)')
      ..execute('''
        CREATE TABLE conflictos(
          n INTEGER PRIMARY KEY AUTOINCREMENT,
          coleccion TEXT, doc_id TEXT, ganador TEXT, fecha INTEGER)''')
      ..execute('''
        CREATE TABLE sync_historial(
          op_id TEXT PRIMARY KEY, resultado TEXT, fecha INTEGER)''');
    await b.commit(noResult: true);
  }

  /// Nombre de la colección cada vez que cambia algo en ella.
  /// `outbox` avisa cambios en la cola.
  Stream<String> get cambios => _cambios.stream;

  void _avisar(String coleccion) {
    final pendientes = _enTransaccion;
    if (pendientes != null) {
      pendientes.add(coleccion);
    } else {
      _cambios.add(coleccion);
    }
  }

  /// Ejecuta [accion] de forma atómica: o se guarda todo o nada.
  Future<T> transaccion<T>(Future<T> Function(AlmacenLocal tx) accion) async {
    if (_enTransaccion != null) return accion(this);
    final cambiadas = <String>{};
    final r = await (_ex as Database).transaction(
      (txn) => accion(AlmacenLocal._(txn, _cambios, cambiadas)),
    );
    cambiadas.forEach(_cambios.add);
    return r;
  }

  // ── Documentos ────────────────────────────────────────────────

  DocLocal _doc(Map<String, Object?> f) => DocLocal(
    coleccion: f['coleccion'] as String,
    id: f['id'] as String,
    data: CodecFirestore.decodificar(f['data'] as String),
    hlc: f['hlc'] as int,
    deviceId: f['device_id'] as String,
    dirty: (f['dirty'] as int) == 1,
    crudo: f['data'] as String,
  );

  Future<List<DocLocal>> todos(String coleccion) async {
    final filas = await _ex.query(
      'docs',
      where: 'coleccion = ?',
      whereArgs: [coleccion],
    );
    return filas.map(_doc).toList();
  }

  Future<DocLocal?> obtener(String coleccion, String id) async {
    final filas = await _ex.query(
      'docs',
      where: 'coleccion = ? AND id = ?',
      whereArgs: [coleccion, id],
    );
    return filas.isEmpty ? null : _doc(filas.first);
  }

  Future<void> guardar(
    String coleccion,
    String id,
    Map<String, dynamic> data, {
    int hlc = 0,
    String deviceId = '',
    bool dirty = false,
  }) async {
    await _ex.insert('docs', {
      'coleccion': coleccion,
      'id': id,
      'data': CodecFirestore.codificar(data),
      'hlc': hlc,
      'device_id': deviceId,
      'dirty': dirty ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _avisar(coleccion);
  }

  /// Guarda muchos documentos (ya confirmados por la nube) en un solo
  /// viaje a SQLite y avisa una sola vez.
  Future<void> guardarVarios(
    String coleccion,
    List<DocParaGuardar> docs,
  ) async {
    if (docs.isEmpty) return;
    final b = _ex.batch();
    for (final d in docs) {
      b.insert('docs', {
        'coleccion': coleccion,
        'id': d.id,
        'data': d.crudo ?? CodecFirestore.codificar(d.data),
        'hlc': d.hlc,
        'device_id': d.deviceId,
        'dirty': 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await b.commit(noResult: true);
    _avisar(coleccion);
  }

  Future<void> borrarVarios(String coleccion, List<String> ids) async {
    if (ids.isEmpty) return;
    final b = _ex.batch();
    for (final id in ids) {
      b.delete(
        'docs',
        where: 'coleccion = ? AND id = ?',
        whereArgs: [coleccion, id],
      );
    }
    await b.commit(noResult: true);
    _avisar(coleccion);
  }

  /// Quita la marca de cambio pendiente si el documento no volvió a
  /// cambiar desde la escritura con [hlc].
  Future<void> marcarLimpio(String coleccion, String id, int hlc) async {
    await _ex.update(
      'docs',
      {'dirty': 0},
      where: 'coleccion = ? AND id = ? AND hlc <= ?',
      whereArgs: [coleccion, id, hlc],
    );
  }

  Future<void> borrar(String coleccion, String id) async {
    await _ex.delete(
      'docs',
      where: 'coleccion = ? AND id = ?',
      whereArgs: [coleccion, id],
    );
    _avisar(coleccion);
  }

  /// Emite [leer] ahora y cada vez que cambia alguna de [colecciones].
  Stream<T> observar<T>(
    Set<String> colecciones,
    Future<T> Function() leer,
  ) async* {
    yield await leer();
    await for (final c in cambios) {
      if (colecciones.contains(c)) yield await leer();
    }
  }

  // ── Cola de operaciones (outbox) ──────────────────────────────

  Future<void> encolar(Operacion op) async {
    await _ex.insert('outbox', {
      'op_id': op.id,
      'tipo': op.tipo,
      'coleccion': op.coleccion,
      'doc_id': op.docId,
      'payload': CodecFirestore.codificar(op.payload),
      'hlc': op.hlc,
      'device_id': op.deviceId,
      'uid': op.uid,
      'intentos': op.intentos,
      'estado': op.estado,
      'ultimo_error': op.ultimoError,
      'proximo_intento': op.proximoIntento,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _avisar('outbox');
  }

  Operacion _op(Map<String, Object?> f) => Operacion(
    id: f['op_id'] as String,
    tipo: f['tipo'] as String,
    coleccion: f['coleccion'] as String,
    docId: f['doc_id'] as String,
    payload: CodecFirestore.decodificar(f['payload'] as String),
    hlc: f['hlc'] as int,
    deviceId: f['device_id'] as String,
    uid: f['uid'] as String,
    intentos: f['intentos'] as int,
    estado: f['estado'] as String,
    ultimoError: f['ultimo_error'] as String?,
    proximoIntento: f['proximo_intento'] as int,
  );

  /// Operaciones pendientes en orden de creación. Con [listasEn], solo las
  /// que ya pueden reintentarse a esa hora (ms).
  Future<List<Operacion>> pendientes({int? listasEn}) async {
    final filas = await _ex.query(
      'outbox',
      where: listasEn == null
          ? 'estado = ?'
          : 'estado = ? AND proximo_intento <= ?',
      whereArgs: [EstadoOperacion.pendiente, ?listasEn],
      orderBy: 'hlc ASC',
    );
    return filas.map(_op).toList();
  }

  Future<List<Operacion>> rechazadas() async {
    final filas = await _ex.query(
      'outbox',
      where: 'estado = ?',
      whereArgs: [EstadoOperacion.rechazada],
      orderBy: 'hlc DESC',
    );
    return filas.map(_op).toList();
  }

  Future<int> contarPendientes() async {
    final r = await _ex.rawQuery(
      'SELECT COUNT(*) AS n FROM outbox WHERE estado = ?',
      [EstadoOperacion.pendiente],
    );
    return r.first['n'] as int;
  }

  Future<void> reprogramar(Operacion op, String error, DateTime proximo) async {
    await _ex.update(
      'outbox',
      {
        'intentos': op.intentos + 1,
        'ultimo_error': error,
        'proximo_intento': proximo.millisecondsSinceEpoch,
      },
      where: 'op_id = ?',
      whereArgs: [op.id],
    );
    _avisar('outbox');
  }

  Future<void> marcarRechazada(Operacion op, String error) async {
    await _ex.update(
      'outbox',
      {'estado': EstadoOperacion.rechazada, 'ultimo_error': error},
      where: 'op_id = ?',
      whereArgs: [op.id],
    );
    _avisar('outbox');
  }

  /// Saca la operación de la cola y deja constancia del resultado.
  Future<void> completar(Operacion op, String resultado, DateTime fecha) async {
    await _ex.delete('outbox', where: 'op_id = ?', whereArgs: [op.id]);
    await _ex.delete(
      'descuentos_pendientes',
      where: 'op_id = ?',
      whereArgs: [op.id],
    );
    await _ex.insert('sync_historial', {
      'op_id': op.id,
      'resultado': resultado,
      'fecha': fecha.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _avisar('outbox');
    _avisar('descuentos_pendientes');
  }

  /// Resultados de las operaciones enviadas desde este teléfono.
  Future<Map<String, int>> resumenHistorial() async {
    final filas = await _ex.rawQuery(
      'SELECT resultado, COUNT(*) AS n FROM sync_historial GROUP BY resultado',
    );
    return {for (final f in filas) f['resultado'] as String: f['n'] as int};
  }

  // ── Descuentos FEFO aún no confirmados por la nube ─────────────

  Future<void> guardarDescuento(
    String opId,
    String loteId,
    double cantidad,
  ) async {
    await _ex.insert('descuentos_pendientes', {
      'op_id': opId,
      'lote_id': loteId,
      'cantidad': cantidad,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    _avisar('descuentos_pendientes');
  }

  /// Total pendiente de descontar por lote.
  Future<Map<String, double>> descuentosPorLote() async {
    final filas = await _ex.rawQuery(
      'SELECT lote_id, SUM(cantidad) AS c FROM descuentos_pendientes '
      'GROUP BY lote_id',
    );
    return {
      for (final f in filas) f['lote_id'] as String: (f['c'] as num).toDouble(),
    };
  }

  // ── Conflictos y metadatos ─────────────────────────────────────

  Future<void> registrarConflicto(
    String coleccion,
    String docId,
    String ganador,
    DateTime fecha,
  ) async {
    await _ex.insert('conflictos', {
      'coleccion': coleccion,
      'doc_id': docId,
      'ganador': ganador,
      'fecha': fecha.millisecondsSinceEpoch,
    });
  }

  Future<List<ConflictoLocal>> conflictos({int limite = 50}) async {
    final filas = await _ex.query(
      'conflictos',
      orderBy: 'n DESC',
      limit: limite,
    );
    return [
      for (final f in filas)
        ConflictoLocal(
          f['coleccion'] as String,
          f['doc_id'] as String,
          f['ganador'] as String,
          DateTime.fromMillisecondsSinceEpoch(f['fecha'] as int),
        ),
    ];
  }

  /// Asegura que la copia del teléfono sea del mismo servidor ([origen]):
  /// si la app pasa de los emuladores a producción (o a otro proyecto), lo
  /// guardado no sirve y los cursores de descarga harían que falten datos.
  /// - Origen distinto: se vacía todo (también lo pendiente de enviar).
  /// - Sin origen anotado (instalaciones anteriores): se fuerza una descarga
  ///   completa, que también quita lo que ya no existe en el servidor.
  /// Devuelve true si vació la copia.
  Future<bool> asegurarOrigen(String origen) async {
    final anterior = await meta('origen_datos');
    if (anterior == origen) return false;
    var vaciada = false;
    await transaccion((tx) async {
      if (anterior != null) {
        for (final t in [
          'docs',
          'outbox',
          'descuentos_pendientes',
          'conflictos',
          'sync_historial',
          'meta',
        ]) {
          await tx._ex.delete(t);
        }
        vaciada = true;
      } else {
        await tx._ex.delete(
          'meta',
          where: "clave LIKE 'pull_%' OR clave = 'ultima_completa'",
        );
      }
      await tx.guardarMeta('origen_datos', origen);
    });
    return vaciada;
  }

  Future<String?> meta(String clave) async {
    final f = await _ex.query('meta', where: 'clave = ?', whereArgs: [clave]);
    return f.isEmpty ? null : f.first['valor'] as String?;
  }

  Future<void> guardarMeta(String clave, String? valor) async {
    await _ex.insert('meta', {
      'clave': clave,
      'valor': valor,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, dynamic>?> metaJson(String clave) async {
    final v = await meta(clave);
    return v == null ? null : jsonDecode(v) as Map<String, dynamic>;
  }

  Future<void> guardarMetaJson(String clave, Map<String, dynamic> valor) =>
      guardarMeta(clave, jsonEncode(valor));

  Future<void> cerrar() async {
    if (_ex is Database) await _ex.close();
  }
}
