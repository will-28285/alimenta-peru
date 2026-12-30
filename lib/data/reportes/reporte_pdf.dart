import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:alimentaperu_app/data/formato.dart';
import 'package:alimentaperu_app/data/algorithm/indicadores_investigacion.dart';
import 'package:alimentaperu_app/data/algorithm/semaforo_vencimiento.dart';
import 'package:alimentaperu_app/data/models/encuesta_tam.dart';
import 'package:alimentaperu_app/data/models/alerta_model.dart';
import 'package:alimentaperu_app/data/models/donacion_model.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';

/// Reportes en PDF (RF-07): existencias, donaciones e historial de alertas.
/// Las filas se arman con funciones puras; el dibujo usa el paquete `pdf`.
class ReportePdf {
  ReportePdf({required this.normal, required this.negrita, DateTime? ahora})
    : _ahora = ahora ?? DateTime.now();

  final pw.Font normal;
  final pw.Font negrita;
  final DateTime _ahora;

  static final _fecha = DateFormat('dd/MM/yyyy');
  static const _comedor = 'Comedor Villa El Salvador';

  // ── Filas (puras) ─────────────────────────────────────────────

  static const columnasExistencias = [
    'Insumo',
    'Cantidad',
    'Vence',
    'Estado',
    'Procedencia',
  ];

  static List<List<String>> filasExistencias(
    List<LoteModel> lotes,
    DateTime hoy,
  ) {
    final disponibles = lotes.where((l) => l.disponible).toList()
      ..sort((a, b) {
        final porNombre = a.nombre.compareTo(b.nombre);
        if (porNombre != 0) return porNombre;
        final fa = a.fechaVencimiento, fb = b.fechaVencimiento;
        if (fa == null) return fb == null ? 0 : 1;
        if (fb == null) return -1;
        return fa.compareTo(fb);
      });
    return [
      for (final l in disponibles)
        [
          l.nombre,
          '${_num(l.cantidad)} ${l.unidad}',
          l.fechaVencimiento == null ? '—' : _fecha.format(l.fechaVencimiento!),
          _estadoVencimiento(l, hoy),
          l.procedencia.isEmpty ? '—' : l.procedencia,
        ],
    ];
  }

  /// Total por insumo y unidad, p. ej. "Arroz: 65 kg".
  static List<String> totalesExistencias(List<LoteModel> lotes) {
    final totales = <String, double>{};
    for (final l in lotes.where((l) => l.disponible)) {
      final k = '${l.nombre}|${l.unidad}';
      totales[k] = (totales[k] ?? 0) + l.cantidad;
    }
    final claves = totales.keys.toList()..sort();
    return [
      for (final k in claves)
        '${k.split('|')[0]}: ${_num(totales[k]!)} ${k.split('|')[1]}',
    ];
  }

  static const columnasDonaciones = [
    'Fecha',
    'Insumo',
    'Cantidad',
    'Procedencia',
    'Estado',
  ];

  static List<List<String>> filasDonaciones(List<DonacionModel> donaciones) => [
    for (final d in donaciones)
      [
        d.fechaRegistro == null ? '—' : _fecha.format(d.fechaRegistro!),
        d.producto,
        '${_num(d.cantidad)} ${d.unidad}',
        d.procedencia.isEmpty ? '—' : d.procedencia,
        d.estado,
      ],
  ];

  static const columnasAlertas = [
    'Fecha',
    'Insumo',
    'Stock',
    'Consumo/día',
    'DRA (días)',
    'Riesgo',
  ];

  static List<List<String>> filasAlertas(List<AlertaModel> alertas) => [
    for (final a in alertas)
      [
        a.fecha == null ? '—' : _fecha.format(a.fecha!),
        a.producto,
        '${_num(a.stockActual)} ${a.unidad}',
        '${_num(a.consumoDiario)} ${a.unidad}',
        a.dra == null ? '—' : _num(a.dra!),
        switch (a.nivel) {
          'critico' => 'Crítico',
          'medio' => 'Medio',
          _ => a.nivel,
        },
      ],
  ];

  static const columnasIndicadores = [
    'Dimensión',
    'Indicador',
    'Preprueba',
    'Posprueba',
  ];

  static String _pct(double? v) =>
      v == null ? '—' : '${v.toStringAsFixed(1).replaceAll('.', ',')} %';
  static String _dec(num? v, [int d = 2]) =>
      v == null ? '—' : v.toStringAsFixed(d).replaceAll('.', ',');

