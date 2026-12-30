import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/formato.dart';
import 'package:alimentaperu_app/data/models/menu_registrado_model.dart';
import 'package:alimentaperu_app/viewmodels/inventario_viewmodel.dart';

class RegistroSalidaView extends StatefulWidget {
  const RegistroSalidaView({super.key, this.verMermas = false});

  /// Abre en la pestaña de mermas, transferencias y ajustes.
  final bool verMermas;

  @override
  State<RegistroSalidaView> createState() => _RegistroSalidaViewState();
}

class _RegistroSalidaViewState extends State<RegistroSalidaView> {
  InventarioViewModel get _vm => context.read<InventarioViewModel>();
  late final _cambiosEnMenus = _vm.cambiosEnMenus();

  // El despacho a cocina (insumos de los menús) y las mermas, transferencias
  // y ajustes se ven por separado: son movimientos distintos del almacén.
  late bool _verCocina = !widget.verMermas;

  // Rango por defecto: los últimos 7 días (un domingo sin menú no se ve vacío).
  DateTimeRange _rangoFechas = DateTimeRange(
    start: DateTime.now().subtract(const Duration(days: 6)),
    end: DateTime.now(),
  );

  final Color deepRed = const Color(0xFF1A4D2E);
  final Color bgRed = const Color(0xFF1A4D2E);
  final Color lightGray = const Color(0xFFF4F4F4);
  final Color accentGreen = const Color(0xFF2E7D52);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          _buildHeader(),
          _buildFilterBar(),
          _buildSelectorTipo(),
          Expanded(child: _buildMainContent()),
        ],
      ),
    );
  }

  // --- CABECERA ORIGINAL PRESERVADA ---
  Widget _buildHeader() => Container(
    width: double.infinity,
    padding: const EdgeInsets.only(top: 60, bottom: 30, left: 20, right: 20),
    decoration: BoxDecoration(
      color: bgRed,
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(35)),
      boxShadow: [
        BoxShadow(
          color: bgRed.withValues(alpha: 0.3),
          blurRadius: 10,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Row(
      children: [
        IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new,
            color: Colors.white,
            size: 22,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        const SizedBox(width: 10),
        Text(
          "Salidas del almacén",
          style: GoogleFonts.atkinsonHyperlegible(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ],
    ),
  );

  Widget _buildSelectorTipo() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<bool>(
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: deepRed,
          selectedForegroundColor: Colors.white,
          foregroundColor: deepRed,
          minimumSize: const Size(0, 52),
          textStyle: GoogleFonts.atkinsonHyperlegible(
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        segments: const [
          ButtonSegment(
            value: true,
            icon: Icon(Icons.soup_kitchen_outlined),
            label: Text('Cocina'),
          ),
          ButtonSegment(
            value: false,
            icon: Icon(Icons.delete_outline),
            label: Text('Mermas'),
          ),
        ],
        selected: {_verCocina},
        onSelectionChanged: (v) => setState(() => _verCocina = v.first),
      ),
    ),
  );

  // --- NUEVA BARRA DE FILTROS POR RANGO ---
  Widget _buildFilterBar() => Padding(
    padding: const EdgeInsets.all(20),
    child: InkWell(
      onTap: _seleccionarRangoFechas,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
            ),
          ],
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            Icon(Icons.date_range, color: deepRed, size: 22),
            const SizedBox(width: 15),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Periodo de consulta",
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontSize: 14,
                    color: Colors.grey[600],
                  ),
                ),
                Text(
                  "${DateFormat('dd/MM/yy').format(_rangoFechas.start)} - ${DateFormat('dd/MM/yy').format(_rangoFechas.end)}",
                  style: GoogleFonts.atkinsonHyperlegible(
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            const Spacer(),
            const Icon(Icons.swap_horiz, color: Colors.grey),
          ],
        ),
      ),
    ),
  );

  // --- CONTENIDO PRINCIPAL ---
  Widget _buildMainContent() {
    return StreamBuilder<void>(
      stream: _cambiosEnMenus,
      builder: (context, _) {
        return FutureBuilder<List<SalidaRegistro>>(
          future: _vm.salidasConsolidadas(
            start: _rangoFechas.start,
            end: _rangoFechas.end,
          ),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _buildMensajeEstado(
                "Error al conectar con la base de datos",
                Icons.cloud_off,
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final data = (snapshot.data ?? [])
                .where((s) => s.esExtraordinaria != _verCocina)
                .toList();
            if (data.isEmpty) {
              return _buildMensajeEstado(
                _verCocina
                    ? "No hubo despachos a cocina en este periodo"
                    : "No hubo mermas, transferencias ni ajustes en este periodo",
                Icons.search_off,
              );
            }

            return _buildTablaProfesional(data);
          },
        );
      },
    );
  }

  // --- DISEÑO DE TABLA ROJO PROFESIONAL ---
  Widget _buildTablaProfesional(List<SalidaRegistro> lista) {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 15),
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(deepRed),
              columnSpacing: 12,
              horizontalMargin: 12,
              columns: [
                _headerCell("HORA"),
                _headerCell("INSUMO"),
                _headerCell("CANT."),
                _headerCell(_verCocina ? "PLATO" : "MOTIVO"),
              ],
              rows: lista
                  .map(
                    (item) => DataRow(
                      cells: [
                        DataCell(
                          Text(
                            DateFormat('dd/MM HH:mm').format(item.hora),
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                        DataCell(
                          Text(
                            item.producto,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            "-${Formato.conUnidad(item.cantidad, item.unidad)}",
                            style: const TextStyle(
                              color: Colors.red,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        DataCell(
                          Text(
                            item.motivo,
                            style: TextStyle(
                              color: item.esExtraordinaria
                                  ? Colors.orange[800]
                                  : accentGreen,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        const SizedBox(height: 30),
      ],
    );
  }

  DataColumn _headerCell(String t) => DataColumn(
    label: Text(
      t,
      style: GoogleFonts.atkinsonHyperlegible(
        color: Colors.white,
        fontWeight: FontWeight.bold,
        fontSize: 14,
      ),
    ),
  );

  Widget _buildMensajeEstado(String msg, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 30),
    child: Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 60, color: Colors.grey[300]),
          const SizedBox(height: 10),
          Text(
            msg,
            textAlign: TextAlign.center,
            style: GoogleFonts.atkinsonHyperlegible(
              color: Colors.grey[600],
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _seleccionarRangoFechas() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDateRange: _rangoFechas,
      builder: (context, child) => Theme(
        data: Theme.of(
          context,
        ).copyWith(colorScheme: ColorScheme.light(primary: deepRed)),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _rangoFechas = picked);
  }
}
