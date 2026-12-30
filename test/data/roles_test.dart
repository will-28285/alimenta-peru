import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/roles.dart';

void main() {
  test('el comensal no entra a pantallas de administración ni de cocina', () {
    for (final ruta in [
      '/dashboard',
      '/padron_lista',
      '/inventario',
      '/registro_menu',
    ]) {
      expect(Roles.puedeAcceder(Roles.comensal, ruta), isFalse, reason: ruta);
    }
    expect(Roles.puedeAcceder(Roles.comensal, '/menu_diario'), isTrue);
  });

  test('cocina maneja inventario y menús, pero no el padrón', () {
    expect(Roles.puedeAcceder(Roles.cocina, '/inventario'), isTrue);
    expect(Roles.puedeAcceder(Roles.cocina, '/registro_menu'), isTrue);
    expect(Roles.puedeAcceder(Roles.cocina, '/prediccion_dra'), isTrue);
    expect(Roles.puedeAcceder(Roles.cocina, '/padron_lista'), isFalse);
    expect(Roles.puedeAcceder(Roles.cocina, '/dashboard'), isFalse);
  });

  test(
    'el admin entra a todo lo del personal, no a las pantallas del comensal',
    () {
      expect(Roles.puedeAcceder(Roles.admin, '/padron_lista'), isTrue);
      expect(Roles.puedeAcceder(Roles.admin, '/inventario'), isTrue);
      expect(Roles.puedeAcceder(Roles.admin, '/menu_diario'), isFalse);
    },
  );

  test('las rutas públicas están abiertas para todos', () {
    for (final rol in [Roles.admin, Roles.cocina, Roles.comensal]) {
      expect(Roles.puedeAcceder(rol, '/login'), isTrue);
    }
  });
}
