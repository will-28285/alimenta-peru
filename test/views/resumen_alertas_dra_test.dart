import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/algorithm/proyeccion_dra.dart';
import 'package:alimentaperu_app/data/services/motor_alertas.dart';
import 'package:alimentaperu_app/viewmodels/prediccion_dra_viewmodel.dart';
import 'package:alimentaperu_app/views/widgets/resumen_alertas_dra.dart';

class MockMotor extends Mock implements MotorAlertas {}

void main() {
  final ahora = DateTime(2026, 10, 2, 12);

  ProyeccionDra proyeccion(String producto, double? dias) => ProyeccionDra(
    producto: producto,
    unidad: 'kg',
    stockActual: 20,
    consumoDiario: dias == null ? 0 : 10,
    desviacion: 0,
    draEfectivo: dias,
    perdidaPorVencimiento: 0,
    umbralHoras: 73,
    margenHoras: 0,
    metodo: 'ewma',
    calculadoEn: ahora,
  );

  /// Panel mínimo con el aviso y la ruta de alertas.
  Future<void> abrirPanel(
    WidgetTester tester,
    List<ProyeccionDra> proyecciones,
  ) async {
    final motor = MockMotor();
    when(() => motor.ultimo).thenReturn(null);
    when(() => motor.resultados).thenAnswer((_) => const Stream.empty());
    when(() => motor.evaluar()).thenAnswer(
      (_) async => ResultadoEvaluacion(
        proyecciones: proyecciones,
        alertasAbiertas: const [],
        decisiones: const [],
        quiebres: const [],
        calculadoEn: ahora,
      ),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<PrediccionDraViewModel>(
        create: (_) => PrediccionDraViewModel(motor),
        child: MaterialApp(
          routes: {
            '/prediccion_dra': (_) =>
                const Scaffold(body: Text('Pantalla de alertas')),
          },
          home: const Scaffold(body: ResumenAlertasDra()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('al abrir el panel calcula el DRA y muestra el insumo crítico', (
    tester,
  ) async {
    await abrirPanel(tester, [proyeccion('Arroz', 2)]);

    expect(find.text('Alertas de desabastecimiento'), findsOneWidget);
    expect(find.text('1 insumo en riesgo crítico'), findsOneWidget);

    await tester.tap(find.byType(ResumenAlertasDra));
    await tester.pumpAndSettle();
    expect(find.text('Pantalla de alertas'), findsOneWidget);
  });

  testWidgets('sin insumos en riesgo no muestra el aviso', (tester) async {
    await abrirPanel(tester, [proyeccion('Sal', null)]);

    expect(find.text('Alertas de desabastecimiento'), findsNothing);
  });
}
