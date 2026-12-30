import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:alimentaperu_app/data/algorithm/indicadores_investigacion.dart';
import 'package:alimentaperu_app/data/reportes/reporte_pdf.dart';
import 'package:alimentaperu_app/data/repositories/indicadores_repository.dart';
import 'package:alimentaperu_app/viewmodels/reportes_viewmodel.dart';

/// Indicadores de la investigación: preprueba y posprueba.
class IndicadoresViewModel extends ChangeNotifier {
  IndicadoresViewModel(
    this._repo, {
    CargadorFuentes? fuentes,
    DateTime Function()? reloj,
  }) : _fuentes = fuentes ?? fuentesDeLaApp,
       _reloj = reloj ?? DateTime.now {
    final hoy = _hoy();
    post = DateTimeRange(
      start: hoy.subtract(const Duration(days: 89)),
      end: hoy,
    );
  }

  final IndicadoresRepository _repo;
  final CargadorFuentes _fuentes;
  final DateTime Function() _reloj;

  DateTime _hoy() {
    final n = _reloj();
    return DateTime(n.year, n.month, n.day);
  }

  /// Periodo antes de implementar la app (opcional) y periodo con la app.
  DateTimeRange? pre;
  late DateTimeRange post;

  IndicadoresInvestigacion? resultadoPre;
  IndicadoresInvestigacion? resultadoPost;

  bool _cargando = false;
  bool get cargando => _cargando;
  String? _error;
  String? get error => _error;

  static ({DateTime desde, DateTime hasta}) _limites(DateTimeRange r) => (
    desde: DateTime(r.start.year, r.start.month, r.start.day),
    hasta: DateTime(
      r.end.year,
      r.end.month,
      r.end.day,
    ).add(const Duration(days: 1)),
  );

  void fijarPeriodos({DateTimeRange? pre, required DateTimeRange post}) {
    this.pre = pre;
    this.post = post;
    calcular();
  }

  Future<void> calcular() async {
    _cargando = true;
    _error = null;
    notifyListeners();
    try {
      final p = _limites(post);
      final q = pre == null ? null : _limites(pre!);
      // Preprueba y posprueba se calculan a la vez.
      final r = await Future.wait([
        _repo.calcular(p.desde, p.hasta),
        if (q != null) _repo.calcular(q.desde, q.hasta),
      ]);
      resultadoPost = r.first;
      resultadoPre = q == null ? null : r[1];
    } catch (_) {
      _error = 'No se pudieron calcular los indicadores.';
    } finally {
      _cargando = false;
      notifyListeners();
    }
  }

  Future<ArchivoReporte?> exportarPdf() async {
    final r = resultadoPost;
    if (r == null) return null;
    try {
      final (normal, negrita) = await _fuentes();
      final pdf = ReportePdf(normal: normal, negrita: negrita, ahora: _reloj());
      return ArchivoReporte(
        'indicadores_${DateFormat('yyyy-MM-dd').format(_reloj())}.pdf',
        await pdf.indicadores(r, pre: resultadoPre),
      );
    } catch (_) {
      _error = 'No se pudo generar el PDF.';
      notifyListeners();
      return null;
    }
  }
}
