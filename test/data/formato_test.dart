import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/formato.dart';

void main() {
  test('cantidades con hasta 2 decimales, sin ceros sobrantes y con coma', () {
    expect(Formato.cantidad(3), '3');
    expect(Formato.cantidad(2.5), '2,5');
    expect(Formato.cantidad(1.3333333), '1,33');
    expect(Formato.cantidad(7.000000001), '7');
    expect(Formato.conUnidad(0.30000000000000004, 'kg'), '0,3 kg');
    expect(Formato.redondear(2.336), 2.34);
  });
}
