import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/data/formato.dart';
import 'package:alimentaperu_app/data/models/donacion_model.dart';
import 'package:alimentaperu_app/viewmodels/gestion_donaciones_viewmodel.dart';

class GestionDonacionesView extends StatefulWidget {
  const GestionDonacionesView({super.key});
  @override
  State<GestionDonacionesView> createState() => _GestionDonacionesViewState();
}

class _GestionDonacionesViewState extends State<GestionDonacionesView> {
  GestionDonacionesViewModel get _vm =>
      context.read<GestionDonacionesViewModel>();
  late final _pendientes = _vm.pendientesStream();
  final Color primaryGreen = const Color(0xFF1A4D2E);
  final Color accentGreen = const Color(0xFF2E7D52);
  final Color bgColor = const Color(0xFFF4F7F5);

  final Set<String> _procesando = {};

  void _notificar(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: GoogleFonts.atkinsonHyperlegible(fontWeight: FontWeight.bold),
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // LÓGICA MANTENIDA: Transacción de donación a inventario
  Future<void> _validarDonacion(DonacionModel d) async {
    setState(() => _procesando.add(d.id));
    final error = await _vm.validar(d.id);
    if (!mounted) return;
    setState(() => _procesando.remove(d.id));
    if (error == null) {
      _notificar("${d.producto} ingresado al inventario", Colors.green);
    } else {
      _notificar(error, Colors.orange.shade800);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgColor,
      body: Column(
        children: [
          // --- NUEVO DISEÑO DE HEADER (Basado en image_d11ddd.png) ---
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: primaryGreen,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(35),
                bottomRight: Radius.circular(35),
              ),
            ),
            child: SafeArea(
              child: Stack(
                children: [
                  Positioned(
                    top: -40,
                    right: -40,
                    child: Container(
                      width: 130,
                      height: 130,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            IconButton(
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(
                                Icons.arrow_back_ios_new_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              "SISTEMA DE DONACIONES",
                              style: GoogleFonts.atkinsonHyperlegible(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.5,
                              ),
                            ),
                            const Spacer(),
                            const SizedBox(width: 40),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          "Validar Donaciones",
                          style: GoogleFonts.atkinsonHyperlegible(
                            fontSize: 28,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // --- LISTA CON LÓGICA DE STREAM ---
          Expanded(
            child: StreamBuilder<List<DonacionModel>>(
              stream: _pendientes,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 80,
                          color: Colors.grey[400],
                        ),
                        const SizedBox(height: 15),
                        Text(
                          "Todo al día",
                          style: GoogleFonts.atkinsonHyperlegible(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey[700],
                          ),
                        ),
                        Text(
                          "No hay donaciones pendientes.",
                          style: GoogleFonts.atkinsonHyperlegible(
                            fontSize: 16,
                            color: Colors.grey[700],
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final docs = snapshot.data!;

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 25,
                  ),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final d = docs[index];
                    final fechaStr = d.fechaRegistro == null
                        ? "Reciente"
                        : DateFormat(
                            'dd/MM/yy - HH:mm',
                          ).format(d.fechaRegistro!);

                    return _buildPremiumCard(
                      d,
                      _procesando.contains(d.id),
                      () => _validarDonacion(d),
                      fechaStr,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // --- WIDGET DE TARJETA MANTENIDO ---
  Widget _buildPremiumCard(
    DonacionModel data,
    bool isLoading,
    VoidCallback onValidate,
    String fechaStr,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 15,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: primaryGreen.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(
                    Icons.shopping_basket_rounded,
                    color: primaryGreen,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.producto.isEmpty
                            ? 'DONACIÓN'
                            : data.producto.toUpperCase(),
                        style: GoogleFonts.atkinsonHyperlegible(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                          color: const Color(0xFF2D3436),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Cantidad: ${_num(data.cantidad)} ${data.unidad}",
                        style: GoogleFonts.atkinsonHyperlegible(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                          color: accentGreen,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        "Registrado: $fechaStr",
                        style: GoogleFonts.atkinsonHyperlegible(
                          fontSize: 14,
                          color: Colors.grey[700],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isLoading ? Colors.grey[600] : primaryGreen,
                  elevation: isLoading ? 0 : 4,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                onPressed: isLoading ? null : onValidate,
                child: isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.check_circle_outline,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            "Ingresar al inventario",
                            style: GoogleFonts.atkinsonHyperlegible(
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _num(num v) => Formato.cantidad(v);
}
