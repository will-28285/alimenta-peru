import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';

/// La copia del teléfono siempre es del servidor al que apunta la app: si
/// se pasa de los emuladores a producción, no deben quedar datos ni
/// cursores de descarga del otro servidor (faltarían menús y el DRA diría
/// "sin consumo reciente").
void main() {
  late AlmacenLocal almacen;

  setUp(() async {
    sqfliteFfiInit();
    almacen = await AlmacenLocal.abrir(
      factory: databaseFactoryFfi,
      ruta: inMemoryDatabasePath,
    );
  });
  tearDown(() => almacen.cerrar());

  test('el mismo servidor conserva la copia', () async {
    expect(await almacen.asegurarOrigen('produccion:p'), isFalse);
    await almacen.guardar(Collections.menues, 'm1', {'plato': 'Guiso'});
    await almacen.guardarMeta('pull_Menues', '123');

    expect(await almacen.asegurarOrigen('produccion:p'), isFalse);
    expect(await almacen.todos(Collections.menues), hasLength(1));
    expect(await almacen.meta('pull_Menues'), '123');
  });

  test('otro servidor vacía la copia y los cursores', () async {
    await almacen.asegurarOrigen('emulador:p');
    await almacen.guardar(Collections.menues, 'm1', {'plato': 'Guiso'});
    await almacen.guardarMeta('pull_Menues', '123');

    expect(await almacen.asegurarOrigen('produccion:p'), isTrue);
    expect(await almacen.todos(Collections.menues), isEmpty);
    expect(await almacen.meta('pull_Menues'), isNull);
    expect(await almacen.meta('origen_datos'), 'produccion:p');
  });

  test(
    'una instalación anterior sin origen fuerza una descarga completa',
    () async {
      await almacen.guardar(Collections.menues, 'm1', {'plato': 'Guiso'});
      await almacen.guardarMeta('pull_Menues', '123');
      await almacen.guardarMeta('ultima_completa', '456');
      await almacen.guardarMeta('device_id', 'tel-1');

      expect(await almacen.asegurarOrigen('produccion:p'), isFalse);
      expect(await almacen.meta('pull_Menues'), isNull);
      expect(await almacen.meta('ultima_completa'), isNull);
      // Lo demás se queda (incluido lo pendiente de enviar).
      expect(await almacen.todos(Collections.menues), hasLength(1));
      expect(await almacen.meta('device_id'), 'tel-1');
    },
  );
}
