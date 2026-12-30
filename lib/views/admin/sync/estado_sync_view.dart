import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:alimentaperu_app/data/diagnostico.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/local/almacen_local.dart';
import 'package:alimentaperu_app/data/sync/operacion.dart';
import 'package:alimentaperu_app/viewmodels/conexion_viewmodel.dart';
import 'package:alimentaperu_app/viewmodels/estado_sync_viewmodel.dart';

/// Cola de cambios sin enviar, rechazos y conflictos resueltos.
class EstadoSyncView extends StatefulWidget {
  const EstadoSyncView({super.key});

  @override
  State<EstadoSyncView> createState() => _EstadoSyncViewState();
}

class _EstadoSyncViewState extends State<EstadoSyncView> {
  static const _verde = Color(0xFF1A4D2E);

  TextStyle _t(double s, {bool bold = false, Color? color}) =>
      GoogleFonts.atkinsonHyperlegible(
        fontSize: s,
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        color: color,
      );

  static final _f = DateFormat('dd/MM HH:mm');

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<EstadoSyncViewModel>();
    final online = context.watch<ConexionViewModel>().online;
    final e = vm.estado;

    return Scaffold(
      backgroundColor: const Color(0xFFF0F4F1),
      appBar: AppBar(
        backgroundColor: _verde,
        foregroundColor: Colors.white,
        title: Text('Sincronización', style: _t(20, bold: true)),
      ),
      body: RefreshIndicator(
        onRefresh: vm.sincronizarAhora,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          online ? Icons.cloud_done : Icons.cloud_off,
                          color: online ? _verde : Colors.brown,
                          size: 30,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          online ? 'Con conexión' : 'Sin conexión',
                          style: _t(19, bold: true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text('${e.pendientes} cambios por enviar', style: _t(17)),
                    if (e.rechazadas > 0)
                      Text(
                        '${e.rechazadas} cambios rechazados por la nube',
                        style: _t(17, color: Colors.red.shade700),
                      ),
                    Text(
                      e.ultima == null
                          ? 'Aún no se ha sincronizado'
                          : 'Última sincronización: ${_f.format(e.ultima!)}',
                      style: _t(16, color: Colors.grey[700]),
                    ),
                    if (vm.mensaje != null) ...[
                      const SizedBox(height: 8),
                      Text(vm.mensaje!, style: _t(16, bold: true)),
                    ],
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _verde,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: e.sincronizando || !online
                            ? null
                            : vm.sincronizarAhora,
                        icon: e.sincronizando
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sync),
                        label: Text('Sincronizar ahora', style: _t(17)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _seccion<Operacion>(
              'POR ENVIAR',
              vm.pendientes(),
              (op) => ListTile(
                leading: const Icon(Icons.schedule),
                title: Text(EstadoSyncViewModel.descripcion(op), style: _t(16)),
                subtitle: Text(
                  '${_f.format(op.creadaEn)}'
                  '${op.intentos > 0 ? ' · ${op.intentos} intentos' : ''}',
                  style: _t(14),
                ),
              ),
              key: e.pendientes,
            ),
            FutureBuilder<List<Operacion>>(
              key: ValueKey('reintentar-${e.rechazadas}'),
              future: vm.rechazadas(),
              builder: (context, snap) => (snap.data ?? const []).length < 2
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: OutlinedButton.icon(
                        onPressed: vm.reintentarTodos,
                        icon: const Icon(Icons.replay),
                        label: Text(
                          'Reintentar todos (${snap.data!.length})',
                          style: _t(16, bold: true),
                        ),
                      ),
                    ),
            ),
            _seccion<Operacion>(
              'RECHAZADOS',
              vm.rechazadas(),
              (op) => ListTile(
                leading: Icon(Icons.error_outline, color: Colors.red.shade700),
                title: Text(EstadoSyncViewModel.descripcion(op), style: _t(16)),
                subtitle: Text(op.ultimoError ?? '', style: _t(13)),
                trailing: TextButton(
                  onPressed: () => vm.reintentar(op),
                  child: Text('Reintentar', style: _t(15)),
                ),
              ),
              key: e.rechazadas,
            ),
            Card(
              color: Colors.white,
              margin: const EdgeInsets.only(top: 16),
              child: ExpansionTile(
                leading: const Icon(Icons.bug_report_outlined),
                title: Text('Diagnóstico', style: _t(17, bold: true)),
                subtitle: Text(
                  'Errores, tiempos y congelamientos recientes',
                  style: _t(14),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        TextButton.icon(
                          icon: const Icon(Icons.copy),
                          label: const Text('Copiar'),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: Diagnostico.texto()),
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Diagnóstico copiado. Pégalo en un mensaje.',
                                ),
                              ),
                            );
                          },
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Limpiar'),
                          onPressed: () async {
                            await Diagnostico.limpiar();
                            setState(() {});
                          },
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 260,
                    child: ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        for (final l in Diagnostico.entradas.reversed.take(80))
                          Text(
                            l,
                            style: TextStyle(
                              fontSize: 12,
                              fontFamily: 'monospace',
                              color:
                                  l.contains('ERROR') || l.contains('CONGELADA')
                                  ? Colors.red.shade700
                                  : Colors.grey[800],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _seccion<ConflictoLocal>(
              'CONFLICTOS RESUELTOS (gana el cambio más reciente)',
              vm.conflictos(),
              (c) => ListTile(
                leading: const Icon(Icons.merge_type),
                title: Text('${c.coleccion} · ${c.docId}', style: _t(14)),
                subtitle: Text(
                  '${_f.format(c.fecha)} · se conservó la versión '
                  '${c.ganador == 'remoto' ? 'de la nube' : 'del teléfono'}',
                  style: _t(14),
                ),
              ),
            ),
            FutureBuilder<Map<String, int>>(
              future: vm.historial(),
              builder: (context, snap) {
                final h = snap.data ?? const {};
                if (h.isEmpty) return const SizedBox.shrink();
                final total = h.values.fold<int>(0, (a, b) => a + b);
                final ok = h.entries
                    .where((x) => ResultadoOperacion.esCorrecta(x.key))
                    .fold<int>(0, (a, b) => a + b.value);
                return Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(
                    'Enviados desde este teléfono: $total · correctos: $ok '
                    '(${(ok / total * 100).toStringAsFixed(1)} %)',
                    style: _t(15, color: Colors.grey[800]),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _seccion<T>(
    String titulo,
    Future<List<T>> datos,
    Widget Function(T) item, {
    Object? key,
  }) {
    return FutureBuilder<List<T>>(
      key: ValueKey('$titulo-$key'),
      future: datos,
      builder: (context, snap) {
        final lista = snap.data ?? const [];
        if (lista.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Text(titulo, style: _t(14, bold: true, color: _verde)),
            Card(
              color: Colors.white,
              child: Column(
                children: [for (final x in lista.take(30)) item(x)],
              ),
            ),
          ],
        );
      },
    );
  }
}
