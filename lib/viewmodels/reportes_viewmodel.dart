import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:alimentaperu_app/data/reportes/reporte_pdf.dart';
import 'package:alimentaperu_app/data/repositories/inventario_repository.dart';
import 'package:alimentaperu_app/data/services/alerta_service.dart';
import 'package:alimentaperu_app/data/services/donacion_service.dart';

enum TipoReporte { existencias, donaciones, alertas }

class ArchivoReporte {
  final String nombre;
  final Uint8List bytes;
  const ArchivoReporte(this.nombre, this.bytes);
}

/// Carga las fuentes del PDF (las mismas de la app, con tildes y ñ).
typedef CargadorFuentes = Future<(pw.Font, pw.Font)> Function();

Future<(pw.Font, pw.Font)> fuentesDeLaApp() async {
  Future<pw.Font> cargar(String archivo) async =>
      pw.Font.ttf(await rootBundle.load('assets/google_fonts/$archivo'));
  return (
    await cargar('AtkinsonHyperlegible-Regular.ttf'),
    await cargar('AtkinsonHyperlegible-Bold.ttf'),
  );
}

/// RF-07: genera los reportes en PDF.
class ReportesViewModel extends ChangeNotifier {
  ReportesViewModel(
    this._inventario,
    this._donaciones,
    this._alertas, {
    CargadorFuentes? fuentes,
    DateTime Function()? reloj,
  }) : _fuentes = fuentes ?? fuentesDeLaApp,
       _reloj = reloj ?? DateTime.now;

  final InventarioRepository _inventario;
  final DonacionService _donaciones;
  final AlertaService _alertas;
  final CargadorFuentes _fuentes;
  final DateTime Function() _reloj;

  bool _generando = false;
  bool get generando => _generando;

  String? _error;
  String? get error => _error;

  /// Rango por defecto: los últimos 30 días, incluido hoy.
  DateTimeRange rangoPorDefecto() {
    final hoy = _reloj();
    final fin = DateTime(hoy.year, hoy.month, hoy.day);
    return DateTimeRange(
      start: fin.subtract(const Duration(days: 29)),
      end: fin,
    );
  }

  /// Genera el PDF. [rango] es obligatorio para donaciones y alertas.
  /// Retorna null si falló (ver [error]).
  Future<ArchivoReporte?> generar(
    TipoReporte tipo, {
    DateTimeRange? rango,
  }) async {
    _generando = true;
    _error = null;
    notifyListeners();
    try {
      final (normal, negrita) = await _fuentes();
      final pdf = ReportePdf(normal: normal, negrita: negrita, ahora: _reloj());
      final r = rango ?? rangoPorDefecto();
      final desde = DateTime(r.start.year, r.start.month, r.start.day);
      final hasta = DateTime(
        r.end.year,
        r.end.month,
        r.end.day,
      ).add(const Duration(days: 1));
      final sufijo = DateFormat('yyyy-MM-dd').format(_reloj());

      return switch (tipo) {
        TipoReporte.existencias => ArchivoReporte(
          'existencias_$sufijo.pdf',
          await pdf.existencias(await _inventario.obtenerLotes()),
        ),
        TipoReporte.donaciones => ArchivoReporte(
          'donaciones_$sufijo.pdf',
          await pdf.donaciones(
            await _donaciones.donacionesEntre(desde, hasta),
            desde,
            hasta,
          ),
        ),
        TipoReporte.alertas => ArchivoReporte(
          'alertas_$sufijo.pdf',
          await pdf.alertas(
            await _alertas.alertasEntre(desde, hasta),
            desde,
            hasta,
          ),
        ),
      };
    } catch (_) {
      _error = 'No se pudo generar el reporte. Revisa la conexión.';
      return null;
    } finally {
      _generando = false;
      notifyListeners();
    }
  }
}
