import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:alimentaperu_app/data/models/beneficiario_model.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/services/beneficiario_service.dart';
import 'package:alimentaperu_app/viewmodels/padron_beneficiarios_viewmodel.dart';

class MockAuth extends Mock implements AuthService {}

class MockBeneficiarios extends Mock implements BeneficiarioService {}

void main() {
  late FakeFirebaseFirestore db;
  late BeneficiarioService servicio;

  setUp(() {
    db = FakeFirebaseFirestore();
    servicio = BeneficiarioService(firestore: db);
  });

  group('PadronBeneficiariosViewModel', () {
    late PadronBeneficiariosViewModel vm;
    setUp(() => vm = PadronBeneficiariosViewModel(servicio));

    Future<String?> guardar(
      String dni, {
      String? original,
      String? cat,
      bool consentimiento = true,
    }) {
      return vm.guardar(
        dniOriginal: original,
        dni: dni,
        nombres: 'Ana',
        apellidos: 'Quispe',
        categoria: cat ?? CategoriaVulnerabilidad.gestanteLactante,
        consentimiento: consentimiento,
      );
    }

    test('un registro nuevo exige el consentimiento; editar no', () async {
      expect(
        await guardar('12345678', consentimiento: false),
        PadronBeneficiariosViewModel.mensajeConsentimiento,
      );
      expect((await servicio.padronStream().first), isEmpty);

      expect(await guardar('12345678'), isNull);
      expect(
        await guardar('12345678', original: '12345678', consentimiento: false),
        isNull,
      );
    });

    test('registra y avisa si el DNI ya existe', () async {
      expect(await guardar('12345678'), isNull);
      expect(await guardar('12345678'), contains('Ya existe'));
      expect(vm.guardando, isFalse);
    });

    test('valida antes de guardar', () async {
      expect(await guardar('123'), contains('8 números'));
      expect((await servicio.padronStream().first), isEmpty);
    });

    test('edita y elimina', () async {
      await guardar('12345678');
      expect(
        await guardar(
          '12345678',
          original: '12345678',
          cat: CategoriaVulnerabilidad.discapacidad,
        ),
        isNull,
      );
      expect(
        (await vm.padronStream().first).single.categoria,
        CategoriaVulnerabilidad.discapacidad,
      );
      expect(await vm.eliminar('12345678'), isNull);
    });

    test('filtra por nombre o DNI', () {
      const lista = [
        BeneficiarioModel(
          dni: '11112222',
          nombres: 'Rosa',
          apellidos: 'Huamán',
          categoria: CategoriaVulnerabilidad.tbc,
        ),
        BeneficiarioModel(
          dni: '33334444',
          nombres: 'Luz',
          apellidos: 'Mamani',
          categoria: CategoriaVulnerabilidad.tbc,
        ),
      ];
      expect(PadronBeneficiariosViewModel.filtrar(lista, 'ROSA'), hasLength(1));
      expect(PadronBeneficiariosViewModel.filtrar(lista, '3333'), hasLength(1));
      expect(PadronBeneficiariosViewModel.filtrar(lista, ' '), hasLength(2));
    });

    test('importar informa el resultado', () async {
      expect(
        await vm.importarPadronAnterior(),
        contains('ya están en el padrón'),
      );
      final mock = MockBeneficiarios();
      when(() => mock.importarDesdeUsuarios()).thenAnswer((_) async => 3);
      expect(
        await PadronBeneficiariosViewModel(mock).importarPadronAnterior(),
        contains('3 comensales'),
      );
      when(() => mock.importarDesdeUsuarios()).thenThrow(Exception('red'));
      expect(
        await PadronBeneficiariosViewModel(mock).importarPadronAnterior(),
        contains('No se pudo'),
      );
      // Al abrir el padrón se agregan solos, sin mostrar errores.
      expect(await PadronBeneficiariosViewModel(mock).importarSilencioso(), 0);
      when(() => mock.importarDesdeUsuarios()).thenAnswer((_) async => 2);
      expect(await PadronBeneficiariosViewModel(mock).importarSilencioso(), 2);
    });
  });
}
