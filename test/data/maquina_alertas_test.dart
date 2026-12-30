import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/algorithm/detector_quiebres.dart';
import 'package:alimentaperu_app/data/algorithm/maquina_alertas.dart';
import 'package:alimentaperu_app/data/algorithm/proyeccion_dra.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';

/// Proyección con [horas] restantes y umbral de 73 h.
ProyeccionDra p(double? horas, {double stock = 20}) => ProyeccionDra(
  producto: 'Arroz',
  unidad: 'kg',
  stockActual: stock,
  consumoDiario: 10,
  desviacion: 0,
  draEfectivo: horas == null ? null : horas / 24,
  perdidaPorVencimiento: 0,
  umbralHoras: 73,
  margenHoras: 0,
  metodo: 'ewma',
  calculadoEn: DateTime(2026, 10, 2),
);

void main() {
  final t0 = DateTime(2026, 10, 2, 9);

  group('MaquinaAlertas', () {
    test('sin riesgo no abre alerta', () {
      expect(MaquinaAlertas.evaluar(null, p(500), t0), isNull);
    });

    test('dispara crítica con id del día y horas al disparo', () {
      final d = MaquinaAlertas.evaluar(null, p(60), t0)!;
      expect(d.evento, EventoAlerta.disparo);
      expect(d.notificar, isTrue);
      expect(d.alerta.id, 'Arroz_kg_20261002');
      expect(d.alerta.nivel, 'critico');
      expect(d.alerta.criticaDesde, t0);
      expect(d.alerta.horasAlDispararCritica, 60);
    });

    test('media que pasa a crítica: escala y vuelve a avisar', () {
      final media = MaquinaAlertas.evaluar(null, p(120), t0)!.alerta;
      expect(media.nivel, 'medio');
      final reconocida = media.copyWith(estado: EstadoAlerta.reconocida);
      final d = MaquinaAlertas.evaluar(reconocida, p(70), t0)!;
      expect(d.evento, EventoAlerta.escalamiento);
      expect(d.alerta.estado, EstadoAlerta.activa);
      expect(d.alerta.horasAlDispararCritica, 70);
    });

    test('histéresis: oscilar cerca del umbral no cierra ni reabre', () {
      final a = MaquinaAlertas.evaluar(null, p(70), t0)!.alerta;
      // 80 h: sobre el umbral pero dentro de la histéresis (73 + 24).
      expect(MaquinaAlertas.evaluar(a, p(74), t0), isNull);
      final d = MaquinaAlertas.evaluar(a, p(80), t0)!;
      expect(d.alerta.nivel, 'critico');
      expect(d.evento, EventoAlerta.actualizacion);
    });

    test('se resuelve al superar 7 días + 24 h', () {
      final a = MaquinaAlertas.evaluar(null, p(70), t0)!.alerta;
      expect(
        MaquinaAlertas.evaluar(a, p(7 * 24 + 10), t0)?.evento,
        isNot(EventoAlerta.resolucion),
      );
      final d = MaquinaAlertas.evaluar(a, p(7 * 24 + 30), t0)!;
      expect(d.evento, EventoAlerta.resolucion);
      expect(d.alerta.estado, EstadoAlerta.resuelta);
      expect(d.alerta.resueltaEn, t0);
    });
  });

  group('DetectorQuiebres', () {
    final alerta = AlertaModel(
      id: 'a1',
      producto: 'Arroz',
      unidad: 'kg',
      stockActual: 10,
      consumoDiario: 10,
      dra: 3,
      nivel: 'critico',
      criticaDesde: t0,
    );

    test('abre el quiebre y mide la anticipación de la alerta', () {
      final menu = t0.add(const Duration(hours: 80));
      final r = DetectorQuiebres.evaluar(
        stockPorClave: {'Arroz|kg': 0},
        ultimoConsumo: {'Arroz|kg': menu},
        abiertos: const [],
        alertas: [alerta],
        ahora: menu.add(const Duration(hours: 1)),
        ultimaEvaluacion: menu.subtract(const Duration(hours: 1)),
      ).single;
      expect(r.inicio, menu);
      expect(r.alertaId, 'a1');
      expect(r.horasAnticipacion, 80);
      expect(r.conAlerta48h, isTrue);
    });

    test('sin alerta previa: no cuenta como anticipado', () {
      final r = DetectorQuiebres.evaluar(
        stockPorClave: {'Arroz|kg': 0},
        ultimoConsumo: {'Arroz|kg': t0},
        abiertos: const [],
        alertas: const [],
        ahora: t0,
      ).single;
      expect(r.conAlerta48h, isFalse);
    });

    test('se cierra al volver a tener stock', () {
      final abierto = QuiebreModel(
        id: 'q1',
        producto: 'Arroz',
        unidad: 'kg',
        inicio: t0,
      );
      final fin = t0.add(const Duration(hours: 50));
      final r = DetectorQuiebres.evaluar(
        stockPorClave: {'Arroz|kg': 25},
        ultimoConsumo: {'Arroz|kg': t0},
        abiertos: [abierto],
        alertas: const [],
        ahora: fin,
      ).single;
      expect(r.fin, fin);
      expect(r.duracionHoras(fin), 50);
    });

    test('un insumo sin consumo reciente no es quiebre', () {
      expect(
        DetectorQuiebres.evaluar(
          stockPorClave: const {},
          ultimoConsumo: {'Arroz|kg': t0.subtract(const Duration(days: 40))},
          abiertos: const [],
          alertas: const [],
          ahora: t0,
        ),
        isEmpty,
      );
    });
  });
}
