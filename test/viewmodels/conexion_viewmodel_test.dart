import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/viewmodels/conexion_viewmodel.dart';

class MockConnectivity extends Mock implements ConnectivityService {}

void main() {
  test('refleja la pérdida y la recuperación de la red', () async {
    final connectivity = MockConnectivity();
    final cambios = StreamController<bool>();
    when(() => connectivity.isOnline).thenAnswer((_) async => true);
    when(() => connectivity.onStatus).thenAnswer((_) => cambios.stream);

    final vm = ConexionViewModel(connectivity);
    await pumpEventQueue();
    expect(vm.online, isTrue);

    cambios.add(false);
    await pumpEventQueue();
    expect(vm.online, isFalse);

    cambios.add(true);
    await pumpEventQueue();
    expect(vm.online, isTrue);

    vm.dispose();
    await cambios.close();
  });
}
