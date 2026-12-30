import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/reserva_racion.dart';
import 'package:alimentaperu_app/data/services/reserva_service.dart';

void main() {
  late FakeFirebaseFirestore db;
  late ReservaService servicio;
  // 2 de octubre de 2026, 10:00 en Lima (antes del corte de las 11:00).
  final ahora = DateTime.utc(2026, 10, 2, 15);

  Future<void> crearMenu(String id, num raciones, {DateTime? fecha}) {
    return db.collection(Collections.menues).doc(id).set({
      'plato': 'Arroz con lentejas',
      'raciones': raciones,
      'fecha': Timestamp.fromDate(fecha ?? ahora),
    });
  }

  Future<Map<String, dynamic>> usuario(String uid) async =>
      (await db.collection(Collections.usuarios).doc(uid).get()).data() ?? {};

  Future<num> raciones(String id) async =>
      (await db.collection(Collections.menues).doc(id).get())['raciones'];

  Future<void> reservar(String uid, String menuId, {DateTime? cuando}) =>
      servicio.reservar(uid: uid, menuId: menuId, ahora: cuando ?? ahora);

  setUp(() async {
    db = FakeFirebaseFirestore();
    servicio = ReservaService(firestore: db);
    for (final uid in ['ana', 'luz']) {
      await db.collection(Collections.usuarios).doc(uid).set({
        'rol': 'comensal',
      });
    }
  });

  test('la reserva cuenta en el menú y el personal la ve en vivo', () async {
    await crearMenu('m1', 40);
    await reservar('ana', 'm1');
    await reservar('luz', 'm1');

    final menu = (await db.collection(Collections.menues).doc('m1').get())
        .data()!;
    expect(menu['reservadas'], 2);
    expect(menu['_sync_ts'], isA<Timestamp>());
    expect(await servicio.reservadasDelDiaStream(ahora).first, 2);
    final delDia = (await servicio.menusDelDiaStream(ahora).first).single;
    expect(delDia.raciones, 38);
    expect(delDia.reservadas, 2);
  });

  test('día en hora de Lima', () {
    expect(ReservaService.diaLima(DateTime.utc(2026, 10, 2, 17)), 20261002);
    // 03:00 UTC del 2 de octubre todavía es 1 de octubre en Lima.
    expect(ReservaService.diaLima(DateTime.utc(2026, 10, 2, 3)), 20261001);
  });

  test(
    'reserva: resta una ración, cuenta y crea la reserva sin cobrar',
    () async {
      await crearMenu('m1', 40);

      await reservar('ana', 'm1');

      expect(await raciones('m1'), 39);
      final u = await usuario('ana');
      expect(u['conteoReservas'], 1);
      expect(u['diaReserva'], 20261002);
      final r = (await db.collection(Collections.reservas).get()).docs.single;
      expect(r['plato'], 'Arroz con lentejas');
      expect(r['dia'], 20261002);
      expect(r['estado'], EstadoReserva.reservada);
      expect(r['uid'], 'ana');
    },
  );

  test('tercera reserva del día: se rechaza y no cambia nada', () async {
    await crearMenu('m1', 40);
    await reservar('ana', 'm1');
    await reservar('ana', 'm1');

    await expectLater(
      reservar('ana', 'm1'),
      throwsA(
        isA<ReservaException>().having(
          (e) => e.mensaje,
          'mensaje',
          contains('máximo'),
        ),
      ),
    );
    expect(await raciones('m1'), 38);
    expect((await usuario('ana'))['conteoReservas'], 2);
  });

  test('reserva con contador en cero: se rechaza', () async {
    await crearMenu('m1', 0);

    await expectLater(
      reservar('ana', 'm1'),
      throwsA(
        isA<ReservaException>().having(
          (e) => e.mensaje,
          'mensaje',
          contains('no quedan'),
        ),
      ),
    );
    expect(await raciones('m1'), 0);
    expect((await usuario('ana'))['conteoReservas'], isNull);
  });

  test('la última ración es para una sola comensal', () async {
    await crearMenu('m1', 1);

    await reservar('ana', 'm1');
    await expectLater(reservar('luz', 'm1'), throwsA(isA<ReservaException>()));

    expect(await raciones('m1'), 0);
  });

  test('al día siguiente el límite vuelve a empezar', () async {
    final manana = ahora.add(const Duration(days: 1));
    await crearMenu('hoy', 40);
    await crearMenu('manana', 40, fecha: manana);
    await reservar('ana', 'hoy');
    await reservar('ana', 'hoy');

    await reservar('ana', 'manana', cuando: manana);

    final u = await usuario('ana');
    expect(u['conteoReservas'], 1);
    expect(u['diaReserva'], 20261003);
  });

  test('no se puede reservar el menú de otro día', () async {
    await crearMenu('ayer', 40, fecha: ahora.subtract(const Duration(days: 1)));

    await expectLater(
      reservar('ana', 'ayer'),
      throwsA(isA<ReservaException>()),
    );
    expect(await raciones('ayer'), 40);
  });

  test('menú inexistente', () async {
    await expectLater(
      reservar('ana', 'nada'),
      throwsA(isA<ReservaException>()),
    );
  });

  test('menú del día, conteo e historial se leen como streams', () async {
    final local = DateTime(2026, 10, 2, 10);
    await crearMenu('m1', 40, fecha: local);
    await crearMenu('ayer', 40, fecha: local.subtract(const Duration(days: 1)));

    final menu = await servicio.menuDelDiaStream(local).first;
    expect(menu!.id, 'm1');
    expect(menu.raciones, 40);

    expect(await servicio.reservasDelDiaStream('luz', local).first, 0);
    await servicio.reservar(uid: 'ana', menuId: 'm1', ahora: local);
    await expectLater(
      servicio.reservasDelDiaStream('ana', local),
      emitsThrough(1),
    );
    expect(
      (await servicio.historialStream('ana').first).single.plato,
      'Arroz con lentejas',
    );
  });
}
