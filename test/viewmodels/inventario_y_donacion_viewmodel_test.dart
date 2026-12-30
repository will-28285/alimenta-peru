import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:alimentaperu_app/data/repositories/inventario_repository.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/services/donacion_service.dart';
import 'package:alimentaperu_app/data/services/inventario_service.dart';
import 'package:alimentaperu_app/data/models/salida_model.dart';
import 'package:alimentaperu_app/viewmodels/donacion_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/inventario_viewmodel.dart';

class MockRepo extends Mock implements InventarioRepository {}

class MockAuth extends Mock implements AuthService {}

class MockDonaciones extends Mock implements DonacionService {}

void main() {
  final manana = DateTime.now().add(const Duration(days: 1));
  final ayer = DateTime.now().subtract(const Duration(days: 1));

  group('InventarioViewModel', () {
    late MockRepo repo;
    late InventarioViewModel vm;

    setUp(() {
      repo = MockRepo();
      final auth = MockAuth();
      when(() => auth.currentUid).thenReturn('cocina1');
      vm = InventarioViewModel(repo, auth);
    });

    Future<String?> ingreso({double? cantidad = 5, DateTime? vence}) {
      return vm.registrarIngreso(
        nombre: 'Arroz',
        categoria: 'Abarrotes',
        cantidad: cantidad,
        unidad: 'kg',
        fechaVencimiento: vence ?? manana,
        procedencia: 'Compra',
      );
    }

    test('ingreso inválido no llega al repositorio', () async {
      expect(await ingreso(cantidad: -1), isNotNull);
      expect(await ingreso(vence: ayer), isNotNull);
      verifyNever(
        () => repo.registrarIngreso(
          nombre: any(named: 'nombre'),
          categoria: any(named: 'categoria'),
          cantidad: any(named: 'cantidad'),
          unidad: any(named: 'unidad'),
          fechaVencimiento: any(named: 'fechaVencimiento'),
          procedencia: any(named: 'procedencia'),
        ),
      );
    });

    test('ingreso válido se guarda', () async {
      when(
        () => repo.registrarIngreso(
          nombre: 'Arroz',
          categoria: 'Abarrotes',
          cantidad: 5,
          unidad: 'kg',
          fechaVencimiento: manana,
          procedencia: 'Compra',
        ),
      ).thenAnswer((_) async {});

      expect(await ingreso(), isNull);
      expect(vm.guardando, isFalse);
    });

    test('salida extraordinaria exige tipo, causa de merma y motivo', () async {
      Future<String?> salida({
        String? tipo,
        String? motivo,
        String? causa = CausaMerma.deterioro,
      }) => vm.registrarSalidaExtraordinaria(
        producto: 'Arroz',
        cantidad: 2,
        unidad: 'kg',
        tipo: tipo,
        motivo: motivo,
        causa: causa,
      );

      expect(await salida(tipo: null, motivo: 'x'), contains('tipo'));
      expect(await salida(tipo: 'ROBO', motivo: 'x'), contains('tipo'));
      expect(
        await salida(tipo: TipoSalida.merma, motivo: ' '),
        contains('motivo'),
      );
      expect(
        await salida(tipo: TipoSalida.merma, motivo: 'x', causa: null),
        contains('causa'),
      );

      when(
        () => repo.registrarSalidaExtraordinaria(
          producto: 'Arroz',
          cantidad: 2,
          unidad: 'kg',
          tipo: TipoSalida.merma,
          motivo: 'Malogrado',
          causa: CausaMerma.deterioro,
          usuarioId: 'cocina1',
        ),
      ).thenAnswer((_) async => null);
      expect(await salida(tipo: TipoSalida.merma, motivo: 'Malogrado'), isNull);
    });

    test('un error inesperado se muestra como mensaje', () async {
      when(
        () => repo.registrarSalidaExtraordinaria(
          producto: any(named: 'producto'),
          cantidad: any(named: 'cantidad'),
          unidad: any(named: 'unidad'),
          tipo: any(named: 'tipo'),
          motivo: any(named: 'motivo'),
          causa: any(named: 'causa'),
          usuarioId: any(named: 'usuarioId'),
        ),
      ).thenThrow(Exception('red'));

      final error = await vm.registrarSalidaExtraordinaria(
        producto: 'Arroz',
        cantidad: 2,
        unidad: 'kg',
        tipo: TipoSalida.ajuste,
        motivo: 'Conteo',
      );
      expect(error, contains('No se pudo guardar'));
      expect(vm.guardando, isFalse);
    });
  });

  group('DonacionViewModel (formulario de donaciones)', () {
    late MockDonaciones donaciones;
    late DonacionViewModel vm;

    setUp(() {
      donaciones = MockDonaciones();
      final auth = MockAuth();
      when(() => auth.currentUid).thenReturn('com1');
      vm = DonacionViewModel(donaciones, auth);
    });

    Future<String?> donar({double? cantidad = 3, DateTime? vence}) {
      return vm.registrarDonacion(
        productoNombre: 'Lenteja',
        cantidadDonada: cantidad,
        unidad: 'kg',
        categoria: 'Menestras',
        fechaVencimiento: vence ?? manana,
      );
    }

    test(
      'rechaza cantidad negativa y vencimiento pasado sin escribir',
      () async {
        expect(await donar(cantidad: -3), contains('mayor que cero'));
        expect(await donar(cantidad: 0), contains('mayor que cero'));
        expect(await donar(vence: ayer), contains('ya pasó'));
        verifyNever(
          () => donaciones.registrar(
            donanteId: any(named: 'donanteId'),
            productoNombre: any(named: 'productoNombre'),
            cantidadDonada: any(named: 'cantidadDonada'),
            unidad: any(named: 'unidad'),
            categoria: any(named: 'categoria'),
            fechaVencimiento: any(named: 'fechaVencimiento'),
            procedencia: any(named: 'procedencia'),
          ),
        );
      },
    );

    test('donación válida se registra a nombre del comensal', () async {
      when(
        () => donaciones.registrar(
          donanteId: 'com1',
          productoNombre: 'Lenteja',
          cantidadDonada: 3,
          unidad: 'kg',
          categoria: 'Menestras',
          fechaVencimiento: manana,
          procedencia: DonacionViewModel.procedenciaComensal,
        ),
      ).thenAnswer((_) async {});

      expect(await donar(), isNull);
    });
  });
}
