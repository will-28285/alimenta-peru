import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/sync/hlc.dart';

void main() {
  test('cada marca es mayor que la anterior aunque el reloj no avance', () {
    final t = DateTime(2026, 10, 2, 10);
    final hlc = Hlc(reloj: () => t);
    final a = hlc.ahora();
    final b = hlc.ahora();
    expect(b, greaterThan(a));
    expect(Hlc.fecha(a), t);
  });

  test('si el reloj retrocede, sigue avanzando', () {
    var t = DateTime(2026, 10, 2, 10);
    final hlc = Hlc(reloj: () => t);
    final a = hlc.ahora();
    t = t.subtract(const Duration(hours: 1));
    expect(hlc.ahora(), greaterThan(a));
  });

  test('un teléfono atrasado adopta la marca mayor recibida', () {
    final atrasado = Hlc(reloj: () => DateTime(2026, 10, 2, 9));
    final remoto = DateTime(2026, 10, 2, 9, 3).millisecondsSinceEpoch * 1000;
    atrasado.recibir(remoto);
    expect(atrasado.ahora(), greaterThan(remoto));
  });

  test('ignora marcas más de 5 minutos en el futuro', () {
    final t = DateTime(2026, 10, 2, 9);
    final hlc = Hlc(reloj: () => t);
    hlc.recibir(t.add(const Duration(hours: 2)).millisecondsSinceEpoch * 1000);
    expect(Hlc.fecha(hlc.ahora()), t);
  });

  test('empate de HLC: decide el id del dispositivo, igual en todos', () {
    expect(Hlc.comparar(5, 'b', 5, 'a'), greaterThan(0));
    expect(Hlc.comparar(5, 'a', 5, 'b'), lessThan(0));
    expect(Hlc.comparar(6, 'a', 5, 'z'), greaterThan(0));
  });
}
