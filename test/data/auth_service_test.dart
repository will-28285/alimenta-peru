import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/services/donacion_service.dart';
import 'package:alimentaperu_app/viewmodels/donacion_viewmodel.dart';

class MockFirebaseAuth extends Mock implements FirebaseAuth {}

class MockUser extends Mock implements User {}

class MockCredential extends Mock implements UserCredential {}

class MockAuthService extends Mock implements AuthService {}

void main() {
  late FakeFirebaseFirestore db;
  late MockFirebaseAuth fbAuth;
  late AuthService auth;

  setUp(() {
    db = FakeFirebaseFirestore();
    fbAuth = MockFirebaseAuth();
    auth = AuthService(auth: fbAuth, firestore: db);
  });

  test(
    'getRol: rol guardado, comensal por defecto y null si no existe',
    () async {
      await db.collection(Collections.usuarios).doc('a').set({'rol': 'cocina'});
      await db.collection(Collections.usuarios).doc('b').set({'nombre': 'x'});

      expect(await auth.getRol('a'), 'cocina');
      expect(await auth.getRol('b'), 'comensal');
      expect(await auth.getRol('nadie'), isNull);
    },
  );

  test('registrar crea el documento como comensal, sin saldo', () async {
    final user = MockUser();
    final cred = MockCredential();
    when(() => user.uid).thenReturn('nuevo');
    when(() => cred.user).thenReturn(user);
    when(
      () => fbAuth.createUserWithEmailAndPassword(
        email: 'ana@b.pe',
        password: 'clave123',
      ),
    ).thenAnswer((_) async => cred);

    await auth.registrar(
      email: ' ana@b.pe ',
      password: 'clave123',
      nombre: ' Ana ',
      apellido: 'Quispe',
      dni: '12345678',
      edad: 30,
      comedor: 'Comedor Villa El Salvador',
    );

    final doc = await db.collection(Collections.usuarios).doc('nuevo').get();
    expect(doc['rol'], 'comensal');
    expect(doc['nombre'], 'Ana');
    expect(doc.data()!.containsKey('saldo'), isFalse);
    // Ley N.° 29733: queda la aceptación del uso de datos con su fecha.
    expect(doc['consentimiento_datos'], isTrue);
    expect(doc.data()!['consentimiento_fecha'], isNotNull);
  });

  test('inicio de sesión, recuperación y cierre delegan en Firebase', () async {
    final cred = MockCredential();
    when(
      () => fbAuth.signInWithEmailAndPassword(
        email: 'ana@b.pe',
        password: 'clave123',
      ),
    ).thenAnswer((_) async => cred);
    when(
      () => fbAuth.sendPasswordResetEmail(email: 'ana@b.pe'),
    ).thenAnswer((_) async {});
    when(() => fbAuth.signOut()).thenAnswer((_) async {});
    when(() => fbAuth.currentUser).thenReturn(null);

    expect(await auth.signIn(' ana@b.pe ', 'clave123'), cred);
    await auth.sendPasswordReset(' ana@b.pe ');
    await auth.signOut();
    expect(auth.currentUid, isNull);
    verify(() => fbAuth.signOut()).called(1);
  });

  test('historial de donaciones del comensal', () async {
    final servicio = DonacionService(firestore: db);
    final authServ = MockAuthService();
    when(() => authServ.currentUid).thenReturn('com1');
    final vm = DonacionViewModel(servicio, authServ);
    await vm.registrarDonacion(
      productoNombre: 'Arroz',
      cantidadDonada: 2,
      unidad: 'kg',
      categoria: 'Abarrotes',
      fechaVencimiento: DateTime.now().add(const Duration(days: 5)),
    );

    expect((await vm.historialStream().first).single.producto, 'Arroz');

    when(() => authServ.currentUid).thenReturn(null);
    expect(
      await vm.registrarDonacion(
        productoNombre: 'Arroz',
        cantidadDonada: 2,
        unidad: 'kg',
        categoria: 'Abarrotes',
        fechaVencimiento: DateTime.now().add(const Duration(days: 5)),
      ),
      contains('Sesión'),
    );
    expect(await vm.historialStream().isEmpty, isTrue);
  });
}
