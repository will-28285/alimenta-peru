import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/models/reserva_model.dart';
import 'package:alimentaperu_app/data/models/reserva_racion.dart';
import 'package:alimentaperu_app/data/formato.dart';
import 'package:alimentaperu_app/viewmodels/servicio_reservas_viewmodel.dart';
import 'package:alimentaperu_app/views/reservas/widgets_reservas.dart';

/// Monitor de tolerancia y liberación de raciones (admin): alarma de la
/// hora de corte, liberación de lo no reclamado, fila de espera presencial,
/// métricas de desperdicio cero y horario del servicio.
class MonitorReservasView extends StatefulWidget {
  const MonitorReservasView({super.key});

  @override
  State<MonitorReservasView> createState() => _MonitorReservasViewState();
}

class _MonitorReservasViewState extends State<MonitorReservasView> {
  late final _vm = context.read<ServicioReservasViewModel>();
  late final _reservas = _vm.reservasHoy();
  late final _menus = _vm.menusHoy();
  late final _horario = _vm.horario();

  final _nombreCtrl = TextEditingController();
  final _dniCtrl = TextEditingController();
  Timer? _reloj;

  static const _verde = Color(0xFF1A4D2E);

  @override
  void initState() {
    super.initState();
    // La alarma y los botones dependen de la hora: se revisa cada 30 s.
    _reloj = Timer.periodic(
      const Duration(seconds: 30),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _nombreCtrl.dispose();
    _dniCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Redibuja al terminar una acción (botones ocupados).
    context.watch<ServicioReservasViewModel>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Monitor de reservas'),
        actions: [
          IconButton(
            tooltip: 'Abrir el mostrador',
            icon: const Icon(Icons.point_of_sale_rounded),
            onPressed: () => Navigator.pushNamed(context, '/mostrador'),
          ),
        ],
      ),
      body: StreamBuilder<HorarioReservas>(
        stream: _horario,
        builder: (context, hSnap) {
          final h = hSnap.data ?? HorarioReservas.porDefecto;
          return StreamBuilder<List<MenuDelDia>>(
            stream: _menus,
            builder: (context, mSnap) => StreamBuilder<List<ReservaRacion>>(
              stream: _reservas,
              builder: (context, rSnap) {
                if (rSnap.hasError || mSnap.hasError) {
                  return _centro(
                    'No se pudo cargar el servicio de hoy. Revisa la conexión.',
                  );
                }
                if (!rSnap.hasData || !mSnap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return _contenido(h, rSnap.data!, mSnap.data!);
              },
            ),
          );
        },
      ),
    );
  }

