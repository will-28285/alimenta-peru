import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/beneficiario_model.dart';
import 'package:alimentaperu_app/data/services/beneficiario_service.dart';

void main() {
  late FakeFirebaseFirestore db;
  late BeneficiarioService servicio;

  BeneficiarioModel persona(
    String dni, {
    String nombres = 'Ana',
    String categoria = CategoriaVulnerabilidad.adultoMayor,
  }) => BeneficiarioModel(
    dni: dni,
    nombres: nombres,
    apellidos: 'Quispe',
    categoria: categoria,
  );

  Future<List<String>> dnis() async =>
      (await db.collection(Collections.beneficiarios).get()).docs
          .map((d) => d.id)
          .toList();

  setUp(() {
    db = FakeFirebaseFirestore();
    servicio = BeneficiarioService(firestore: db);
  });

  group('Validación', () {
    String? validar({
      String dni = '12345678',
      String nombres = 'Ana',
      String apellidos = 'Quispe',
      String? categoria = CategoriaVulnerabilidad.tbc,
    }) => BeneficiarioModel.validar(
      dni: dni,
      nombres: nombres,
      apellidos: apellidos,
      categoria: categoria,
    );

    test('datos completos son válidos', () => expect(validar(), isNull));

    test('DNI de exactamente 8 números', () {
      expect(validar(dni: '1234567'), contains('8 números'));
      expect(validar(dni: '123456789'), contains('8 números'));
      expect(validar(dni: '1234567a'), contains('8 números'));
    });

    test('exige nombres, apellidos y categoría válida', () {
      expect(validar(nombres: ' '), isNotNull);
      expect(validar(apellidos: ''), isNotNull);
      expect(validar(categoria: null), contains('categoría'));
      expect(validar(categoria: 'Inventada'), contains('categoría'));
    });
  });

  test('crear y rechazar DNI duplicado', () async {
    await servicio.crear(persona('12345678'));

    await expectLater(
      servicio.crear(persona('12345678', nombres: 'Otra')),
      throwsA(isA<DniDuplicadoException>()),
    );
    final doc = await db
        .collection(Collections.beneficiarios)
        .doc('12345678')
        .get();
    expect(doc['nombres'], 'Ana');
    // Ley N.° 29733: queda la aceptación del uso de datos con su fecha.
    expect(doc['consentimiento_datos'], isTrue);
    expect(doc.data()!['consentimiento_fecha'], isNotNull);
  });

  test('actualizar sin cambiar el DNI', () async {
    await servicio.crear(persona('12345678'));

    await servicio.actualizar(
      '12345678',
      persona('12345678', categoria: CategoriaVulnerabilidad.tbc),
    );

    final lista = await servicio.padronStream().first;
    expect(lista.single.categoria, CategoriaVulnerabilidad.tbc);
  });

  test('corregir el DNI mueve el registro y respeta duplicados', () async {
    await servicio.crear(persona('12345678'));
    await servicio.crear(persona('99990000', nombres: 'Luz'));

    await servicio.actualizar('12345678', persona('12345679'));
    expect(await dnis(), unorderedEquals(['12345679', '99990000']));

    await expectLater(
      servicio.actualizar('12345679', persona('99990000')),
      throwsA(isA<DniDuplicadoException>()),
    );
    expect(await dnis(), unorderedEquals(['12345679', '99990000']));
  });

  test('registrar raciones del día guarda el detalle', () async {
    await servicio.crear(persona('12345678'));

    await servicio.registrarRaciones(
      dni: '12345678',
      cantidad: 2,
      dia: 20261002,
      usuarioId: 'cocina1',
    );

    final b = (await servicio.padronStream().first).single;
    expect(b.racionesDelDia(20261002), 2);
    expect(b.racionesDelDia(20261003), 0);
    final entrega = await db
        .collection(Collections.beneficiarios)
        .doc('12345678')
        .collection(Collections.entregas)
        .doc('20261002')
        .get();
    expect(entrega['cantidad'], 2);
    expect(entrega['registrado_por'], 'cocina1');
  });

  test('eliminar', () async {
    await servicio.crear(persona('12345678'));
    await servicio.eliminar('12345678');
    expect(await dnis(), isEmpty);
  });

  test('importar del padrón anterior sin duplicar ni tocar usuarios', () async {
    final usuarios = db.collection(Collections.usuarios);
    await usuarios.add({
      'rol': 'comensal',
      'nombre': 'Rosa',
      'apellido': 'Huamán',
      'dni': '11112222',
    });
    await usuarios.add({
      'rol': 'comensal',
      'nombre': 'Sin',
      'apellido': 'DNI',
      'dni': '12',
    });
    await usuarios.add({'rol': 'admin', 'nombre': 'Admin', 'dni': '33334444'});
    await usuarios.add({'rol': 'comensal', 'nombre': 'Ana', 'dni': '12345678'});
    await servicio.crear(persona('12345678'));

    expect(await servicio.importarDesdeUsuarios(), 1);
    expect(await servicio.importarDesdeUsuarios(), 0);

    final rosa = (await servicio.padronStream().first).firstWhere(
      (b) => b.dni == '11112222',
    );
    expect(rosa.nombreCompleto, 'Rosa Huamán');
    expect(rosa.categoria, CategoriaVulnerabilidad.porEvaluar);
    expect((await usuarios.get()).docs, hasLength(4));
  });

  test(
    'un comensal sin apellido entra al padrón y no frena a los demás',
    () async {
      final usuarios = db.collection(Collections.usuarios);
      await usuarios.add({
        'rol': 'comensal',
        'nombre': 'Luz',
        'dni': '55556666',
      });
      await usuarios.add({
        'rol': 'comensal',
        'nombre': 'Pedro',
        'apellido': 'Quispe',
        'dni': '77778888',
      });

      expect(await servicio.importarDesdeUsuarios(), 2);
      final padron = await servicio.padronStream().first;
      final luz = padron.firstWhere((b) => b.dni == '55556666');
      expect(luz.apellidos, BeneficiarioService.porCompletar);
    },
  );

  test('avisa cuando se registra un comensal nuevo', () async {
    final cambios = servicio.comensalesStream();
    final usuarios = db.collection(Collections.usuarios);
    await usuarios.add({'rol': 'comensal', 'nombre': 'Eva', 'dni': '99990000'});
    expect(await cambios.first, 1);
  });
}
