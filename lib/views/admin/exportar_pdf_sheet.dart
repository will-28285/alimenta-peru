import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/viewmodels/reportes_viewmodel.dart';

/// Panel para exportar los reportes en PDF (RF-07).
Future<void> mostrarExportarPdf(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => const _ExportarPdfSheet(),
  );
}

class _ExportarPdfSheet extends StatelessWidget {
  const _ExportarPdfSheet();

  static const _verde = Color(0xFF1A4D2E);

  Future<void> _exportar(BuildContext context, TipoReporte tipo) async {
    final vm = context.read<ReportesViewModel>();
    DateTimeRange? rango;
    if (tipo != TipoReporte.existencias) {
      rango = await showDateRangePicker(
        context: context,
        helpText: 'Periodo del reporte',
        saveText: 'Generar',
        initialDateRange: vm.rangoPorDefecto(),
        firstDate: DateTime(2024),
        lastDate: DateTime.now(),
      );
      if (rango == null) return;
    }
    final archivo = await vm.generar(tipo, rango: rango);
    if (!context.mounted) return;
    if (archivo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(vm.error!, style: const TextStyle(fontSize: 16)),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }
    // Abre el menú del teléfono para compartir (WhatsApp, correo) o guardar.
    await Printing.sharePdf(bytes: archivo.bytes, filename: archivo.nombre);
  }

  @override
  Widget build(BuildContext context) {
    final generando = context.watch<ReportesViewModel>().generando;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Exportar reporte en PDF',
              style: GoogleFonts.atkinsonHyperlegible(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: _verde,
              ),
            ),
            const SizedBox(height: 16),
            if (generando)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              _opcion(
                context,
                Icons.inventory_2_outlined,
                'Existencias',
                'Stock actual con su vencimiento',
                TipoReporte.existencias,
              ),
              _opcion(
                context,
                Icons.volunteer_activism_outlined,
                'Donaciones',
                'Elige el periodo',
                TipoReporte.donaciones,
              ),
              _opcion(
                context,
                Icons.warning_amber_rounded,
                'Historial de alertas',
                'Alertas DRA del periodo',
                TipoReporte.alertas,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _opcion(
    BuildContext context,
    IconData icono,
    String titulo,
    String detalle,
    TipoReporte tipo,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        minVerticalPadding: 14,
        leading: Icon(icono, color: _verde, size: 32),
        title: Text(
          titulo,
          style: GoogleFonts.atkinsonHyperlegible(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          detalle,
          style: GoogleFonts.atkinsonHyperlegible(fontSize: 15),
        ),
        trailing: const Icon(Icons.picture_as_pdf, color: _verde),
        onTap: () => _exportar(context, tipo),
      ),
    );
  }
}
