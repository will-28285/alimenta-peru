import 'dart:io';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';
import 'package:alimentaperu_app/data/models/donacion_model.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/reportes/reporte_pdf.dart';
import 'package:alimentaperu_app/data/services/donacion_service.dart';
import 'package:alimentaperu_app/viewmodels/reportes_viewmodel.dart';
import '../helpers/entorno_local.dart';

Future<(pw.Font, pw.Font)> fuentesDeDisco() async {
  pw.Font f(String a) => pw.Font.ttf(
    ByteData.sublistView(File('assets/google_fonts/$a').readAsBytesSync()),
  );
  return (
    f('AtkinsonHyperlegible-Regular.ttf'),
    f('AtkinsonHyperlegible-Bold.ttf'),
  );
}

bool esPdf(Uint8List b) =>
    b.length > 1000 && String.fromCharCodes(b.sublist(0, 5)) == '%PDF-';

void main() {
  final hoy = DateTime(2026, 10, 2);

  LoteModel lote(
    String nombre,
    double c,
    int? dias, {
    String estado = LoteModel.estadoDisponible,
    String procedencia = '',
  }) => LoteModel(
    id: '$nombre$dias',
    nombre: nombre,
    categoria: 'X',
    cantidad: c,
    unidad: 'kg',
    fechaVencimiento: dias == null ? null : hoy.add(Duration(days: dias)),
    estado: estado,
    procedencia: procedencia,
  );

  group('Filas de los reportes', () {
    test('existencias: solo disponibles, ordenadas y con semáforo', () {
      final filas = ReportePdf.filasExistencias([
        lote('Lenteja', 8, 40, procedencia: 'Parroquia'),
        lote('Arroz', 40, 60),
        lote('Arroz', 25, 10),
        lote('Arroz', 0, 5, estado: LoteModel.estadoAgotado),
        lote('Sal', 1, null),
      ], hoy);

      expect(filas.map((f) => f[0]), ['Arroz', 'Arroz', 'Lenteja', 'Sal']);
      expect(filas[0], ['Arroz', '25 kg', '12/10/2026', 'ROJO · 10 días', '—']);
      expect(filas[2][3], 'VERDE · 40 días');
      expect(filas[2][4], 'Parroquia');
      expect(filas[3][3], 'Sin fecha');
    });

    test('existencias: totales por insumo', () {
      expect(
        ReportePdf.totalesExistencias([
          lote('Arroz', 40, 60),
          lote('Arroz', 25.5, 10),
          lote('Sal', 1, null),
        ]),
        ['Arroz: 65,5 kg', 'Sal: 1 kg'],
      );
    });

    test('donaciones y alertas', () {
      final d = ReportePdf.filasDonaciones([
        DonacionModel(
          id: '1',
          producto: 'Arroz',
          cantidad: 5,
          unidad: 'kg',
          estado: 'Pendiente',
          fechaRegistro: hoy,
        ),
      ]);
      expect(d.single, ['02/10/2026', 'Arroz', '5 kg', '—', 'Pendiente']);

      final a = ReportePdf.filasAlertas([
        AlertaModel(
          producto: 'Arroz',
          unidad: 'kg',
          stockActual: 30,
          consumoDiario: 12,
          dra: 2.5,
          nivel: 'critico',
          fecha: hoy,
        ),
        const AlertaModel(
          producto: 'Sal',
          unidad: 'kg',
          stockActual: 0,
          consumoDiario: 0,
          dra: null,
          nivel: 'medio',
        ),
      ]);
      expect(a.first, [
        '02/10/2026',
        'Arroz',
        '30 kg',
        '12 kg',
        '2,5',
        'Crítico',
      ]);
      expect(a.last[4], '—');
      expect(a.last[5], 'Medio');
    });
  });

  group('Documentos PDF', () {
    late ReportePdf pdf;
    setUp(() async {
      final (n, b) = await fuentesDeDisco();
      pdf = ReportePdf(normal: n, negrita: b, ahora: hoy);
    });

    test('se generan con y sin datos', () async {
      expect(esPdf(await pdf.existencias([lote('Arroz', 4, 3)])), isTrue);
      expect(esPdf(await pdf.existencias([])), isTrue);
      expect(
        esPdf(await pdf.donaciones([], hoy, hoy.add(const Duration(days: 1)))),
        isTrue,
      );
      expect(
        esPdf(await pdf.alertas([], hoy, hoy.add(const Duration(days: 1)))),
        isTrue,
      );
    });

    test('muchas filas pasan a varias páginas sin error', () async {
      final lotes = [for (var i = 0; i < 300; i++) lote('Insumo $i', 1, i)];
      final bytes = await pdf.existencias(lotes);
      expect(esPdf(bytes), isTrue);
    });
  });

  group('ReportesViewModel', () {
    late FakeFirebaseFirestore db;
    late EntornoLocal e;
    late ReportesViewModel vm;

    tearDown(() => e.cerrar());

    setUp(() async {
      db = FakeFirebaseFirestore();
      e = await EntornoLocal.crear(db: db);
      vm = ReportesViewModel(
        e.inventario,
        DonacionService(firestore: db),
        e.servicios.alertas,
        fuentes: fuentesDeDisco,
        reloj: () => DateTime(2026, 10, 2, 15),
      );
      await db.collection(Collections.donaciones).add({
        'producto': 'Arroz',
        'cantidad': 5,
        'unidad': 'kg',
        'estado': 'Pendiente',
        'fecha_registro': Timestamp.fromDate(DateTime(2026, 9, 20)),
      });
    });

    test('rango por defecto: últimos 30 días incluido hoy', () {
      final r = vm.rangoPorDefecto();
      expect(r.start, DateTime(2026, 9, 3));
      expect(r.end, DateTime(2026, 10, 2));
    });

    test('genera los tres reportes con nombre de archivo', () async {
      for (final tipo in TipoReporte.values) {
        final archivo = await vm.generar(tipo);
        expect(archivo, isNotNull, reason: tipo.name);
        expect(archivo!.nombre, '${tipo.name}_2026-10-02.pdf');
        expect(esPdf(archivo.bytes), isTrue);
      }
      expect(vm.generando, isFalse);
    });

    test('la consulta de donaciones respeta el rango', () async {
      final servicio = DonacionService(firestore: db);
      expect(
        await servicio.donacionesEntre(
          DateTime(2026, 9, 1),
          DateTime(2026, 10, 1),
        ),
        hasLength(1),
      );
      expect(
        await servicio.donacionesEntre(
          DateTime(2026, 9, 21),
          DateTime(2026, 10, 1),
        ),
        isEmpty,
      );
    });

    test('si falla, informa el error', () async {
      final conError = ReportesViewModel(
        e.inventario,
        DonacionService(firestore: db),
        e.servicios.alertas,
        fuentes: () => Future.error(Exception('sin fuentes')),
      );

      final r = await conError.generar(
        TipoReporte.alertas,
        rango: DateTimeRange(start: DateTime(2026), end: DateTime(2026, 2)),
      );

      expect(r, isNull);
      expect(conError.error, isNotNull);
      expect(conError.generando, isFalse);
    });
  });
}
