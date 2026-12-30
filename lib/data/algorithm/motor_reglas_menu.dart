import 'package:alimentaperu_app/data/algorithm/semaforo_vencimiento.dart';
import 'package:alimentaperu_app/data/models/lote_model.dart';

enum OrigenSugerencia { ia, reglas }

/// Menú sugerido (RF-05).
class SugerenciaMenu {
  final String plato;
  final List<String> insumos;
  final String motivo;
  final OrigenSugerencia origen;

  const SugerenciaMenu({
    required this.plato,
    required this.insumos,
    required this.motivo,
    required this.origen,
  });
}

/// Insumo disponible para cocinar, resumido para la sugerencia.
class InsumoDisponible {
  final String nombre;
  final double cantidad;
  final String unidad;

  /// Días hasta el vencimiento más próximo; null si ningún lote tiene fecha.
  final int? diasParaVencer;

  const InsumoDisponible({
    required this.nombre,
    required this.cantidad,
    required this.unidad,
    required this.diasParaVencer,
  });

  /// Agrupa los lotes con stock y sin vencer por insumo.
  static List<InsumoDisponible> desdeLotes(
    List<LoteModel> lotes,
    DateTime hoy,
  ) {
    final porNombre = <String, List<LoteModel>>{};
    for (final l in lotes) {
      if (!l.disponible) continue;
      final dias = l.fechaVencimiento == null
          ? null
          : SemaforoVencimiento.diasRestantes(l.fechaVencimiento!, hoy);
      if (dias != null && dias < 0) continue;
      porNombre.putIfAbsent(l.nombre, () => []).add(l);
    }
    return [
      for (final e in porNombre.entries)
        InsumoDisponible(
          nombre: e.key,
          cantidad: e.value.fold(0, (s, l) => s + l.cantidad),
          unidad: e.value.first.unidad,
          diasParaVencer: e.value
              .where((l) => l.fechaVencimiento != null)
              .map(
                (l) =>
                    SemaforoVencimiento.diasRestantes(l.fechaVencimiento!, hoy),
              )
              .fold<int?>(null, (m, d) => m == null || d < m ? d : m),
        ),
    ]..sort(
      (a, b) =>
          (a.diasParaVencer ?? 1 << 30).compareTo(b.diasParaVencer ?? 1 << 30),
    );
  }
}

/// Respaldo local de RF-05: sugiere platos que se pueden preparar con el
/// stock actual, priorizando los que usan insumos próximos a vencer.
class MotorReglasMenu {
  /// Recetas base de los platos que ya ofrece el registro de menús.
  /// REVISAR: ajustar los insumos a lo que cocina el comedor.
  static const recetas = <String, List<String>>{
    'Arroz con pollo': ['Arroz', 'Pollo', 'Cebolla', 'Ajo', 'Aceite'],
    'Lentejas': ['Lenteja', 'Arroz', 'Cebolla', 'Ajo', 'Aceite'],
    'Estofado': ['Pollo', 'Papa', 'Zanahoria', 'Tomate', 'Cebolla', 'Arroz'],
    'Sopa de Mote': ['Carne de res', 'Papa', 'Zanahoria', 'Cebolla'],
    'Frejoles con arroz': ['Frijol', 'Arroz', 'Cebolla', 'Ajo', 'Aceite'],
    'Garbanzos guisados': ['Garbanzo', 'Arroz', 'Cebolla', 'Tomate', 'Ajo'],
    'Arvejita partida con arroz': [
      'Arveja partida',
      'Arroz',
      'Cebolla',
      'Ajo',
      'Aceite',
    ],
    'Tallarines rojos': ['Fideos', 'Tomate', 'Cebolla', 'Ajo', 'Aceite'],
    'Arroz con huevo y papa': ['Huevos', 'Arroz', 'Papa', 'Aceite'],
    'Pescado frito con arroz': ['Pescado', 'Arroz', 'Aceite'],
    'Cerdo al jugo con papa': ['Cerdo', 'Papa', 'Cebolla', 'Ajo'],
  };

