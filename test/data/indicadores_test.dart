import 'package:flutter_test/flutter_test.dart';
import 'package:alimentaperu_app/data/algorithm/detector_quiebres.dart';
import 'package:alimentaperu_app/data/algorithm/indicadores_investigacion.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';
import 'package:alimentaperu_app/data/models/conteo_model.dart';
import 'package:alimentaperu_app/data/models/encuesta_tam.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/models/salida_model.dart';
import 'package:alimentaperu_app/data/reportes/reporte_pdf.dart';
import 'package:alimentaperu_app/data/services/actividad_service.dart';

void main() {
  final desde = DateTime(2026, 7, 1);
  final hasta = DateTime(2026, 10, 1);
  final ahora = DateTime(2026, 10, 2);

  AlertaModel critica(String id, DateTime cuando, double horas) => AlertaModel(
    id: id,
    producto: 'Arroz',
    unidad: 'kg',
    stockActual: 1,
    consumoDiario: 1,
    dra: 1,
    nivel: 'critico',
    criticaDesde: cuando,
    horasAlDispararCritica: horas,
  );

  IndicadoresInvestigacion calcular({
    List<RegistroSync> ops = const [],
    List<ConteoModel> conteos = const [],
    List<QuiebreModel> quiebres = const [],
    List<AlertaModel> alertas = const [],
    List<SalidaModel> salidas = const [],
    List<LoteModel> lotes = const [],
    List<EncuestaTam> encuestas = const [],
    List<DiaActivo> actividad = const [],
    List<PrediccionGuardada> predicciones = const [],
    Map<String, double> real = const {},
  }) => CalculadoraIndicadores.calcular(
    desde: desde,
    hasta: hasta,
    ahora: ahora,
    syncOps: ops,
    conteos: conteos,
    quiebres: quiebres,
    alertas: alertas,
    salidas: salidas,
    lotes: lotes,
    encuestas: encuestas,
    actividad: actividad,
    predicciones: predicciones,
    consumoRealPorDia: real,
  );

  test('RMSE, MAE y R²', () {
    final m = MetricaRegresion.calcular([1, 2, 3, 4], [1, 2, 3, 6]);
    expect(m.rmse, closeTo(1, 1e-12)); // √(4/4)
    expect(m.mae, closeTo(0.5, 1e-12));
    expect(m.r2, closeTo(1 - 4 / 5, 1e-12));
    expect(MetricaRegresion.calcular([2, 2], [1, 3]).r2, isNull);
  });

  test('% de transacciones sincronizadas y latencia', () {
    final t = DateTime(2026, 8, 1, 10);
    final r = calcular(
      ops: [
        RegistroSync('aplicada', t, t.add(const Duration(minutes: 10))),
        RegistroSync('descartada_lww', t, t.add(const Duration(minutes: 30))),
        RegistroSync('aplicada_con_faltante', t, t),
        RegistroSync('rechazada', t, t),
        RegistroSync('aplicada', DateTime(2026, 11, 1), null), // fuera
      ],
    );
    expect(r.operacionesTotal, 4);
    expect(r.pctSincronizadas, 75);
    expect(r.latenciaSyncMinutos, closeTo(40 / 3, 1e-9));
  });

  test('% alertas críticas con ≥ 48 h y quiebres anticipados', () {
    final r = calcular(
      alertas: [
        critica('a', DateTime(2026, 8, 1), 80),
        critica('b', DateTime(2026, 8, 5), 30),
        critica('c', DateTime(2026, 6, 1), 80), // fuera del periodo
      ],
      quiebres: [
        QuiebreModel(
          id: 'q1',
          producto: 'Arroz',
          unidad: 'kg',
          inicio: DateTime(2026, 8, 4),
          fin: DateTime(2026, 8, 7),
          horasAnticipacion: 72,
        ),
        QuiebreModel(
          id: 'q2',
          producto: 'Papa',
          unidad: 'kg',
          inicio: DateTime(2026, 9, 20),
          fin: DateTime(2026, 9, 21),
        ),
      ],
    );
    expect(r.pctAlertas48h, 50);
    expect(r.quiebres, 2);
    expect(r.pctQuiebresAnticipados, 50);
    expect(r.quiebresMas48h, 1); // q1 duró 72 h
    expect(r.quiebresPorTrimestre, {'2026-T3': 2});
  });

  test('error de inventario: promedio de |físico − digital| / físico', () {
    ConteoModel c(double f, double d) => ConteoModel(
      id: '$f',
      producto: 'Arroz',
      unidad: 'kg',
      fisico: f,
      digital: d,
      fecha: DateTime(2026, 8, 1),
    );
    final r = calcular(conteos: [c(10, 9), c(20, 20), c(0, 0)]);
    expect(r.errorInventarioPct, closeTo(10 / 3, 1e-9));
  });

  test('merma por caducidad en kg por mes', () {
    SalidaModel s(double kg, DateTime f, {String? causa, String motivo = ''}) =>
        SalidaModel(
          id: '$kg$f',
          producto: 'Arroz',
          cantidad: kg,
          unidad: 'kg',
          tipo: 'MERMA',
          motivo: motivo,
          causa: causa,
          fecha: f,
        );
    final r = calcular(
      salidas: [
        s(3, DateTime(2026, 8, 3), causa: 'VENCIMIENTO'),
        s(2, DateTime(2026, 9, 3), motivo: 'Producto vencido'), // antiguo
        s(9, DateTime(2026, 9, 4), causa: 'DETERIORO'),
      ],
      lotes: [
        LoteModel(
          id: 'l',
          nombre: 'Papa',
          categoria: 'Verduras',
          cantidad: 4,
          unidad: 'kg',
          fechaVencimiento: DateTime(2026, 9, 10),
        ),
      ],
    );
    expect(r.mermaCaducidadKg, 5);
    expect(r.mermaKgPorMes, {'2026-08': 3, '2026-09': 2});
    expect(r.vencidoSinRegistrarKg, 4);
  });

  test('TAM por constructo y usuarios recurrentes', () {
    final r = calcular(
      encuestas: [
        EncuestaTam(
          id: 'e1',
          uid: 'u1',
          rol: 'cocina',
          periodo: '2026-09',
          respuestas: {for (final p in Tam.preguntas) p.id: 4},
        ),
        EncuestaTam(
          id: 'e2',
          uid: 'u2',
          rol: 'admin',
          periodo: '2026-09',
          respuestas: {for (final p in Tam.preguntas) p.id: 5},
        ),
      ],
      actividad: const [
        DiaActivo('u1', 'cocina', 20260803), // lunes
        DiaActivo('u1', 'cocina', 20260805), // misma semana
        DiaActivo('u1', 'cocina', 20260812), // otra semana → recurrente
        DiaActivo('u2', 'admin', 20260803),
      ],
    );
    expect(r.tamGeneral, 4.5);
    expect(r.tamPorConstructo[Tam.utilidad], 4.5);
    expect(r.usuariosActivos, 2);
    expect(r.pctRecurrentes, 50);
  });

  test('error del modelo en producción por método', () {
    final r = calcular(
      predicciones: [
        PrediccionGuardada(
          'Arroz',
          'kg',
          DateTime(2026, 8, 1),
          10,
          'random_forest',
        ),
        PrediccionGuardada(
          'Arroz',
          'kg',
          DateTime(2026, 8, 2),
          12,
          'random_forest',
        ),
      ],
      real: {'20260801|Arroz|kg': 10, '20260802|Arroz|kg': 10},
    );
    final m = r.metricasProduccion['random_forest']!;
    expect(m.n, 2);
    expect(m.rmse, closeTo(1.4142, 1e-4));
  });

  test('el RMSE de un modelo piloto se marca como datos simulados', () {
    final r = CalculadoraIndicadores.calcular(
      desde: desde,
      hasta: hasta,
      ahora: ahora,
      syncOps: const [],
      conteos: const [],
      quiebres: const [],
      alertas: const [],
      salidas: const [],
      lotes: const [],
      encuestas: const [],
      actividad: const [],
      predicciones: const [],
      consumoRealPorDia: const {},
      metricasEntrenamiento: const {
        'rmse': 1.6,
        'r2': 0.82,
        'fraccion_simulada': 1,
      },
    );
    final fila = ReportePdf.filasIndicadores(r)[2];
    expect(fila[3], contains('100 % datos simulados'));
  });

  test('filas de la matriz para pantalla y PDF', () {
    final filas = ReportePdf.filasIndicadores(calcular());
    expect(filas, hasLength(11));
    expect(filas.first, [
      'VI · Arquitectura offline-first',
      'Módulo offline funcional',
      '—',
      'Sí',
    ]);
  });
}