  /// Filas de la matriz de operacionalización. Las usa también la pantalla.
  static List<List<String>> filasIndicadores(
    IndicadoresInvestigacion post, {
    IndicadoresInvestigacion? pre,
  }) {
    List<String> fila(
      String dim,
      String ind,
      String Function(IndicadoresInvestigacion r) valor,
    ) => [dim, ind, pre == null ? '—' : valor(pre), valor(post)];

    String metrica(IndicadoresInvestigacion r, String que) {
      final m = r.metricasProduccion['random_forest'];
      final v = que == 'rmse' ? m?.rmse : m?.r2;
      final e = r.metricasEntrenamiento[que];
      final sim = r.metricasEntrenamiento['fraccion_simulada'] ?? 0;
      final piloto = sim > 0
          ? '; prueba piloto, ${(sim * 100).round()} % datos simulados'
          : '';
      return '${_dec(v)} (prueba: ${_dec(e)}$piloto; n=${m?.n ?? 0})';
    }

    String trimestres(IndicadoresInvestigacion r) {
      if (r.quiebresPorTrimestre.isEmpty) return '${r.quiebres}';
      final t = r.quiebresPorTrimestre.entries
          .map((e) => '${e.key}: ${e.value}')
          .join(', ');
      return '${r.quiebres} ($t; > 48 h: ${r.quiebresMas48h})';
    }

    String merma(IndicadoresInvestigacion r) {
      final meses = r.mermaKgPorMes.length;
      final porMes = meses == 0 ? 0.0 : r.mermaCaducidadKg / meses;
      return '${_dec(r.mermaCaducidadKg, 1)} kg '
          '(${_dec(porMes, 1)} kg/mes; vencido sin registrar: '
          '${_dec(r.vencidoSinRegistrarKg, 1)} kg)';
    }

    String tam(IndicadoresInvestigacion r) {
      if (r.encuestas == 0) return '—';
      final partes = [
        for (final c in Tam.constructos.keys)
          '$c ${_dec(r.tamPorConstructo[c])}',
      ].join(' · ');
      return '${_dec(r.tamGeneral)} ($partes; n=${r.encuestas})';
    }

    return [
      fila(
        'VI · Arquitectura offline-first',
        'Módulo offline funcional',
        (r) => identical(r, pre) ? '—' : (r.moduloOffline ? 'Sí' : 'No'),
      ),
      fila(
        'VI · Arquitectura offline-first',
        'Transacciones sincronizadas correctamente',
        (r) =>
            '${_pct(r.pctSincronizadas)} '
            '(${r.operacionesCorrectas}/${r.operacionesTotal}; '
            'latencia ${_dec(r.latenciaSyncMinutos, 1)} min)',
      ),
      fila(
        'VI · Módulo predictivo',
        'RMSE del consumo diario',
        (r) => metrica(r, 'rmse'),
      ),
      fila(
        'VI · Módulo predictivo',
        'R² del consumo diario',
        (r) => metrica(r, 'r2'),
      ),
      fila(
        'VI · Módulo predictivo',
        'Alertas críticas con ≥ 48 h',
        (r) =>
            '${_pct(r.pctAlertas48h)} '
            '(${r.alertasCriticas48h}/${r.alertasCriticas})',
      ),
      fila(
        'VI · Módulo predictivo',
        'Quiebres anticipados ≥ 48 h',
        (r) =>
            '${_pct(r.pctQuiebresAnticipados)} '
            '(${r.quiebresConAlerta48h}/${r.quiebres})',
      ),
      fila(
        'VD · Exactitud del inventario',
        'Error físico vs. digital',
        (r) => '${_pct(r.errorInventarioPct)} (${r.conteos} conteos)',
      ),
      fila(
        'VD · Desabastecimiento crítico',
        'Quiebres de stock por trimestre',
        trimestres,
      ),
      fila('VD · Merma por caducidad', 'Kg vencidos o descartados', merma),
      fila('VD · Adopción tecnológica', 'Puntuación TAM (1–5)', tam),
      fila(
        'VD · Adopción tecnológica',
        'Usuarios activos recurrentes',
        (r) =>
            '${_pct(r.pctRecurrentes)} '
            '(${r.usuariosRecurrentes}/${r.usuariosActivos})',
      ),
    ];
  }

  // ── Documentos ────────────────────────────────────────────────

  Future<Uint8List> indicadores(
    IndicadoresInvestigacion post, {
    IndicadoresInvestigacion? pre,
  }) {
    final sub = pre == null
        ? 'Posprueba: ${_rango(post.desde, post.hasta)}'
        : 'Preprueba: ${_rango(pre.desde, pre.hasta)} · '
              'Posprueba: ${_rango(post.desde, post.hasta)}';
    return _documento(
      titulo: 'Indicadores de la investigación',
      subtitulo: sub,
      columnas: columnasIndicadores,
      filas: filasIndicadores(post, pre: pre),
      vacio: 'Sin datos.',
    );
  }

