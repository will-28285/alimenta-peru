import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:alimentaperu_app/data/models/reserva_model.dart';
import 'package:alimentaperu_app/data/models/reserva_racion.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';
import 'package:alimentaperu_app/data/services/reserva_service.dart';
import 'package:alimentaperu_app/viewmodels/menu_diario_viewmodel.dart';

class MockReservas extends Mock implements ReservaService {}

class MockAuth extends Mock implements AuthService {}

class MockConnectivity extends Mock implements ConnectivityService {}

void main() {
  // 10:00 en Lima: antes del corte de reservas de las 11:00.
  var ahora = DateTime.utc(2026, 10, 2, 15);
  late MockReservas reservas;
  late MockConnectivity red;
  late StreamController<MenuDelDia?> menus;
  late StreamController<int> conteo;
  late StreamController<FaltasComensal> faltas;
  late MenuDiarioViewModel vm;

  setUpAll(() {
    registerFallbackValue(DateTime(2000));
    registerFallbackValue(HorarioReservas.porDefecto);
  });

  setUp(() async {
    reservas = MockReservas();
    red = MockConnectivity();
    final auth = MockAuth();
    menus = StreamController<MenuDelDia?>();
    conteo = StreamController<int>();
    faltas = StreamController<FaltasComensal>();
    ahora = DateTime.utc(2026, 10, 2, 15);
    when(
      () => reservas.horarioStream(),
    ).thenAnswer((_) => Stream.value(HorarioReservas.porDefecto));
    when(
      () => reservas.faltasStream('ana', any()),
    ).thenAnswer((_) => faltas.stream);
    when(() => auth.currentUid).thenReturn('ana');
    when(() => red.isOnline).thenAnswer((_) async => true);
    when(
      () => reservas.menuDelDiaStream(any()),
    ).thenAnswer((_) => menus.stream);
    when(
      () => reservas.reservasDelDiaStream('ana', any()),
    ).thenAnswer((_) => conteo.stream);
    vm = MenuDiarioViewModel(reservas, auth, red, reloj: () => ahora);
    vm.escucharMenu();
  });

  tearDown(() async {
    vm.dispose();
    await menus.close();
    await conteo.close();
    await faltas.close();
  });

  Future<void> estado({MenuDelDia? menu, int hechas = 0}) async {
    menus.add(menu);
    conteo.add(hechas);
    await pumpEventQueue();
  }

  const menu = MenuDelDia(id: 'm1', plato: 'Guiso', raciones: 5);

  test('muestra el menú del día y cuántas reservas quedan', () async {
    await estado(menu: menu, hechas: 1);

    expect(vm.isLoading, isFalse);
    expect(vm.platoPrincipal, 'Guiso');
    expect(vm.racionesDisponibles, 5);
    expect(vm.reservasRestantes, 1);
    expect(vm.puedeReservar, isTrue);
  });

  test('tercera reserva del día: no llama al servicio', () async {
    await estado(menu: menu, hechas: 2);

    expect(vm.puedeReservar, isFalse);
    expect(await vm.reservar(), contains('máximo'));
    verifyNever(
      () => reservas.reservar(
        uid: any(named: 'uid'),
        menuId: any(named: 'menuId'),
        ahora: any(named: 'ahora'),
      ),
    );
  });

  test('contador en cero: no se puede reservar', () async {
    await estado(
      menu: const MenuDelDia(id: 'm1', plato: 'Guiso', raciones: 0),
    );

    expect(vm.puedeReservar, isFalse);
    expect(await vm.reservar(), contains('no quedan'));
  });

  test('sin menú registrado hoy', () async {
    await estado(menu: null);

    expect(vm.hayMenu, isFalse);
    expect(await vm.reservar(), contains('No hay menú'));
  });

  test('sin conexión avisa y no intenta reservar', () async {
    when(() => red.isOnline).thenAnswer((_) async => false);
    await estado(menu: menu);

    expect(await vm.reservar(), contains('Sin conexión'));
  });

  test('reserva correcta y rechazo del servidor', () async {
    await estado(menu: menu);
    when(
      () => reservas.reservar(
        uid: 'ana',
        menuId: 'm1',
        ahora: ahora,
        horario: any(named: 'horario'),
      ),
    ).thenAnswer((_) async => 'r1');
    expect(await vm.reservar(), isNull);
    expect(vm.reservando, isFalse);

    when(
      () => reservas.reservar(
        uid: 'ana',
        menuId: 'm1',
        ahora: ahora,
        horario: any(named: 'horario'),
      ),
    ).thenThrow(const ReservaException('Ya no quedan raciones de este menú.'));
    expect(await vm.reservar(), 'Ya no quedan raciones de este menú.');

    when(
      () => reservas.reservar(
        uid: 'ana',
        menuId: 'm1',
        ahora: ahora,
        horario: any(named: 'horario'),
      ),
    ).thenThrow(Exception('red'));
    expect(await vm.reservar(), contains('No se pudo'));
  });

  test('después de las 11:00 las reservas están cerradas', () async {
    ahora = DateTime.utc(2026, 10, 2, 16, 5); // 11:05 en Lima
    await estado(menu: menu);

    expect(vm.reservaAbierta, isFalse);
    expect(vm.puedeReservar, isFalse);
    expect(await vm.reservar(), contains('cerraron a las 11:00'));
  });

  test('un comensal bloqueado por faltas no puede reservar', () async {
    await estado(menu: menu);
    faltas.add(const FaltasComensal(faltas: 3, bloqueadoHasta: 20261009));
    await pumpEventQueue();

    expect(vm.bloqueado, isTrue);
    expect(vm.puedeReservar, isFalse);
  });

  test('liberar la ración: llama al servicio y avisa el error', () async {
    await estado(menu: menu, hechas: 1);
    when(
      () => reservas.liberarVoluntaria(
        uid: 'ana',
        reservaId: 'r1',
        ahora: ahora,
        horario: any(named: 'horario'),
      ),
    ).thenAnswer((_) async {});
    expect(await vm.liberar('r1'), isNull);

    when(
      () => reservas.liberarVoluntaria(
        uid: 'ana',
        reservaId: 'r1',
        ahora: ahora,
        horario: any(named: 'horario'),
      ),
    ).thenThrow(
      const ReservaException('Solo se puede liberar hasta las 12:30.'),
    );
    expect(await vm.liberar('r1'), contains('12:30'));

    when(() => red.isOnline).thenAnswer((_) async => false);
    expect(await vm.liberar('r1'), contains('Sin conexión'));
  });
}