  /// Cantidad aproximada de cada insumo por cada 100 raciones (kg, o lt
  /// para el aceite). Sirve para precargar el menú al elegir un plato; la
  /// usuaria la ajusta antes de guardar. REVISAR con las cocineras.
  static const porCienRaciones = <String, double>{
    'Arroz': 10,
    'Fideos': 8,
    'Aceite': 1,
    'Azúcar': 1,
    'Sal': 0.3,
    'Huevos': 6,
    'Lenteja': 5,
    'Frijol': 5,
    'Arveja partida': 5,
    'Garbanzo': 5,
    'Papa': 9,
    'Cebolla': 2,
    'Tomate': 2.5,
    'Zanahoria': 3,
    'Ajo': 0.3,
    'Pollo': 6,
    'Carne de res': 5,
    'Pescado': 7,
    'Cerdo': 6,
  };

  /// Insumos de un plato con sus cantidades para [raciones], listos para el
  /// registro del menú. Usa la unidad del stock si se conoce y nunca pide
  /// más de lo que hay ([disponible]).
  static List<Map<String, dynamic>> cantidadesPara(
    List<String> insumos,
    num raciones, {
    Map<String, InsumoDisponible> stock = const {},
  }) {
    final r = <Map<String, dynamic>>[];
    for (final nombre in insumos) {
      final base = porCienRaciones[nombre] ?? 1.0;
      var cantidad = base * raciones / 100;
      final hay = stock[nombre];
      if (hay != null && hay.cantidad > 0 && cantidad > hay.cantidad) {
        cantidad = hay.cantidad;
      }
      cantidad = (cantidad * 10).round() / 10;
      if (cantidad <= 0) continue;
      r.add({
        'producto': nombre,
        'cantidad': cantidad,
        'unidad': hay?.unidad ?? (nombre == 'Aceite' ? 'lt' : 'kg'),
      });
    }
    return r;
  }

  /// Insumos que vencen en [dias] días o menos (semáforo rojo), del que
  /// vence antes al que vence después.
  static List<InsumoDisponible> porVencer(
    List<InsumoDisponible> stock, {
    int dias = 15,
  }) =>
      stock
          .where((i) => i.diasParaVencer != null && i.diasParaVencer! <= dias)
          .toList()
        ..sort((a, b) => a.diasParaVencer!.compareTo(b.diasParaVencer!));

  static String enDias(int dias) => _enDias(dias);

  /// Lo que falta para cubrir una receta se acepta si son solo condimentos.
  static const _opcionales = {'Ajo', 'Aceite'};

  static List<SugerenciaMenu> sugerir(
    List<InsumoDisponible> stock, {
    int maximo = 3,
  }) {
    final porNombre = {for (final i in stock) i.nombre: i};
    final candidatos = <({SugerenciaMenu s, double urgencia})>[];

    for (final receta in recetas.entries) {
      final faltan = receta.value
          .where((i) => !porNombre.containsKey(i) && !_opcionales.contains(i))
          .toList();
      if (faltan.isNotEmpty) continue;

      final usados = receta.value.where(porNombre.containsKey).toList();
      // Más urgencia cuanto antes vence: 1 / (días + 1).
      final urgencia = usados.fold<double>(0, (s, nombre) {
        final dias = porNombre[nombre]!.diasParaVencer;
        return s + (dias == null ? 0 : 1 / (dias + 1));
      });
      final proximo = usados
          .map((n) => porNombre[n]!)
          .where((i) => i.diasParaVencer != null)
          .fold<InsumoDisponible?>(
            null,
            (m, i) =>
                m == null || i.diasParaVencer! < m.diasParaVencer! ? i : m,
          );

      candidatos.add((
        s: SugerenciaMenu(
          plato: receta.key,
          insumos: usados,
          motivo: proximo == null
              ? 'Hay stock de todos los insumos.'
              : 'Usa ${proximo.nombre}, que vence '
                    '${_enDias(proximo.diasParaVencer!)}.',
          origen: OrigenSugerencia.reglas,
        ),
        urgencia: urgencia,
      ));
    }

    candidatos.sort((a, b) => b.urgencia.compareTo(a.urgencia));
    return candidatos.take(maximo).map((c) => c.s).toList();
  }

  static String _enDias(int dias) => switch (dias) {
    0 => 'hoy',
    1 => 'mañana',
    _ => 'en $dias días',
  };
}