  Widget _contenido(
    HorarioReservas h,
    List<ReservaRacion> reservas,
    List<MenuDelDia> menus,
  ) {
    final ahora = _vm.ahora();
    final t = ServicioReservasViewModel.tablero(reservas, menus);
    final porReasignar = reservas
        .where((r) => EstadoReserva.liberada(r.estado))
        .length;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        _alarma(h, t, ahora),
        const SizedBox(height: 14),
        TableroCuatro(t),
        const SizedBox(height: 18),
        _titulo('DESPERDICIO CERO (HOY)'),
        _metricas(t),
        const SizedBox(height: 18),
        _titulo('LISTA DE ESPERA PRESENCIAL'),
        _filaEspera(porReasignar, t.disponibles),
        const SizedBox(height: 18),
        _titulo('RESERVAS DE HOY (${reservas.length})'),
        if (reservas.isEmpty)
          _texto('Todavía nadie reservó hoy.')
        else
          for (final r in reservas) _filaReserva(r),
        const SizedBox(height: 18),
        _titulo('HORARIO DEL SERVICIO'),
        _horarioTarjeta(h),
      ],
    );
  }

  // ── Alarma de tolerancia ──────────────────────────────────────

  Widget _alarma(HorarioReservas h, TableroServicio t, DateTime ahora) {
    final vencida = h.toleranciaVencida(ahora);
    final faltan = h.minutosParaReclamar(ahora);
    final pendientes = t.porRecoger;
    final (fondo, borde, icono, texto) = switch ((vencida, faltan)) {
      (true, _) when pendientes > 0 => (
        const Color(0xFFFFEBEE),
        const Color(0xFFC62828),
        Icons.alarm_on_rounded,
        'Hay $pendientes ${pendientes == 1 ? 'ración reservada que aún no ha sido recogida' : 'raciones reservadas que aún no han sido recogidas'}. '
            'Ya pasó la hora de tolerancia (${HorarioReservas.hhmm(h.tolerancia)}).',
      ),
      (false, <= 30) when pendientes > 0 => (
        const Color(0xFFFFF4E0),
        const Color(0xFFB26A00),
        Icons.alarm_rounded,
        'Faltan $faltan min para la tolerancia '
            '(${HorarioReservas.hhmm(h.tolerancia)}) y hay $pendientes '
            '${pendientes == 1 ? 'ración' : 'raciones'} por recoger.',
      ),
      _ => (
        const Color(0xFFE8F5E9),
        const Color(0xFF2E7D32),
        Icons.check_circle_outline_rounded,
        vencida
            ? 'Todas las raciones reservadas ya se recogieron o liberaron.'
            : 'Recojo de ${HorarioReservas.hhmm(h.inicioRecojo)} a '
                  '${HorarioReservas.hhmm(h.tolerancia)}. A esa hora lo no '
                  'recogido se libera solo al stock.',
      ),
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borde, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icono, color: borde, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  texto,
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: borde,
                  ),
                ),
              ),
            ],
          ),
          if (pendientes > 0) ...[
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: vencida ? const Color(0xFFC62828) : null,
              ),
              onPressed: vencida && !_vm.trabajando
                  ? () => _liberar(h, pendientes)
                  : null,
              icon: const Icon(Icons.lock_open_rounded),
              label: Text(
                vencida
                    ? 'Liberar raciones no reclamadas al stock'
                    : 'Liberar (desde las ${HorarioReservas.hhmm(h.tolerancia)})',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _liberar(HorarioReservas h, int pendientes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('¿Liberar raciones?'),
        content: Text(
          'Se devolverán $pendientes ${pendientes == 1 ? 'ración' : 'raciones'} '
          'al stock para la fila de espera. A cada comensal que no vino se le '
          'cuenta una falta.',
          style: const TextStyle(fontSize: 17),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sí, liberar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final msg = await _vm.liberarNoReclamadas(h);
    if (mounted) avisar(context, msg);
  }

  // ── Métricas ──────────────────────────────────────────────────

  Widget _metricas(TableroServicio t) {
    final rescate = t.porcentajeRescate;
    Widget fila(String a, String b) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: _texto(a, negrita: false)),
          Text(
            b,
            style: GoogleFonts.atkinsonHyperlegible(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: _verde,
            ),
          ),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            fila('Raciones liberadas', '${t.liberadas}'),
            fila('Rescatadas para la fila de espera', '${t.reasignadas}'),
            fila(
              '% de rescate',
              rescate == null ? '—' : '${Formato.cantidad(rescate)} %',
            ),
            fila('Comensales que no asistieron', '${t.noShow}'),
          ],
        ),
      ),
    );
  }

  // ── Fila de espera ────────────────────────────────────────────

  Widget _filaEspera(int porReasignar, int disponibles) {
    final hay = porReasignar > 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _texto(
              hay
                  ? '$porReasignar ${porReasignar == 1 ? 'ración liberada lista' : 'raciones liberadas listas'} '
                        'para una persona vulnerable de la fila.'
                  : 'Cuando se libere una ración podrás entregarla aquí a una '
                        'persona de la fila.',
              negrita: false,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nombreCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nombre de la persona',
                prefixIcon: Icon(Icons.person_outline),
                fillColor: Color(0xFFF0F4F1),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _dniCtrl,
              keyboardType: TextInputType.number,
              maxLength: 8,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'DNI (opcional)',
                prefixIcon: Icon(Icons.badge_outlined),
                fillColor: Color(0xFFF0F4F1),
              ),
            ),
            ElevatedButton.icon(
              onPressed: hay && !_vm.trabajando ? _reasignar : null,
              icon: const Icon(Icons.volunteer_activism_rounded),
              label: const Text('Entregar ración liberada'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _reasignar() async {
    final nombre = _nombreCtrl.text.trim();
    final error = await _vm.reasignar(nombre: nombre, dni: _dniCtrl.text);
    if (!mounted) return;
    if (error == null) {
      HapticFeedback.heavyImpact();
      _nombreCtrl.clear();
      _dniCtrl.clear();
      avisar(context, 'Ración entregada a $nombre.');
    } else {
      avisar(context, error, ok: false);
    }
  }

  // ── Lista de reservas ─────────────────────────────────────────

  Widget _filaReserva(ReservaRacion r) {
    final detalle = r.estado == EstadoReserva.reasignadaEspera
        ? 'Entregada a ${r.asignadaNombre ?? 'persona en espera'}'
              '${(r.asignadaDni ?? '').isEmpty ? '' : ' (DNI ${r.asignadaDni})'}'
        : 'DNI ${r.dni.isEmpty ? '—' : r.dni} · ${r.plato}';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              r.nombre,
              style: GoogleFonts.atkinsonHyperlegible(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              detalle,
              style: GoogleFonts.atkinsonHyperlegible(fontSize: 15),
            ),
            const SizedBox(height: 8),
            EstadoChip(r.estado),
          ],
        ),
      ),
    );
  }

  // ── Horario ───────────────────────────────────────────────────

  Widget _horarioTarjeta(HorarioReservas h) {
    String hh(int m) => HorarioReservas.hhmm(m);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _texto('Reservar hasta las ${hh(h.corteReserva)}', negrita: false),
            _texto(
              'Liberar hasta las ${hh(h.corteLiberacion)}',
              negrita: false,
            ),
            _texto(
              'Recojo de ${hh(h.inicioRecojo)} a ${hh(h.tolerancia)} '
              '(tolerancia)',
              negrita: false,
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _editarHorario(h),
              icon: const Icon(Icons.schedule_rounded),
              label: const Text('Cambiar horario'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editarHorario(HorarioReservas actual) async {
    var h = actual;
    final guardar = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) {
          Future<void> elegir(String campo, int valor) async {
            final t = await showTimePicker(
              context: c,
              initialTime: TimeOfDay(hour: valor ~/ 60, minute: valor % 60),
            );
            if (t == null) return;
            final m = t.hour * 60 + t.minute;
            setD(() {
              h = HorarioReservas(
                corteReserva: campo == 'r' ? m : h.corteReserva,
                corteLiberacion: campo == 'l' ? m : h.corteLiberacion,
                inicioRecojo: campo == 'i' ? m : h.inicioRecojo,
                tolerancia: campo == 't' ? m : h.tolerancia,
              );
            });
          }

          Widget hora(String etiqueta, String campo, int valor) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(etiqueta, style: const TextStyle(fontSize: 16)),
            trailing: TextButton(
              onPressed: () => elegir(campo, valor),
              child: Text(
                HorarioReservas.hhmm(valor),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          );
          final error = h.validar();
          return AlertDialog(
            title: const Text('Horario del servicio'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                hora('Reservar hasta', 'r', h.corteReserva),
                hora('Liberar hasta', 'l', h.corteLiberacion),
                hora('Inicio del recojo', 'i', h.inicioRecojo),
                hora('Tolerancia (fin del recojo)', 't', h.tolerancia),
                if (error != null)
                  Text(error, style: const TextStyle(color: Color(0xFFC62828))),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: error == null ? () => Navigator.pop(c, true) : null,
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );
    if (guardar != true || !mounted) return;
    final error = await _vm.guardarHorario(h);
    if (mounted) {
      avisar(context, error ?? 'Horario guardado.', ok: error == null);
    }
  }

  // ── Comunes ───────────────────────────────────────────────────

  Widget _titulo(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      style: GoogleFonts.atkinsonHyperlegible(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.2,
        color: _verde,
      ),
    ),
  );

  Widget _texto(String t, {bool negrita = true}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Text(
      t,
      style: GoogleFonts.atkinsonHyperlegible(
        fontSize: 16,
        fontWeight: negrita ? FontWeight.bold : FontWeight.normal,
        color: const Color(0xFF1C3326),
      ),
    ),
  );

  Widget _centro(String t) => Center(
    child: Padding(padding: const EdgeInsets.all(30), child: _texto(t)),
  );
}
