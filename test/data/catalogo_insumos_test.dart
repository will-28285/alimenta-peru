import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/catalogo_insumos.dart';

void main() {
  group('CatalogoInsumos.normalizar', () {
    test('corrige mayúsculas, espacios, tildes y plural', () {
      expect(CatalogoInsumos.normalizar('  arroz '), 'Arroz');
      expect(CatalogoInsumos.normalizar('ARROZ'), 'Arroz');
      expect(CatalogoInsumos.normalizar('azucar'), 'Azúcar');
      expect(CatalogoInsumos.normalizar('Carne  de   res'), 'Carne de res');
      expect(CatalogoInsumos.normalizar('papas'), 'Papa');
      expect(CatalogoInsumos.normalizar('Lentejas'), 'Lenteja');
      expect(CatalogoInsumos.normalizar('frejoles'), 'Frijol');
    });

    test('corrige errores de una o dos letras', () {
      expect(CatalogoInsumos.normalizar('Arros'), 'Arroz');
      expect(CatalogoInsumos.normalizar('Cebola'), 'Cebolla');
      expect(CatalogoInsumos.normalizar('Zanaoria'), 'Zanahoria');
      expect(CatalogoInsumos.normalizar('Tomates'), 'Tomate');
      expect(CatalogoInsumos.normalizar('aceite vejetal'), 'Aceite');
    });

    test('mantiene los nombres antiguos conocidos', () {
      expect(CatalogoInsumos.normalizar('Aceite vegetal'), 'Aceite');
      expect(CatalogoInsumos.normalizar('Frejol'), 'Frijol');
      expect(CatalogoInsumos.normalizar('Res'), 'Carne de res');
    });

    test('no confunde productos distintos ni nombres cortos', () {
      expect(CatalogoInsumos.normalizar('Sal'), 'Sal');
      expect(CatalogoInsumos.normalizar('Ajo'), 'Ajo');
      expect(CatalogoInsumos.normalizar('Pera'), 'Pera');
      expect(CatalogoInsumos.normalizar('Pasta'), 'Pasta');
      expect(CatalogoInsumos.normalizar('quinua'), 'Quinua');
      expect(CatalogoInsumos.normalizar('Aceite Primor'), 'Aceite Primor');
      expect(CatalogoInsumos.normalizar('Pasas'), 'Pasas');
      expect(CatalogoInsumos.normalizar('Camote'), 'Camote');
      expect(CatalogoInsumos.normalizar('Fideo'), 'Fideos');
      expect(CatalogoInsumos.normalizar('Leche evaporada'), 'Leche evaporada');
    });

    test('categoría del catálogo u Otros', () {
      expect(CatalogoInsumos.categoriaDe('arros'), 'Abarrotes');
      expect(CatalogoInsumos.categoriaDe('Quinua'), CatalogoInsumos.otros);
    });
  });
}
