import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/algorithm/maquina_alertas.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';
import 'package:alimentaperu_app/data/services/notificacion_service.dart';
import '../helpers/entorno_local.dart';

class NotificadorFalso implements NotificadorAlertas {
  final avisos = <(String, EventoAlerta)>[];
  @override
  Future<void> mostrar(AlertaModel a, EventoAlerta e) async =>
      avisos.add((a.id, e));
}

void main() {
  var ahora = DateTime(2026, 10, 2, 15);
  late EntornoLocal e;
  late NotificadorFalso notificador;

  setUp(() async {
    ahora = DateTime(2026, 10, 2, 15);
    notificador = NotificadorFalso();
    e = await EntornoLocal.crear(ahora: () => ahora, notificador: notificador);
  });
  tearDown(() => e.cerrar());

  /// 14 días de menús con 10 kg de arroz al mediodía (incluido hoy).
  Future<void> historial() async {
    for (var d = 13; d >= 0; d--) {
      await e.db.collection(Collections.menues).add({
        'plato': 'Arroz',
        'fecha': Timestamp.fromDate(
          DateTime(ahora.year, ahora.month, ahora.day - d, 12),
        ),
        'insumos': [
          {'producto': 'Arroz', 'cantidad': 10, 'unidad': 'kg'},
        ],
      });
    }
  }

  test('sin conexión dispara la alerta crítica y avisa una sola vez', () async {
    await historial();
    await e.crearLoteRemoto('Arroz', 25, null); // 2,5 días
    await e.sincronizar();

    final r1 = await e.servicios.motor.evaluar();
    final r2 = await e.servicios.motor.evaluar();

    expect(r1.alertasAbiertas.single.nivel, 'critico');
    expect(r1.alertasAbiertas.single.horasAlDispararCritica, greaterThan(0));
    expect(r2.decisiones.where((d) => d.notificar), isEmpty);
    expect(notificador.avisos, hasLength(1));
    expect(notificador.avisos.single.$2, EventoAlerta.disparo);

    // La alerta queda en la cola y llega a la nube al sincronizar.
    await e.sincronizar();
    final remota = await e.db.collection(Collections.alertasPrediccion).get();
    expect(remota.docs.single['estado'], EstadoAlerta.activa);
  });

  test('guarda la predicción de mañana para medir el error real', () async {
    await historial();
    await e.crearLoteRemoto('Arroz', 300, null);
    await e.sincronizar();

    await e.servicios.motor.evaluar();
    await e.servicios.motor.evaluar();

    final p = await e.servicios.almacen.todos(Collections.prediccionesConsumo);
    expect(p, hasLength(1));
    expect(p.single.id, '20261003_Arroz_kg');
    expect(p.single.data['predicho'], closeTo(10, 1e-9));
  });

  test('registra el quiebre con la anticipación de la alerta previa', () async {
    await historial();
    await e.crearLoteRemoto('Arroz', 25, null);
    await e.sincronizar();
    await e.servicios.motor.evaluar(); // alerta crítica

    // Tres días después se agota con un menú.
    ahora = ahora.add(const Duration(days: 3));
    await e.inventario.registrarMenuConFifo(
      insumos: [
        {'producto': 'Arroz', 'cantidad': 25, 'unidad': 'kg'},
      ],
      plato: 'Arroz',
      cocinera: 'Rosa',
      raciones: 40,
      fechaMenu: ahora.subtract(const Duration(hours: 1)),
    );
    final r = await e.servicios.motor.evaluar();

    final q = r.quiebres.single;
    expect(q.alertaId, isNotNull);
    expect(q.horasAnticipacion, greaterThanOrEqualTo(48));
    expect(q.conAlerta48h, isTrue);
  });

  test('reconocer cambia el estado sin volver a notificar', () async {
    await historial();
    await e.crearLoteRemoto('Arroz', 25, null);
    await e.sincronizar();
    final r = await e.servicios.motor.evaluar();

    await e.servicios.motor.reconocer(r.alertasAbiertas.single, 'admin1');
    final r2 = await e.servicios.motor.evaluar();

    expect(r2.alertasAbiertas.single.estado, EstadoAlerta.reconocida);
    expect(notificador.avisos, hasLength(1));
  });
}