  Future<Uint8List> existencias(List<LoteModel> lotes) {
    final hoy = DateTime(_ahora.year, _ahora.month, _ahora.day);
    final totales = totalesExistencias(lotes);
    return _documento(
      titulo: 'Reporte de existencias',
      subtitulo: 'Stock disponible al ${_fecha.format(_ahora)}',
      columnas: columnasExistencias,
      filas: filasExistencias(lotes, hoy),
      vacio: 'No hay existencias disponibles.',
      extra: totales.isEmpty
          ? null
          : pw.Padding(
              padding: const pw.EdgeInsets.only(top: 14),
              child: pw.Text(
                'Totales: ${totales.join('  ·  ')}',
                style: pw.TextStyle(font: negrita, fontSize: 10),
              ),
            ),
    );
  }

  Future<Uint8List> donaciones(
    List<DonacionModel> donaciones,
    DateTime desde,
    DateTime hasta,
  ) {
    return _documento(
      titulo: 'Reporte de donaciones',
      subtitulo: _rango(desde, hasta),
      columnas: columnasDonaciones,
      filas: filasDonaciones(donaciones),
      vacio: 'No se registraron donaciones en este periodo.',
    );
  }

  Future<Uint8List> alertas(
    List<AlertaModel> alertas,
    DateTime desde,
    DateTime hasta,
  ) {
    return _documento(
      titulo: 'Historial de alertas de desabastecimiento',
      subtitulo:
          '${_rango(desde, hasta)} · DRA efectivo: días hasta agotar el stock '
          'con el consumo proyectado (crítico: menos de 48 h + reposición)',
      columnas: columnasAlertas,
      filas: filasAlertas(alertas),
      vacio: 'No hubo alertas en este periodo.',
    );
  }

  Future<Uint8List> _documento({
    required String titulo,
    required String subtitulo,
    required List<String> columnas,
    required List<List<String>> filas,
    required String vacio,
    pw.Widget? extra,
  }) {
    final doc = pw.Document(
      title: titulo,
      author: 'Alimenta Perú',
      theme: pw.ThemeData.withFont(base: normal, bold: negrita),
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'Alimenta Perú · $_comedor',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
            ),
            pw.SizedBox(height: 4),
            pw.Text(titulo, style: pw.TextStyle(font: negrita, fontSize: 18)),
            pw.Text(subtitulo, style: const pw.TextStyle(fontSize: 10)),
            pw.Divider(color: PdfColor.fromInt(0xFF1A4D2E)),
          ],
        ),
        footer: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Generado el ${DateFormat('dd/MM/yyyy HH:mm').format(_ahora)}',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
            pw.Text(
              'Página ${ctx.pageNumber} de ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ],
        ),
        build: (_) => [
          if (filas.isEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 20),
              child: pw.Text(vacio, style: const pw.TextStyle(fontSize: 12)),
            )
          else
            pw.TableHelper.fromTextArray(
              headers: columnas,
              data: filas,
              headerStyle: pw.TextStyle(
                font: negrita,
                fontSize: 10,
                color: PdfColors.white,
              ),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFF1A4D2E),
              ),
              cellStyle: const pw.TextStyle(fontSize: 10),
              oddRowDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFFF0F4F1),
              ),
              cellAlignment: pw.Alignment.centerLeft,
            ),
          ?extra,
          pw.SizedBox(height: 10),
          pw.Text(
            'Total de registros: ${filas.length}',
            style: const pw.TextStyle(fontSize: 10),
          ),
        ],
      ),
    );
    return doc.save();
  }

  static String _rango(DateTime desde, DateTime hasta) =>
      'Del ${_fecha.format(desde)} al '
      '${_fecha.format(hasta.subtract(const Duration(days: 1)))}';

  static String _estadoVencimiento(LoteModel l, DateTime hoy) {
    if (l.fechaVencimiento == null) return 'Sin fecha';
    final dias = SemaforoVencimiento.diasRestantes(l.fechaVencimiento!, hoy);
    final prefijo = switch (l.semaforo(hoy: hoy)) {
      Semaforo.rojo => 'ROJO',
      Semaforo.amarillo => 'AMARILLO',
      Semaforo.verde => 'VERDE',
      Semaforo.sinFecha => '',
    };
    if (dias < 0) return '$prefijo · vencido';
    return '$prefijo · $dias días';
  }

  static String _num(num v) => Formato.cantidad(v);
}
