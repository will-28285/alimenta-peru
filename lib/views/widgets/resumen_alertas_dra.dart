import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:alimentaperu_app/viewmodels/prediccion_dra_viewmodel.dart';

/// Aviso del panel principal (RF-04): calcula el DRA al abrir el panel y
/// muestra cuántos insumos están en riesgo crítico y medio. Así la alerta no
/// depende de que la encargada entre a la pantalla de alertas.
/// No muestra nada si ningún insumo está en riesgo.
class ResumenAlertasDra extends StatefulWidget {
  const ResumenAlertasDra({super.key});

  @override
  State<ResumenAlertasDra> createState() => _ResumenAlertasDraState();
}

class _ResumenAlertasDraState extends State<ResumenAlertasDra> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<PrediccionDraViewModel>().cargar();
    });
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<PrediccionDraViewModel>();
    final resumen = vm.resumenAlertas;
    if (resumen == null) return const SizedBox.shrink();

    final hayCriticos = vm.criticos.isNotEmpty;
    final color = hayCriticos
        ? const Color(0xFFB3261E)
        : const Color(0xFF7A4F00);
    final fondo = hayCriticos
        ? const Color(0xFFFDECEA)
        : const Color(0xFFFFF4D6);

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Material(
        color: fondo,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.pushNamed(context, '/prediccion_dra'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: color, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Alertas de desabastecimiento',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        resumen,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
