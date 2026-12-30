import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';
import 'package:alimentaperu_app/data/local/codec_firestore.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/sync/hlc.dart';
import 'package:alimentaperu_app/data/sync/operacion.dart';
import 'package:alimentaperu_app/data/sync/reloj_dispositivo.dart';
import 'package:alimentaperu_app/data/sync/sync_remoto.dart';

/// Resumen de una pasada de sincronización.
class ResumenSync {
  final int enviadas;
  final int rechazadas;
  final int descargadas;
  final int conflictos;
  final bool interrumpida;

  const ResumenSync({
    this.enviadas = 0,
    this.rechazadas = 0,
    this.descargadas = 0,
    this.conflictos = 0,
    this.interrumpida = false,
  });
}

/// Estado para la interfaz.
class EstadoSync {
  final bool sincronizando;
  final int pendientes;
  final int rechazadas;
  final DateTime? ultima;
  final String? error;

  const EstadoSync({
    this.sincronizando = false,
    this.pendientes = 0,
    this.rechazadas = 0,
    this.ultima,
    this.error,
  });
}

/// Motor de sincronización asíncrona entre la base local y Firestore.
///
/// 1. **Envío (push):** recorre la cola en orden de HLC. Se detiene ante el
///    primer error temporal para no romper el orden (un menú no debe llegar
///    antes que el ingreso del lote que usa). Errores permanentes: la
///    operación queda rechazada y la cola sigue.
/// 2. **Descarga (pull):** por colección, los documentos con `_sync_ts`
///    mayor al último visto (con 5 min de solapamiento por si el reloj del
///    servidor ordena distinto). Si el documento local tiene cambios sin
///    enviar, gana el de mayor HLC (last-write-wins).
/// 3. Una vez al día hace una descarga completa y borra lo que ya no existe
///    en la nube.
class SyncEngine {
  SyncEngine({
    required AlmacenLocal almacen,
    required SyncRemoto remoto,
    required ConnectivityService conexion,
    required RelojDispositivo reloj,
    DateTime Function()? ahora,
    Duration timeoutOperacion = const Duration(seconds: 12),
  }) : _almacen = almacen,
       _remoto = remoto,
       _conexion = conexion,
       _reloj = reloj,
       _ahora = ahora ?? DateTime.now,
       _timeout = timeoutOperacion;

  final AlmacenLocal _almacen;
  final SyncRemoto _remoto;
  final ConnectivityService _conexion;
  final RelojDispositivo _reloj;
  final DateTime Function() _ahora;
  final Duration _timeout;

  /// Colecciones que se copian al teléfono.
  static const colecciones = [
    Collections.productos,
    Collections.menues,
    Collections.salidas,
    Collections.alertasPrediccion,
    Collections.quiebresStock,
    Collections.conteosInventario,
  ];

  static const _solape = Duration(minutes: 5);
  static const _cadaCompleta = Duration(hours: 24);

  final _estado = StreamController<EstadoSync>.broadcast();
  EstadoSync _ultimoEstado = const EstadoSync();
  Stream<EstadoSync> get estado => _estado.stream;
  EstadoSync get estadoActual => _ultimoEstado;

  Future<ResumenSync>? _enCurso;
  Timer? _debounce;
  Timer? _periodico;
  StreamSubscription<bool>? _subConexion;

  /// Escucha la red y sincroniza al volver la señal y cada 5 minutos.
  void iniciar() {
    _subConexion ??= _conexion.onStatus.listen((online) {
      if (online) solicitar();
    });
    _periodico ??= Timer.periodic(
      const Duration(minutes: 5),
      (_) => solicitar(),
    );
    solicitar();
  }

  /// Tras una escritura local basta con enviar la cola: la descarga
  /// completa de las colecciones se deja para la pasada periódica.
  void solicitarEnvio() => solicitar(soloEnviar: true);

  void detener() {
    _subConexion?.cancel();
    _subConexion = null;
    _periodico?.cancel();
    _periodico = null;
    _debounce?.cancel();
  }

  bool _pendienteDescarga = false;

