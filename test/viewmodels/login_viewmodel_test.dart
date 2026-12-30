import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:alimentaperu_app/data/roles.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/viewmodels/login_viewmodel.dart';

class MockAuthService extends Mock implements AuthService {}

class MockUser extends Mock implements User {}

class MockCredential extends Mock implements UserCredential {}

void main() {
  late MockAuthService auth;
  late MockUser user;
  late LoginViewModel vm;

  setUp(() {
    auth = MockAuthService();
    user = MockUser();
    when(() => user.uid).thenReturn('u1');
    final cred = MockCredential();
    when(() => cred.user).thenReturn(user);
    when(() => auth.signIn(any(), any())).thenAnswer((_) async => cred);
    when(() => auth.signOut()).thenAnswer((_) async {});
    vm = LoginViewModel(auth);
  });

  group('Redirección por rol al iniciar sesión', () {
    for (final caso in {
      'admin': '/dashboard',
      'cocina': '/panel_cocina',
      'comensal': '/comensal_dashboard',
      ' ADMIN ': '/dashboard',
      'desconocido': '/comensal_dashboard',
    }.entries) {
      test('rol "${caso.key}" → ${caso.value}', () async {
        when(() => auth.getRol('u1')).thenAnswer((_) async => caso.key);

        final ruta = await vm.iniciarSesion('a@b.pe', 'clave123');

        expect(ruta, caso.value);
        expect(vm.errorMessage, isEmpty);
      });
    }

    test('sin documento de usuario: error y cierra la sesión', () async {
      when(() => auth.getRol('u1')).thenAnswer((_) async => null);

      final ruta = await vm.iniciarSesion('a@b.pe', 'clave123');

      expect(ruta, isNull);
      expect(vm.errorMessage, isNotEmpty);
      verify(() => auth.signOut()).called(1);
    });

    test(
      'credenciales inválidas: mensaje que no revela si el correo existe',
      () async {
        when(
          () => auth.signIn(any(), any()),
        ).thenThrow(FirebaseAuthException(code: 'user-not-found'));
        await vm.iniciarSesion('a@b.pe', 'x');
        final noExiste = vm.errorMessage;

        when(
          () => auth.signIn(any(), any()),
        ).thenThrow(FirebaseAuthException(code: 'wrong-password'));
        await vm.iniciarSesion('a@b.pe', 'x');

        expect(vm.errorMessage, noExiste);
      },
    );
  });

  group('Sesión guardada (splash)', () {
    test('sin usuario → /login', () async {
      when(() => auth.currentUser).thenReturn(null);
      expect(await vm.rutaSegunSesion(), '/login');
    });

    test('con usuario cocina → panel de cocina', () async {
      when(() => auth.currentUser).thenReturn(user);
      when(() => auth.getRol('u1')).thenAnswer((_) async => 'cocina');

      expect(await vm.rutaSegunSesion(), '/panel_cocina');
      expect(vm.rol, Roles.cocina);
    });

    test('cerrar sesión borra el rol', () async {
      when(() => auth.currentUser).thenReturn(user);
      when(() => auth.getRol('u1')).thenAnswer((_) async => 'admin');
      await vm.rutaSegunSesion();

      await vm.cerrarSesion();

      expect(vm.rol, isNull);
      expect(vm.puedeAcceder('/dashboard'), isFalse);
    });
  });

  test('saludo: usa el nombre, si está vacío el correo, y si no "Usuario"', () {
    when(() => auth.currentUser).thenReturn(user);
    when(() => user.displayName).thenReturn('');
    when(() => user.email).thenReturn('rosa@prueba.pe');
    expect(vm.nombreParaSaludo, 'rosa');

    when(() => user.displayName).thenReturn('Rosa Quispe');
    expect(vm.nombreParaSaludo, 'Rosa Quispe');

    when(() => auth.currentUser).thenReturn(null);
    expect(vm.nombreParaSaludo, 'Usuario');
  });

  group('Ingreso con Google', () {
    test('cuenta registrada: va al panel de su rol', () async {
      final cred = MockCredential();
      when(() => cred.user).thenReturn(user);
      when(() => auth.signInWithGoogle()).thenAnswer((_) async => cred);
      when(() => auth.getRol('u1')).thenAnswer((_) async => 'cocina');

      expect(await vm.iniciarSesionConGoogle(), '/panel_cocina');
      expect(vm.errorMessage, isEmpty);
    });

    test('selector cerrado: sin ruta ni mensaje', () async {
      when(() => auth.signInWithGoogle()).thenAnswer((_) async => null);

      expect(await vm.iniciarSesionConGoogle(), isNull);
      expect(vm.errorMessage, isEmpty);
      expect(vm.isLoading, isFalse);
    });

    test('cuenta sin registrar: entra directo a completar sus datos', () async {
      final cred = MockCredential();
      when(() => cred.user).thenReturn(user);
      when(() => auth.signInWithGoogle()).thenAnswer((_) async => cred);
      when(() => auth.getRol('u1')).thenAnswer((_) async => null);

      expect(
        await vm.iniciarSesionConGoogle(),
        LoginViewModel.rutaCompletarRegistro,
      );
      expect(vm.errorMessage, isEmpty);
      // La sesión de Google sigue abierta para completar el registro.
      verifyNever(() => auth.signOut());
    });

    test('falla de Google: mensaje genérico', () async {
      when(() => auth.signInWithGoogle()).thenThrow(Exception('x'));

      expect(await vm.iniciarSesionConGoogle(), isNull);
      expect(vm.errorMessage, 'No se pudo ingresar con Google.');
    });
  });
}
