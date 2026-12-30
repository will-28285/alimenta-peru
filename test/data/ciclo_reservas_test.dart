import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/reserva_racion.dart';
import 'package:alimentaperu_app/data/services/procesador_reservas.dart';
import 'package:alimentaperu_app/data/services/reserva_service.dart';

/// Hora de Lima del 2 de octubre de 2026 (UTC-5).
DateTime lima(int h, [int m = 0, int dia = 2]) =>
    DateTime.utc(2026, 10, dia, h + 5, m);

void main() {
  late FakeFirebaseFirestore db;
  late ReservaService servicio;

  Future<Map<String, dynamic>> menu() async =>
      (await db.collection(Collections.menues).doc('m1').get()).data()!;

  Future<Map<String, dynamic>> reserva(String id) async =>
      (await db.collection(Collections.reservas).doc(id).get()).data()!;

  Future<Map<String, dynamic>> faltas(String uid) async =>
      (await db.collection(Collections.faltasComensal).doc(uid).get()).data()!;

  Future<String> reservar(String uid, {DateTime? cuando}) =>
      servicio.reservar(uid: uid, menuId: 'm1', ahora: cuando ?? lima(10));

  setUp(() async {
    db = FakeFirebaseFirestore();
    servicio = ReservaService(firestore: db);
    await db.collection(Collections.menues).doc('m1').set({
      'plato': 'Lentejas',
      'raciones': 10,
      'preparadas': 10,
      'fecha': Timestamp.fromDate(lima(8)),
    });
    for (final (uid, dni) in [('ana', '70000001'), ('luz', '70000002')]) {
      await db.collection(Collections.usuarios).doc(uid).set({
        'nombre': uid == 'ana' ? 'Ana' : 'Luz',
        'apellido': 'Quispe',
        'dni': dni,
        'rol': 'comensal',
      });
    }
  });

  group('Horario', () {
    test('valores por defecto: 11:00, 12:30, 12:00 y 13:30', () {
      const h = HorarioReservas.porDefecto;
      expect(h.reservaAbierta(lima(10, 59)), isTrue);
      expect(h.reservaAbierta(lima(11)), isFalse);
      expect(h.liberacionAbierta(lima(12, 29)), isTrue);
      expect(h.liberacionAbierta(lima(12, 30)), isFalse);
      expect(h.toleranciaVencida(lima(13, 29)), isFalse);
      expect(h.toleranciaVencida(lima(13, 30)), isTrue);
      expect(h.minutosParaReclamar(lima(12, 45)), 45);
      expect(HorarioReservas.hhmm(h.tolerancia), '13:30');
    });

    test('no se puede reservar después del corte', () async {
      await expectLater(
        reservar('ana', cuando: lima(11, 5)),
        throwsA(
          isA<ReservaException>().having(
            (e) => e.mensaje,
            'm',
            contains('11:00'),
          ),
        ),
      );
      expect((await menu())['raciones'], 10);
    });

    test('el admin cambia el horario y se valida el orden', () async {
      await servicio.guardarHorario(
        const HorarioReservas(
          corteReserva: 16 * 60,
          corteLiberacion: 17 * 60,
          inicioRecojo: 17 * 60,
          tolerancia: 18 * 60,
        ),
      );
      expect((await servicio.horario()).corteReserva, 16 * 60);
      await reservar('ana', cuando: lima(15)); // ahora sí se puede
      await expectLater(
        servicio.guardarHorario(
          const HorarioReservas(corteReserva: 14 * 60, tolerancia: 13 * 60),
        ),
        throwsA(isA<ReservaException>()),
      );
    });
  });

  group('Comensal', () {
    test('la reserva guarda nombre y DNI para el mostrador', () async {
      final id = await reservar('ana');
      final r = await reserva(id);
      expect(r['nombre'], 'Ana Quispe');
      expect(r['dni'], '70000001');
      expect(r['estado'], EstadoReserva.reservada);
      final mias = await servicio.misReservasDelDia('ana', lima(10)).first;
      expect(mias.single.id, id);
      expect(mias.single.codigo, hasLength(6));
    });

    test('liberar antes de las 12:30 devuelve la ración al stock', () async {
      final id = await reservar('ana');
      expect((await menu())['raciones'], 9);

      await servicio.liberarVoluntaria(
        uid: 'ana',
        reservaId: id,
        ahora: lima(12, 10),
      );

      final m = await menu();
      expect(m['raciones'], 10);
      expect(m['reservadas'], 0);
      expect(m['liberadas'], 1);
      expect(m['ultimaLiberacion'], id);
      final r = await reserva(id);
      expect(r['estado'], EstadoReserva.liberadaVoluntaria);
      expect(r['liberada'], 'voluntaria');
      expect(r['penalizada'], isNull);
      expect(
        (r['historial'] as List).single['a'],
        EstadoReserva.liberadaVoluntaria,
      );
    });

    test(
      'no se libera después de las 12:30 ni la reserva de otra persona',
      () async {
        final id = await reservar('ana');
        await expectLater(
          servicio.liberarVoluntaria(
            uid: 'ana',
            reservaId: id,
            ahora: lima(12, 31),
          ),
          throwsA(isA<ReservaException>()),
        );
        await expectLater(
          servicio.liberarVoluntaria(
            uid: 'luz',
            reservaId: id,
            ahora: lima(12),
          ),
          throwsA(isA<ReservaException>()),
        );
        expect((await menu())['raciones'], 9);
      },
    );

    test('liberar dos veces no suma dos raciones', () async {
      final id = await reservar('ana');
      await servicio.liberarVoluntaria(
        uid: 'ana',
        reservaId: id,
        ahora: lima(12),
      );
      await expectLater(
        servicio.liberarVoluntaria(uid: 'ana', reservaId: id, ahora: lima(12)),
        throwsA(isA<ReservaException>()),
      );
      expect((await menu())['raciones'], 10);
    });
  });

  group('Mostrador', () {
    test('validar por DNI y confirmar la entrega', () async {
      final id = await reservar('ana');
      await servicio.validar(reservaId: id, por: 'cocina1', ahora: lima(12, 5));
      expect((await reserva(id))['estado'], EstadoReserva.validada);

      await servicio.entregar(
        reservaId: id,
        por: 'cocina1',
        ahora: lima(12, 6),
      );

      expect((await reserva(id))['estado'], EstadoReserva.entregada);
      final m = await menu();
      expect(m['reservadas'], 0);
      expect(m['entregadas'], 1);
      expect(m['raciones'], 9); // la ración servida no vuelve al stock
    });

    test(
      'una ración entregada no se puede liberar ni volver a entregar',
      () async {
        final id = await reservar('ana');
        await servicio.entregar(reservaId: id, por: 'cocina1', ahora: lima(12));
        await expectLater(
          servicio.entregar(reservaId: id, por: 'cocina1', ahora: lima(12)),
          throwsA(isA<ReservaException>()),
        );
        await expectLater(
          servicio.liberarVoluntaria(
            uid: 'ana',
            reservaId: id,
            ahora: lima(12),
          ),
          throwsA(isA<ReservaException>()),
        );
      },
    );

    test(
      'tablero en vivo: cocinados, servidos, por recoger y liberados',
      () async {
        final a = await reservar('ana');
        final b = await reservar('luz');
        await reservar('luz');
        await servicio.entregar(reservaId: a, por: 'c', ahora: lima(12));
        await servicio.liberarVoluntaria(
          uid: 'luz',
          reservaId: b,
          ahora: lima(12),
        );

        final reservas = await servicio.reservasDelDiaTodas(lima(12)).first;
        final t = TableroServicio.calcular(
          reservas: reservas,
          disponibles: (await menu())['raciones'] as int,
          preparadas: 10,
        );
        expect(t.preparadas, 10);
        expect(t.servidas, 1);
        expect(t.porRecoger, 1);
        expect(t.liberadas, 1);
        expect(t.disponibles, 8);
      },
    );
  });

  group('Tolerancia y lista de espera', () {
    test('antes de las 13:30 no libera nada', () async {
      await reservar('ana');
      expect(
        await servicio.liberarNoReclamadas(por: 'admin', ahora: lima(13, 29)),
        0,
      );
    });

    test('a las 13:30 libera lo no recogido y cuenta la falta', () async {
      final a = await reservar('ana');
      final b = await reservar('luz');
      await servicio.validar(reservaId: b, por: 'c', ahora: lima(12)); // llegó

      final n = await servicio.liberarNoReclamadas(
        por: 'admin',
        ahora: lima(13, 31),
      );

      expect(n, 1);
      final r = await reserva(a);
      expect(r['estado'], EstadoReserva.liberadaPorTolerancia);
      expect(r['penalizada'], isTrue);
      expect((await reserva(b))['estado'], EstadoReserva.validada);
      expect((await menu())['raciones'], 9);
      expect((await faltas('ana'))['faltas'], [20261002]);
      // Correrlo otra vez (otro teléfono) no libera de nuevo.
      expect(
        await servicio.liberarNoReclamadas(por: 'cocina', ahora: lima(13, 32)),
        0,
      );
      expect((await menu())['raciones'], 9);
    });

    test('la ración liberada se reasigna a una persona en la fila', () async {
      final a = await reservar('ana');
      await servicio.liberarNoReclamadas(por: 'admin', ahora: lima(13, 30));

      final id = await servicio.reasignarAEspera(
        nombre: 'Rosa Mamani',
        dni: '41234567',
        por: 'admin',
        ahora: lima(13, 40),
      );

      expect(id, a);
      final r = await reserva(a);
      expect(r['estado'], EstadoReserva.reasignadaEspera);
      expect(r['asignadaA'], {'nombre': 'Rosa Mamani', 'dni': '41234567'});
      final m = await menu();
      expect(m['raciones'], 9);
      expect(m['reasignadas'], 1);

      final t = TableroServicio.calcular(
        reservas: await servicio.reservasDelDiaTodas(lima(13, 40)).first,
        disponibles: m['raciones'] as int,
      );
      expect(t.porcentajeRescate, 100);
      expect(t.noShow, 1); // Ana no vino, aunque su ración se rescató
    });

    test('sin raciones liberadas no se reasigna', () async {
      await expectLater(
        servicio.reasignarAEspera(
          nombre: 'Rosa',
          por: 'admin',
          ahora: lima(14),
        ),
        throwsA(
          isA<ReservaException>().having(
            (e) => e.mensaje,
            'm',
            contains('liberadas'),
          ),
        ),
      );
    });

    test(
      'si la ración liberada ya se volvió a reservar, no se duplica',
      () async {
        await db.collection(Collections.menues).doc('m1').update({
          'raciones': 1,
        });
        final a = await reservar('ana'); // raciones 0
        await servicio.liberarVoluntaria(
          uid: 'ana',
          reservaId: a,
          ahora: lima(10, 30),
        );
        await reservar('luz', cuando: lima(10, 40)); // la toma otra persona
        await expectLater(
          servicio.reasignarAEspera(
            nombre: 'Rosa',
            por: 'admin',
            ahora: lima(14),
          ),
          throwsA(isA<ReservaException>()),
        );
        expect((await menu())['raciones'], 0);
      },
    );
  });

  group('Faltas y bloqueo', () {
    test('3 faltas en 30 días bloquean 7 días', () {
      final ahora = lima(14, 0, 20);
      var u = <String, dynamic>{};
      for (final dia in [20261005, 20261012, 20261020]) {
        u = {...u, ...ReservaService.faltaRegistrada(u, dia, ahora)};
      }
      expect(u['faltas'], [20261005, 20261012, 20261020]);
      expect(u['bloqueadoHasta'], 20261027);
      final f = ReservaService.faltasDe(u, ahora);
      expect(f.faltas, 3);
      expect(f.bloqueadoHasta, 20261027);
      // Pasado el bloqueo vuelve a poder reservar.
      expect(
        ReservaService.faltasDe(u, lima(10, 0, 28)).bloqueadoHasta,
        isNull,
      );
    });

    test('las faltas de hace más de 30 días no cuentan', () {
      final u = ReservaService.faltaRegistrada(
        {
          'faltas': [20260801, 20260802],
        },
        20261002,
        lima(14),
      );
      expect(u['faltas'], [20261002]);
      expect(u.containsKey('bloqueadoHasta'), isFalse);
    });

    test('un comensal bloqueado no puede reservar', () async {
      await db.collection(Collections.faltasComensal).doc('ana').set({
        'uid': 'ana',
        'faltas': [20260925, 20260928, 20261001],
        'bloqueadoHasta': 20261008,
      });
      await expectLater(
        reservar('ana'),
        throwsA(
          isA<ReservaException>().having(
            (e) => e.mensaje,
            'm',
            contains('09/10'),
          ),
        ),
      );
      expect((await menu())['raciones'], 10);
    });

    test('cierre del día: lo no recogido queda como "no asistió"', () async {
      final a = await reservar('ana'); // nadie la liberó ese día
      final b = await reservar('luz');
      await servicio.liberarNoReclamadas(
        por: 'admin',
        ahora: lima(13, 30),
        forzar: true,
      );
      // b ya se liberó por tolerancia (con falta); a también.
      final c = await servicio.reservar(
        uid: 'ana',
        menuId: 'm1',
        ahora: lima(10, 30),
      );

      final n = await servicio.cerrarDiasAnteriores(
        por: 'admin',
        ahora: lima(9, 0, 3),
      );

      expect(n, 3);
      for (final id in [a, b, c]) {
        expect((await reserva(id))['estado'], EstadoReserva.noShowPenalizado);
      }
      // Una falta por día y persona, sin duplicar.
      expect((await faltas('ana'))['faltas'], [20261002]);
      expect((await faltas('luz'))['faltas'], [20261002]);
    });
  });

  group('Procesador automático', () {
    test(
      'libera solo después de la tolerancia y cierra días una vez',
      () async {
        await reservar('ana');
        var ahora = lima(13);
        final p = ProcesadorReservas(
          servicio,
          uid: () => 'cocina1',
          reloj: () => ahora,
        );
        expect(await p.revisar(), 0);
        ahora = lima(13, 31);
        expect(await p.revisar(), 1);
        expect((await menu())['raciones'], 10);
      },
    );

    test('sin sesión no hace nada', () async {
      await reservar('ana');
      final p = ProcesadorReservas(
        servicio,
        uid: () => null,
        reloj: () => lima(14),
      );
      expect(await p.revisar(), 0);
    });
  });
}