  /// Pide una sincronización pronto (agrupa varias escrituras seguidas).
  void solicitar({bool soloEnviar = false}) {
    if (!soloEnviar) _pendienteDescarga = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 1), () async {
      if (await _conexion.isOnline) {
        final descargar = _pendienteDescarga;
        _pendienteDescarga = false;
        unawaited(
          sincronizar(soloEnviar: !descargar).catchError((Object e) {
            debugPrint('Sync: $e');
            return const ResumenSync(interrumpida: true);
          }),
        );
      } else {
        await _publicar();
      }
    });
  }

  /// Una pasada completa. Si ya hay una en curso, devuelve esa.
  /// Con [soloEnviar] solo vacía la cola (sin descargar).
  Future<ResumenSync> sincronizar({
    bool completa = false,
    bool soloEnviar = false,
  }) {
    return _enCurso ??= _sincronizar(completa, soloEnviar).whenComplete(() {
      _enCurso = null;
    });
  }

  Future<ResumenSync> _sincronizar(bool completa, bool soloEnviar) async {
    final reloj = Stopwatch()..start();
    await _publicar(sincronizando: true);
    String? error;
    try {
      final push = await _push();
      if (push.interrumpida) {
        error = 'Sin conexión con la nube';
        return push;
      }
      if (soloEnviar) return push;
      final ultimaCompleta = int.tryParse(
        await _almacen.meta('ultima_completa') ?? '',
      );
      final tocaCompleta =
          completa ||
          ultimaCompleta == null ||
          _ahora().difference(
                DateTime.fromMillisecondsSinceEpoch(ultimaCompleta),
              ) >
              _cadaCompleta;
      final pull = await _pull(completa: tocaCompleta);
      if (tocaCompleta) {
        await _almacen.guardarMeta(
          'ultima_completa',
          '${_ahora().millisecondsSinceEpoch}',
        );
      }
      await _almacen.guardarMeta(
        'ultima_sync',
        '${_ahora().millisecondsSinceEpoch}',
      );
      await _almacen.guardarMeta('hlc', '${_reloj.hlc.ultimo}');
      return ResumenSync(
        enviadas: push.enviadas,
        rechazadas: push.rechazadas,
        descargadas: pull.descargadas,
        conflictos: push.conflictos + pull.conflictos,
      );
    } catch (e) {
      error = 'No se pudo sincronizar';
      rethrow;
    } finally {
      await _publicar(error: error);
      debugPrint(
        'Rendimiento: sincronización ${reloj.elapsedMilliseconds} ms '
        '(${soloEnviar
            ? 'solo envío'
            : completa
            ? 'completa'
            : 'incremental'})',
      );
    }
  }

  /// Upserts de documentos distintos que se envían a la vez. Cada envío es
  /// una transacción con su ida y vuelta a la nube: de a uno, 15 alertas y
  /// predicciones tardaban 10–20 s en un celular.
  static const _enParalelo = 6;

  /// Agrupa la cola: upserts consecutivos de documentos distintos van
  /// juntos; un comando FEFO (menú, salida) va solo y en su lugar, para que
  /// llegue después del ingreso del lote que usa.
  static List<List<Operacion>> grupos(List<Operacion> ops) {
    final r = <List<Operacion>>[];
    for (final op in ops) {
      final ultimo = r.isEmpty ? null : r.last;
      final clave = '${op.coleccion}/${op.docId}';
      final cabe =
          ultimo != null &&
          op.tipo == TipoOperacion.upsert &&
          ultimo.first.tipo == TipoOperacion.upsert &&
          ultimo.length < _enParalelo &&
          !ultimo.any((o) => '${o.coleccion}/${o.docId}' == clave);
      if (cabe) {
        ultimo.add(op);
      } else {
        r.add([op]);
      }
    }
    return r;
  }

  Future<ResumenSync> _push() async {
    var enviadas = 0, rechazadas = 0, conflictos = 0;
    final ops = await _almacen.pendientes(
      listasEn: _ahora().millisecondsSinceEpoch,
    );
    for (final grupo in grupos(ops)) {
      final res = await Future.wait(
        grupo.map((op) async {
          try {
            return (
              op: op,
              r: await _remoto.aplicar(op).timeout(_timeout),
              e: null,
            );
          } catch (e) {
            return (op: op, r: null, e: e);
          }
        }),
      );
      var interrumpida = false;
      for (final x in res) {
        final e = x.e;
        if (e == null) {
          conflictos += await _guardarResultado(x.op, x.r!);
          enviadas++;
        } else if (esErrorPermanente(e)) {
          await _almacen.marcarRechazada(x.op, '$e');
          try {
            await _remoto.registrarRechazo(x.op, '$e').timeout(_timeout);
          } catch (_) {}
          rechazadas++;
        } else {
          await _almacen.reprogramar(
            x.op,
            '$e',
            _ahora().add(Operacion.espera(x.op.intentos)),
          );
          interrumpida = true;
        }
      }
      if (interrumpida) {
        return ResumenSync(
          enviadas: enviadas,
          rechazadas: rechazadas,
          conflictos: conflictos,
          interrumpida: true,
        );
      }
    }
    return ResumenSync(
      enviadas: enviadas,
      rechazadas: rechazadas,
      conflictos: conflictos,
    );
  }

  /// Copia al teléfono lo que dejó la operación en la nube. Devuelve 1 si
  /// hubo conflicto LWW.
  Future<int> _guardarResultado(Operacion op, ResultadoRemoto r) async {
    var conflictos = 0;
    await _almacen.transaccion((tx) async {
      for (final col in r.docs.entries) {
        for (final d in col.value.entries) {
          final remoto = DocRemoto(d.key, d.value);
          final local = await tx.obtener(col.key, d.key);
          // Si el documento volvió a cambiar en el teléfono después de
          // esta operación, se conserva: lo enviará la siguiente.
          if (local != null && local.dirty && local.hlc > op.hlc) continue;
          await tx.guardar(
            col.key,
            d.key,
            d.value,
            hlc: remoto.hlc,
            deviceId: remoto.deviceId,
          );
          _reloj.hlc.recibir(remoto.hlc);
        }
      }
      if (r.resultado == ResultadoOperacion.descartadaLww) {
        conflictos++;
        await tx.registrarConflicto(op.coleccion, op.docId, 'remoto', _ahora());
      }
      await tx.completar(op, r.resultado, _ahora());
    });
    return conflictos;
  }

  Future<ResumenSync> _pull({required bool completa}) async {
    var descargadas = 0, conflictos = 0;
    // Las 6 consultas van a la vez: antes se esperaba una tras otra.
    final previos = <String, int?>{
      for (final col in colecciones)
        col: int.tryParse(await _almacen.meta('pull_$col') ?? ''),
    };
    final respuestas = await Future.wait(
      colecciones.map((col) {
        final previo = previos[col];
        final desde = completa || previo == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(previo).subtract(_solape);
        return _remoto
            .cambiosDesde(col, desde)
            .timeout(const Duration(seconds: 60));
      }),
    );
    for (var n = 0; n < colecciones.length; n++) {
      final col = colecciones[n];
      final clave = 'pull_$col';
      final previo = previos[col];
      final docs = respuestas[n];

      var maxTs = previo ?? 0;
      // Sin cambios no se toca la base: así no se bloquea SQLite ni se
      // vuelve a disparar el motor de alertas en cada pasada.
      final locales = {for (final l in await _almacen.todos(col)) l.id: l};
      final nuevos = <DocParaGuardar>[];
      for (final d in docs) {
        final ts = d.syncTs?.millisecondsSinceEpoch ?? 0;
        if (ts > maxTs) maxTs = ts;
        final local = locales[d.id];
        if (local != null && local.dirty) {
          final c = Hlc.comparar(local.hlc, local.deviceId, d.hlc, d.deviceId);
          if (c >= 0) continue; // gana lo local; se enviará en el push
          conflictos++;
          await _almacen.registrarConflicto(col, d.id, 'remoto', _ahora());
        }
        final crudo = CodecFirestore.codificar(d.data);
        if (local != null && !local.dirty && local.crudo == crudo) continue;
        nuevos.add(
          DocParaGuardar(d.id, d.data, d.hlc, d.deviceId, crudo: crudo),
        );
        _reloj.hlc.recibir(d.hlc);
      }
      final borrar = !completa
          ? const <String>[]
          : () {
              final remotos = {for (final d in docs) d.id};
              return [
                for (final l in locales.values)
                  if (!l.dirty && !remotos.contains(l.id)) l.id,
              ];
            }();
      await _almacen.transaccion((tx) async {
        await tx.guardarVarios(col, nuevos);
        await tx.borrarVarios(col, borrar);
        await tx.guardarMeta(clave, '$maxTs');
      });
      descargadas += nuevos.length;
    }
    return ResumenSync(descargadas: descargadas, conflictos: conflictos);
  }

  Future<void> _publicar({bool sincronizando = false, String? error}) async {
    final ultima = int.tryParse(await _almacen.meta('ultima_sync') ?? '');
    _ultimoEstado = EstadoSync(
      sincronizando: sincronizando,
      pendientes: await _almacen.contarPendientes(),
      rechazadas: (await _almacen.rechazadas()).length,
      ultima: ultima == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(ultima),
      error: error,
    );
    if (!_estado.isClosed) _estado.add(_ultimoEstado);
  }

  /// Vuelve a encolar una operación rechazada (p. ej. tras corregir permisos).
  Future<void> reintentar(Operacion op) async {
    await _almacen.encolar(
      Operacion(
        id: op.id,
        tipo: op.tipo,
        coleccion: op.coleccion,
        docId: op.docId,
        payload: op.payload,
        hlc: op.hlc,
        deviceId: op.deviceId,
        uid: op.uid,
        intentos: op.intentos,
      ),
    );
    solicitar();
  }

  Future<void> actualizarEstado() => _publicar();

  void dispose() {
    detener();
    _estado.close();
  }
}
