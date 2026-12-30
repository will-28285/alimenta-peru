import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:alimentaperu_app/data/algorithm/semaforo_vencimiento.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/repositories/inventario_repository.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/services/cocinera_service.dart';
import 'package:alimentaperu_app/data/services/donacion_service.dart';
import 'package:alimentaperu_app/data/models/menu_registrado_model.dart';
import 'package:alimentaperu_app/data/models/reserva_model.dart';
import 'package:alimentaperu_app/viewmodels/forgot_password_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/gestion_donaciones_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/inventario_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/registro_cocinera_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/registro_menu_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/registro_usuario_viewmodel.dart';

class MockAuth extends Mock implements AuthService {}

class MockRepo extends Mock implements InventarioRepository {}

class MockCredential extends Mock implements UserCredential {}

class MockUser extends Mock implements User {}

void main() {
  group('Recuperar contraseña', () {
    late MockAuth auth;
    late ForgotPasswordViewModel vm;
    setUp(() {
      auth = MockAuth();
      vm = ForgotPasswordViewModel(auth);
    });

    test('envía el correo', () async {
      when(() => auth.sendPasswordReset(any())).thenAnswer((_) async {});
      expect(await vm.enviarCorreo('a@b.pe'), isTrue);
      expect(vm.isLoading, isFalse);
    });

    test('mensajes de error en español', () async {
      for (final (codigo, texto) in [
        ('user-not-found', 'no está registrado'),
        ('invalid-email', 'formato'),
        ('otro', 'Error al enviar'),
      ]) {
        when(
          () => auth.sendPasswordReset(any()),
        ).thenThrow(FirebaseAuthException(code: codigo));
        expect(await vm.enviarCorreo('x'), isFalse);
        expect(vm.errorMessage, contains(texto));
      }
      when(() => auth.sendPasswordReset(any())).thenThrow(Exception());
      expect(await vm.enviarCorreo('x'), isFalse);
      expect(vm.errorMessage, contains('inesperado'));
    });
  });

  group('Registro de usuario', () {
    late MockAuth auth;
    late RegistroUsuarioViewModel vm;
    setUp(() {
      auth = MockAuth();
      vm = RegistroUsuarioViewModel(auth);
    });

    Future<bool> registrar({bool acepta = true}) => vm.registrar(
      nombre: 'Ana',
      apellido: 'Quispe',
      dni: '12345678',
      edad: ' 30 ',
      email: 'ana@b.pe',
      password: 'clave123',
      comedor: 'Comedor Villa El Salvador',
      aceptaDatos: acepta,
    );

    void stub(Future<UserCredential> Function() r) => when(
      () => auth.registrar(
        email: any(named: 'email'),
        password: any(named: 'password'),
        nombre: any(named: 'nombre'),
        apellido: any(named: 'apellido'),
        dni: any(named: 'dni'),
        edad: any(named: 'edad'),
        comedor: any(named: 'comedor'),
      ),
    ).thenAnswer((_) => r());

    test('sin aceptar el uso de datos no crea la cuenta', () async {
      stub(() async => MockCredential());
      expect(await registrar(acepta: false), isFalse);
      expect(vm.errorMessage, RegistroUsuarioViewModel.mensajeConsentimiento);
      expect(vm.isLoading, isFalse);
      verifyNever(
        () => auth.registrar(
          email: any(named: 'email'),
          password: any(named: 'password'),
          nombre: any(named: 'nombre'),
          apellido: any(named: 'apellido'),
          dni: any(named: 'dni'),
          edad: any(named: 'edad'),
          comedor: any(named: 'comedor'),
        ),
      );
    });

    test('registra y convierte la edad', () async {
      stub(() async => MockCredential());
      expect(await registrar(), isTrue);
      verify(
        () => auth.registrar(
          email: 'ana@b.pe',
          password: 'clave123',
          nombre: 'Ana',
          apellido: 'Quispe',
          dni: '12345678',
          edad: 30,
          comedor: 'Comedor Villa El Salvador',
        ),
      ).called(1);
    });

    test('errores', () async {
      stub(
        () => Future.error(
          FirebaseAuthException(
            code: 'email-already-in-use',
            message: 'The email address is already in use',
          ),
        ),
      );
      expect(await registrar(), isFalse);
      // El mensaje de Firebase (en inglés) se reemplaza por uno en español.
      expect(vm.errorMessage, 'Ese correo ya tiene una cuenta. Inicia sesión.');
      stub(() => Future.error(Exception()));
      expect(await registrar(), isFalse);
      expect(vm.errorMessage, contains('inesperado'));
      expect(vm.isLoading, isFalse);
    });
  });

  group('Registro con Google', () {
    late MockAuth auth;
    late RegistroUsuarioViewModel vm;
    late MockCredential cred;
    setUp(() {
      auth = MockAuth();
      vm = RegistroUsuarioViewModel(auth);
      final user = MockUser();
      when(() => user.uid).thenReturn('g1');
      when(() => user.email).thenReturn('ana@gmail.com');
      cred = MockCredential();
      when(() => cred.user).thenReturn(user);
      when(() => auth.signOut()).thenAnswer((_) async {});
      when(
        () => auth.crearPerfil(
          uid: any(named: 'uid'),
          email: any(named: 'email'),
          nombre: any(named: 'nombre'),
          apellido: any(named: 'apellido'),
          dni: any(named: 'dni'),
          edad: any(named: 'edad'),
          comedor: any(named: 'comedor'),
        ),
      ).thenAnswer((_) async {});
    });

    Future<bool> registrar({bool acepta = true}) => vm.registrarConGoogle(
      nombre: 'Ana',
      apellido: 'Quispe',
      dni: '12345678',
      edad: '30',
      comedor: 'Comedor Villa El Salvador',
      aceptaDatos: acepta,
    );

    test('sin aceptar el uso de datos no abre Google', () async {
      expect(await registrar(acepta: false), isFalse);
      expect(vm.errorMessage, RegistroUsuarioViewModel.mensajeConsentimiento);
      verifyNever(() => auth.signInWithGoogle());
    });

    test('crea el perfil con el correo de Google', () async {
      when(() => auth.signInWithGoogle()).thenAnswer((_) async => cred);
      when(() => auth.getRol('g1')).thenAnswer((_) async => null);

      expect(await registrar(), isTrue);
      verify(
        () => auth.crearPerfil(
          uid: 'g1',
          email: 'ana@gmail.com',
          nombre: 'Ana',
          apellido: 'Quispe',
          dni: '12345678',
          edad: 30,
          comedor: 'Comedor Villa El Salvador',
        ),
      ).called(1);
    });

    test('selector cerrado: sin mensaje de error', () async {
      when(() => auth.signInWithGoogle()).thenAnswer((_) async => null);

      expect(await registrar(), isFalse);
      expect(vm.errorMessage, isNull);
      expect(vm.isLoading, isFalse);
    });

    test('cuenta ya registrada: no la sobrescribe', () async {
      when(() => auth.signInWithGoogle()).thenAnswer((_) async => cred);
      when(() => auth.getRol('g1')).thenAnswer((_) async => 'admin');

      expect(await registrar(), isFalse);
      expect(vm.errorMessage, contains('Inicia sesión'));
      verifyNever(
        () => auth.crearPerfil(
          uid: any(named: 'uid'),
          email: any(named: 'email'),
          nombre: any(named: 'nombre'),
          apellido: any(named: 'apellido'),
          dni: any(named: 'dni'),
          edad: any(named: 'edad'),
          comedor: any(named: 'comedor'),
        ),
      );
      verify(() => auth.signOut()).called(1);
    });
  });

  group('Cocineras, menú y donaciones', () {
    late FakeFirebaseFirestore db;
    setUp(() => db = FakeFirebaseFirestore());

    test('RegistroCocineraViewModel registra, lista y elimina', () async {
      final vm = RegistroCocineraViewModel(CocineraService(firestore: db));
      await vm.registrar(
        comedor: 'VES',
        nombre: 'Carmen',
        apellido: 'Q',
        edad: 40,
      );
      final lista = await vm.cocinerasStream().first;
      expect(lista.single.nombre, 'Carmen');
      await vm.eliminar(lista.single.id);
      expect(await vm.cocinerasStream().first, isEmpty);
    });

    test('RegistroMenuViewModel delega y maneja errores', () async {
      final repo = MockRepo();
      when(
        () => repo.historialMenusStream(),
      ).thenAnswer((_) => Stream.value(const <MenuRegistradoModel>[]));
      final vm = RegistroMenuViewModel(repo, CocineraService(firestore: db));
      Future<String?> guardar() => vm.guardarMenu(
        insumos: const [],
        plato: 'Guiso',
        cocinera: 'Carmen',
        raciones: 40,
        fechaMenu: DateTime(2026),
      );
      void stub(Future<String?> Function() r) => when(
        () => repo.registrarMenuConFifo(
          insumos: any(named: 'insumos'),
          plato: any(named: 'plato'),
          cocinera: any(named: 'cocinera'),
          raciones: any(named: 'raciones'),
          fechaMenu: any(named: 'fechaMenu'),
        ),
      ).thenAnswer((_) => r());

      stub(() async => null);
      expect(await guardar(), isNull);
      stub(() async => 'Stock insuficiente de Arroz');
      expect(await guardar(), contains('Stock insuficiente'));
      stub(() => Future.error(Exception()));
      expect(await guardar(), 'Error al guardar');
      expect(vm.guardando, isFalse);
      expect(await vm.cocinerasStream().first, isEmpty);
      expect(await vm.historialRecienteStream().first, isEmpty);
    });

    test(
      'GestionDonacionesViewModel aprueba y avisa si ya fue procesada',
      () async {
        final servicio = DonacionService(firestore: db);
        final vm = GestionDonacionesViewModel(servicio);
        await servicio.registrar(
          donanteId: 'com1',
          productoNombre: 'Arroz',
          cantidadDonada: 5,
          unidad: 'kg',
          categoria: 'Abarrotes',
          fechaVencimiento: DateTime(2030),
          procedencia: 'Donación de comensal',
        );
        final pendiente = (await vm.pendientesStream().first).single;

        expect(await vm.validar(pendiente.id), isNull);
        expect(await vm.validar(pendiente.id), contains('ya fue procesada'));
      },
    );
  });

  group('Panel de reportes (InventarioViewModel)', () {
    final hoy = DateTime(2026, 10, 2);
    LoteModel lote(
      String n,
      double c,
      int dias, {
      String? estado,
      String u = 'kg',
    }) => LoteModel(
      id: '$n$dias$c',
      nombre: n,
      categoria: 'X',
      cantidad: c,
      unidad: u,
      fechaVencimiento: hoy.add(Duration(days: dias)),
      estado: estado ?? LoteModel.estadoDisponible,
    );

    test('filtra por semáforo', () {
      final lotes = [lote('A', 1, 10), lote('B', 1, 20), lote('C', 1, 40)];
      expect(
        InventarioViewModel.filtrarPorSemaforo(lotes, null, hoy),
        hasLength(3),
      );
      expect(
        InventarioViewModel.filtrarPorSemaforo(
          lotes,
          Semaforo.rojo,
          hoy,
        ).single.nombre,
        'A',
      );
      expect(
        InventarioViewModel.filtrarPorSemaforo(
          lotes,
          Semaforo.amarillo,
          hoy,
        ).single.nombre,
        'B',
      );
      expect(
        InventarioViewModel.filtrarPorSemaforo(
          lotes,
          Semaforo.verde,
          hoy,
        ).single.nombre,
        'C',
      );
    });

    test('stock total por insumo, con agotados en cero', () {
      final t = InventarioViewModel.stockTotal([
        lote('Arroz', 25, 10),
        lote('Arroz', 40, 60),
        lote('Sal', 0, 5, estado: LoteModel.estadoAgotado),
        lote('Aceite', 2, 30, u: 'lt'),
      ]);
      expect(t.map((e) => '${e.nombre}:${e.total}${e.unidad}'), [
        'Aceite:2.0lt',
        'Arroz:65.0kg',
        'Sal:0.0kg',
      ]);
    });

    test('stock total no duplica un insumo escrito distinto ni en otra '
        'unidad agotada', () {
      final t = InventarioViewModel.stockTotal([
        lote('Arroz', 10, 10),
        lote('arroz ', 5, 20),
        lote('Arroz', 0, 2, u: 'saco', estado: LoteModel.estadoAgotado),
        lote('Sal', 0, 5, estado: LoteModel.estadoAgotado),
        lote('sal', 0, 6, estado: LoteModel.estadoAgotado),
      ]);
      expect(t.map((e) => '${e.nombre}:${e.total}${e.unidad}'), [
        'Arroz:15.0kg',
        'Sal:0.0kg',
      ]);
    });

    test('lotes con stock y menús del día desde Firestore', () async {
      final repo = MockRepo();
      when(() => repo.todosLosLotesStream()).thenAnswer(
        (_) => Stream.value([
          lote('Arroz', 5, 30),
          lote('Arroz', 0, 2, estado: LoteModel.estadoAgotado),
          lote('Pollo', 3, 4),
        ]),
      );
      when(() => repo.menusDelDiaStream(any())).thenAnswer(
        (_) => Stream.value(const [
          MenuDelDia(id: 'm1', plato: 'Guiso', raciones: 10),
        ]),
      );
      when(() => repo.cambiosEnMenus()).thenAnswer((_) => Stream.value(null));
      final vm = InventarioViewModel(repo, MockAuth());

      expect((await vm.lotesConStock().first).map((l) => l.nombre), [
        'Pollo',
        'Arroz',
      ]);
      expect(await vm.todosLosLotes().first, hasLength(3));

      expect(
        (await vm.menusDelDia(DateTime(2026, 10, 2)).first).single.plato,
        'Guiso',
      );
      await vm.cambiosEnMenus().first; // emite al cambiar los menús
    });
  });
}
