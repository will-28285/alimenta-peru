import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';

/// Registro de diagnóstico dentro de la app: errores, tiempos (`Rendimiento:`)
/// y congelamientos de la interfaz, con la pantalla en que ocurrieron.
///
/// Sirve cuando no se puede conectar el celular por USB: la usuaria abre
/// Sincronización → Diagnóstico y copia el texto.
class Diagnostico {
  Diagnostico._();

  static const _clave = 'diagnostico';
  static const _maximo = 150;

  static AlmacenLocal? _almacen;
  static final List<String> _entradas = [];
  static bool _pendiente = false;
  static Timer? _guardado;
  static Timer? _vigilante;
  static DateTime _ultimoLatido = DateTime.now();

  /// Pantalla actual (la actualiza [observador]).
  static String pantalla = '/';

  static final observador = _ObservadorRutas();

  static List<String> get entradas => List.unmodifiable(_entradas);

  static Future<void> iniciar(AlmacenLocal almacen) async {
    _almacen = almacen;
    try {
      final previo = await almacen.meta(_clave);
      if (previo != null) {
        _entradas.insertAll(0, (jsonDecode(previo) as List).cast<String>());
      }
    } catch (_) {}
    agregar('— App iniciada —');

    // También quedan en el registro los mensajes de debugPrint
    // (tiempos "Rendimiento:", fallas de red, etc.).
    final original = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) {
      original(m, wrapWidth: wrapWidth);
      if (m != null) agregar(m);
    };

    // Vigilante: un temporizador de 1 s que llega tarde indica que la
    // interfaz estuvo congelada ese tiempo.
    _vigilante ??= Timer.periodic(const Duration(seconds: 1), (_) {
      final ahora = DateTime.now();
      final atraso =
          ahora.difference(_ultimoLatido) - const Duration(seconds: 1);
      if (atraso > const Duration(seconds: 2)) {
        agregar(
          'CONGELADA ${(atraso.inMilliseconds / 1000).toStringAsFixed(1)} s '
          'en $pantalla',
        );
      }
      _ultimoLatido = ahora;
    });
  }

  /// Al volver de segundo plano el tiempo pausado no es un congelamiento.
  static void reiniciarLatido() => _ultimoLatido = DateTime.now();

  static void agregar(String mensaje) {
    final hora = DateFormat('dd/MM HH:mm:ss').format(DateTime.now());
    _entradas.add('$hora  $mensaje');
    if (_entradas.length > _maximo) {
      _entradas.removeRange(0, _entradas.length - _maximo);
    }
    _pendiente = true;
    // Se guarda cada 2 s como máximo, sin bloquear.
    _guardado ??= Timer(const Duration(seconds: 2), _guardar);
  }

  static Future<void> _guardar() async {
    _guardado = null;
    if (!_pendiente || _almacen == null) return;
    _pendiente = false;
    try {
      await _almacen!.guardarMeta(_clave, jsonEncode(_entradas));
    } catch (_) {}
  }

  static String texto() => _entradas.reversed.join('\n');

  static Future<void> limpiar() async {
    _entradas.clear();
    await _almacen?.guardarMeta(_clave, null);
  }
}

class _ObservadorRutas extends NavigatorObserver {
  void _fijar(Route<dynamic>? r) {
    final nombre = r?.settings.name;
    if (nombre != null) Diagnostico.pantalla = nombre;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _fijar(route);
    Diagnostico.agregar('Abre ${route.settings.name ?? 'diálogo'}');
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _fijar(previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _fijar(newRoute);
    Diagnostico.agregar('Abre ${newRoute?.settings.name ?? ''}');
  }
}
