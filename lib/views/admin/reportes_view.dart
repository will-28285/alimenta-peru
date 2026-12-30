import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/formato.dart';
import 'package:alimentaperu_app/data/algorithm/semaforo_vencimiento.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';
import 'package:alimentaperu_app/data/models/reserva_model.dart';
import 'package:alimentaperu_app/data/services/reserva_service.dart';
import 'package:alimentaperu_app/viewmodels/inventario_viewmodel.dart';
import 'package:alimentaperu_app/views/admin/exportar_pdf_sheet.dart';

class ReportesDashboardView extends StatefulWidget {
  const ReportesDashboardView({super.key});

  @override
  State<ReportesDashboardView> createState() => _ReportesDashboardViewState();
}

class _ReportesDashboardViewState extends State<ReportesDashboardView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Colores Institucionales Alimenta Perú
  final Color darkGreen = const Color(0xFF1A4D2E);
  final Color accentGreen = const Color(0xFF2E7D52);
  final Color bgColor = const Color(0xFFF8FAF9);

  DateTime _selectedDate = DateTime.now();
  Semaforo? _filtroSemaforo;
  late final _lotesConStock = context
      .read<InventarioViewModel>()
      .lotesConStock();
  late final _todosLosLotes = context
      .read<InventarioViewModel>()
      .todosLosLotes();
  late Stream<List<MenuDelDia>> _menusDelDia = context
      .read<ReservaService>()
      .menusDelDiaStream(_selectedDate);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgColor,
      body: Column(
        children: [
          // --- HEADER INSTITUCIONAL PREMIUM ---
          Container(
            padding: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: darkGreen,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(30),
                bottomRight: Radius.circular(30),
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  _buildTopNav(),
                  Text(
                    "Panel de reportes",
                    style: GoogleFonts.atkinsonHyperlegible(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 20),
                  // --- TABBAR CENTRADO ---
                  TabBar(
                    controller: _tabController,
                    isScrollable: false,
                    indicatorColor: Colors.white,
                    indicatorWeight: 3,
                    labelColor: Colors.white,
                    unselectedLabelColor: Colors.white.withValues(alpha: 0.85),
                    labelStyle: GoogleFonts.atkinsonHyperlegible(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                    tabs: const [
                      Tab(text: "VENCE"),
                      Tab(text: "RACIONES"),
                      Tab(text: "STOCK"),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // --- CONTENIDO ---
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // Cada pestaña queda viva al cambiar de pestaña: sus datos se
                // escuchan una sola vez y no se vuelven a pedir al regresar.
                _PestanaViva(child: _buildFIFOView()),
                _PestanaViva(child: _buildRacionesView()),
                _PestanaViva(child: _buildStockTotalView()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const _estilo = {
    Semaforo.rojo: ('Menos de 15 días', Color(0xFFC62828), Icons.error_rounded),
    Semaforo.amarillo: (
      '15 a 30 días',
      Color(0xFFB26A00),
      Icons.warning_amber_rounded,
    ),
    Semaforo.verde: ('Más de 30 días', Color(0xFF2E7D32), Icons.check_circle),
    Semaforo.sinFecha: ('Sin fecha', Color(0xFF616161), Icons.help_outline),
  };

  // --- 1. VENCIMIENTOS (semáforo de RF-03, solo lotes con stock) ---
  Widget _buildFIFOView() {
    final hoy = DateTime.now();
    return Column(
      children: [
        _buildImprovedFilterChips(),
        Expanded(
          child: StreamBuilder<List<LoteModel>>(
            stream: _lotesConStock,
            builder: (context, snapshot) {
              if (snapshot.hasError) return _mensaje('No se pudo cargar');
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final items = InventarioViewModel.filtrarPorSemaforo(
                snapshot.data!,
                _filtroSemaforo,
                hoy,
              );
              if (items.isEmpty) return _mensaje('No hay lotes en este grupo');
              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 15),
                itemCount: items.length,
                itemBuilder: (context, index) =>
                    _buildFIFOListTile(items[index], hoy),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _mensaje(String texto) => Center(
    child: Text(
      texto,
      style: GoogleFonts.atkinsonHyperlegible(
        fontSize: 17,
        color: Colors.grey[700],
      ),
    ),
  );

  // --- 2. RACIONES DEL DÍA ---
  Widget _buildRacionesView() {
    return Column(
      children: [
        Container(
          margin: const EdgeInsets.all(15),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Fecha:",
                style: GoogleFonts.atkinsonHyperlegible(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate,
                    firstDate: DateTime(2024),
                    lastDate: DateTime.now(),
                  );
                  if (picked != null) {
                    setState(() {
                      _selectedDate = picked;
                      _menusDelDia = context
                          .read<ReservaService>()
                          .menusDelDiaStream(picked);
                    });
                  }
                },
                icon: Icon(Icons.calendar_month, color: accentGreen),
                label: Text(
                  DateFormat('dd/MM/yyyy').format(_selectedDate),
                  style: GoogleFonts.atkinsonHyperlegible(
                    color: accentGreen,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<MenuDelDia>>(
            stream: _menusDelDia,
            builder: (context, snapshot) {
              if (snapshot.hasError) return _mensaje('No se pudo cargar');
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final menus = snapshot.data!;
              if (menus.isEmpty) return _mensaje('No hubo menú ese día');
              return ListView(
                padding: const EdgeInsets.symmetric(horizontal: 15),
                children: [
                  for (final m in menus)
                    _buildSimpleCard(
                      m.plato,
                      '${m.raciones == 1 ? '1 ración disponible' : '${m.raciones} raciones disponibles'}'
                      ' · ${m.reservadas == 1 ? '1 reservada' : '${m.reservadas} reservadas'}',
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  // --- 3. STOCK TOTAL POR INSUMO ---
  Widget _buildStockTotalView() {
    return StreamBuilder<List<LoteModel>>(
      stream: _todosLosLotes,
      builder: (context, snapshot) {
        if (snapshot.hasError) return _mensaje('No se pudo cargar');
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final totales = InventarioViewModel.stockTotal(snapshot.data!);
        if (totales.isEmpty) return _mensaje('No hay insumos registrados');
        return ListView(
          padding: const EdgeInsets.all(15),
          children: [
            for (final t in totales)
              Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.grey.shade300),
                ),
                child: ListTile(
                  leading: Icon(
                    t.total == 0
                        ? Icons.remove_shopping_cart_outlined
                        : Icons.inventory_2_outlined,
                    color: t.total == 0 ? const Color(0xFFC62828) : darkGreen,
                  ),
                  title: Text(
                    t.nombre,
                    style: GoogleFonts.atkinsonHyperlegible(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  subtitle: t.total == 0
                      ? Text(
                          'Agotado · reponer de inmediato',
                          style: GoogleFonts.atkinsonHyperlegible(
                            color: const Color(0xFFC62828),
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      : null,
                  trailing: Text(
                    '${_num(t.total)} ${t.unidad}',
                    style: GoogleFonts.atkinsonHyperlegible(
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                      color: t.total == 0 ? const Color(0xFFC62828) : darkGreen,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  static String _num(num v) => Formato.cantidad(v);

  // --- FILTROS DEL SEMÁFORO ---
  Widget _buildImprovedFilterChips() {
    final opciones = <(String, Semaforo?)>[
      ('Todos', null),
      ('< 15 días', Semaforo.rojo),
      ('15–30 días', Semaforo.amarillo),
      ('> 30 días', Semaforo.verde),
    ];
    return SizedBox(
      height: 64,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        children: [
          for (final (texto, valor) in opciones)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(texto),
                avatar: valor == null
                    ? null
                    : Icon(Icons.circle, size: 14, color: _estilo[valor]!.$2),
                selected: _filtroSemaforo == valor,
                onSelected: (_) => setState(() => _filtroSemaforo = valor),
                selectedColor: accentGreen,
                labelStyle: GoogleFonts.atkinsonHyperlegible(
                  color: _filtroSemaforo == valor
                      ? Colors.white
                      : Colors.black87,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
                backgroundColor: Colors.white,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFIFOListTile(LoteModel lote, DateTime hoy) {
    final (texto, color, icono) = _estilo[lote.semaforo(hoy: hoy)]!;
    final venc = lote.fechaVencimiento;
    final dias = venc == null
        ? null
        : SemaforoVencimiento.diasRestantes(venc, hoy);
    final detalle = venc == null
        ? texto
        : dias! < 0
        ? 'VENCIDO · ${DateFormat('dd/MM/yyyy').format(venc)}'
        : dias == 0
        ? 'Vence hoy · ${DateFormat('dd/MM/yyyy').format(venc)}'
        : dias == 1
        ? 'Vence mañana · ${DateFormat('dd/MM/yyyy').format(venc)}'
        : 'Vence en $dias días · ${DateFormat('dd/MM/yyyy').format(venc)}';

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(color: color.withValues(alpha: 0.5), width: 1.5),
      ),
      child: ListTile(
        leading: Icon(icono, color: color, size: 30),
        title: Text(
          lote.nombre,
          style: GoogleFonts.atkinsonHyperlegible(
            fontWeight: FontWeight.bold,
            fontSize: 17,
          ),
        ),
        subtitle: Text(
          detalle,
          style: GoogleFonts.atkinsonHyperlegible(
            color: color,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
        trailing: Text(
          '${_num(lote.cantidad)} ${lote.unidad}',
          style: GoogleFonts.atkinsonHyperlegible(
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
    );
  }

  Widget _buildSimpleCard(String title, String trailing) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade100),
      ),
      child: ListTile(
        title: Text(
          title,
          style: GoogleFonts.atkinsonHyperlegible(fontWeight: FontWeight.w600),
        ),
        trailing: Text(
          trailing,
          style: TextStyle(color: accentGreen, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildTopNav() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(
              Icons.arrow_back_ios_new,
              color: Colors.white,
              size: 20,
            ),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: () => mostrarExportarPdf(context),
            icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
            label: Text(
              "Exportar PDF",
              style: GoogleFonts.atkinsonHyperlegible(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mantiene montada una pestaña del [TabBarView] aunque no se vea.
class _PestanaViva extends StatefulWidget {
  const _PestanaViva({required this.child});

  final Widget child;

  @override
  State<_PestanaViva> createState() => _PestanaVivaState();
}

class _PestanaVivaState extends State<_PestanaViva>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
