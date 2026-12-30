import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/services/correccion_nombres_service.dart';

import '../helpers/entorno_local.dart';

void main() {
  late EntornoLocal e;

  setUp(() async => e = await EntornoLocal.crear());
  tearDown(() async => e.cerrar());

  test('los lotes mal escritos se ven con el nombre correcto', () async {
    await e.crearLoteRemoto('arroz ', 5, null, id: 'a1');
    await e.crearLoteRemoto('Arros', 3, null, id: 'a2');
    await e.crearLoteRemoto('Arroz', 2, null, id: 'a3');
    await e.sincronizar();

    final lotes = await e.inventario.obtenerLotes();
    expect(lotes.map((l) => l.nombre).toSet(), {'Arroz'});
    final arroz = await e.inventario.lotesStream('Arroz').first;
    expect(arroz, hasLength(3));
    expect(await e.inventario.stockDigital('Arroz', 'kg'), 10);
  });

  test('corrige en la nube solo el nombre y conserva la cantidad', () async {
    await e.crearLoteRemoto('arroz ', 5, null, id: 'a1');
    await e.crearLoteRemoto('ACEITE VEGETAL', 2, null, unidad: 'lt', id: 'b1');
    await e.crearLoteRemoto('Fideos', 4, null, id: 'c1');
    await e.sincronizar();

    final porCorregir = await e.inventario.nombresPorCorregir();
    expect(porCorregir, {'a1': 'Arroz', 'b1': 'Aceite'});

    final n = await CorreccionNombresService(
      firestore: e.db,
    ).corregir(porCorregir);
    expect(n, 2);
    final a1 = await e.db.collection(Collections.productos).doc('a1').get();
    expect(a1.data()!['nombre'], 'Arroz');
    expect(a1.data()!['cantidad'], 5);
    final b1 = await e.db.collection(Collections.productos).doc('b1').get();
    expect(b1.data()!['nombre'], 'Aceite');
    expect(b1.data()!['nombre_busqueda'], 'ACEITE');

    // El teléfono guarda el nombre corregido: no se vuelve a corregir
    // aunque todavía no haya sincronizado.
    await e.inventario.aplicarNombresCorregidos(porCorregir);
    expect(await e.inventario.nombresPorCorregir(), isEmpty);
    final local = await e.inventario.obtenerLotes();
    expect(local.firstWhere((l) => l.id == 'a1').cantidad, 5);

    await e.sincronizar();
    expect(await e.inventario.nombresPorCorregir(), isEmpty);
  });

  test('una marca comercial no se toma como mal escrita', () async {
    await e.crearLoteRemoto('Aceite Primor', 2, null, unidad: 'lt');
    await e.crearLoteRemoto('Atún Florida', 6, null, unidad: 'unid');
    await e.sincronizar();
    expect(await e.inventario.nombresPorCorregir(), isEmpty);
  });
}
