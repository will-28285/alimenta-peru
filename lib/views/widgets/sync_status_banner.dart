import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/viewmodels/conexion_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/estado_sync_viewmodel.dart';

/// Aviso de trabajo sin conexión y de cambios pendientes de enviar.
/// Tocarlo abre el detalle de la sincronización.
class SyncStatusBanner extends StatelessWidget {
  const SyncStatusBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final online = context.watch<ConexionViewModel>().online;
    final estado = context.watch<EstadoSyncViewModel>().estado;
    final pendientes = estado.pendientes;
    if (online && pendientes == 0 && estado.rechazadas == 0) {
      return const SizedBox.shrink();
    }

    final String texto;
    final IconData icono;
    if (!online) {
      icono = Icons.cloud_off;
      texto = pendientes == 0
          ? 'Sin conexión · Los cambios se guardan en el teléfono'
          : 'Sin conexión · $pendientes cambios guardados en el teléfono '
                'se enviarán al volver la señal';
    } else if (estado.rechazadas > 0) {
      icono = Icons.error_outline;
      texto =
          '${estado.rechazadas} cambios no se pudieron enviar. Toca para ver.';
    } else {
      icono = Icons.cloud_upload;
      texto = 'Enviando $pendientes cambios a la nube…';
    }

    return Material(
      color: const Color(0xFF5D4037),
      child: InkWell(
        onTap: () => Navigator.pushNamed(context, '/estado_sync'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(icono, color: Colors.white, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  texto,
                  style: GoogleFonts.atkinsonHyperlegible(
                    color: Colors.white,
                    fontSize: 16,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}
