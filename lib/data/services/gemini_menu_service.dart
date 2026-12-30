import 'dart:convert';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:alimentaperu_app/data/algorithm/motor_reglas_menu.dart';

/// Generador de menús con IA. Interfaz para poder usar dobles en pruebas.
abstract class GeneradorMenuIA {
  Future<List<SugerenciaMenu>> sugerir(List<InsumoDisponible> stock);
}

/// RF-05 con Gemini mediante Firebase AI Logic: la clave de la API queda en
/// los servidores de Firebase, no en la app ni en el repositorio.
class GeminiMenuService implements GeneradorMenuIA {
  GeminiMenuService({GenerativeModel? modelo}) : _modelo = modelo;

  /// Modelo vigente más rápido (verificado en ai.google.dev, oct. 2026).
  static const nombreModelo = 'gemini-3.5-flash-lite';

  GenerativeModel? _modelo;

  GenerativeModel get _model =>
      _modelo ??= FirebaseAI.googleAI().generativeModel(
        model: nombreModelo,
        systemInstruction: Content.system(
          'Eres nutricionista de un comedor popular de Villa El Salvador '
          '(Lima, Perú). Propones platos peruanos sencillos y económicos '
          'para muchas personas, usando solo los insumos disponibles.',
        ),
        generationConfig: GenerationConfig(
          temperature: 0.4,
          maxOutputTokens: 600,
          responseMimeType: 'application/json',
          responseSchema: Schema.array(
            maxItems: 3,
            items: Schema.object(
              properties: {
                'plato': Schema.string(),
                'insumos': Schema.array(items: Schema.string()),
                'motivo': Schema.string(),
              },
            ),
          ),
        ),
      );

  static String prompt(List<InsumoDisponible> stock) {
    final lineas = stock
        .map(
          (i) =>
              '- ${i.nombre}: ${_num(i.cantidad)} ${i.unidad}'
              '${i.diasParaVencer == null ? '' : ', vence en ${i.diasParaVencer} días'}',
        )
        .join('\n');
    return 'Insumos disponibles hoy:\n$lineas\n\n'
        'Sugiere hasta 3 platos para el almuerzo. Prioriza los insumos que '
        'vencen antes. En "insumos" usa exactamente los nombres de la lista. '
        'En "motivo" explica en una frase corta qué insumo próximo a vencer '
        'aprovecha.';
  }

  @override
  Future<List<SugerenciaMenu>> sugerir(List<InsumoDisponible> stock) async {
    final respuesta = await _model.generateContent([
      Content.text(prompt(stock)),
    ]);
    return interpretar(respuesta.text ?? '', stock);
  }

  /// Convierte la respuesta JSON y descarta platos con insumos inventados.
  static List<SugerenciaMenu> interpretar(
    String json,
    List<InsumoDisponible> stock,
  ) {
    final disponibles = {for (final i in stock) i.nombre.toLowerCase(): i};
    final datos = jsonDecode(json);
    if (datos is! List) throw const FormatException('Se esperaba una lista');

    final sugerencias = <SugerenciaMenu>[];
    for (final item in datos) {
      if (item is! Map) continue;
      final plato = item['plato']?.toString().trim() ?? '';
      final insumos = [
        for (final i in (item['insumos'] as List?) ?? const [])
          i.toString().trim(),
      ];
      if (plato.isEmpty || insumos.isEmpty) continue;
      if (!insumos.every((i) => disponibles.containsKey(i.toLowerCase()))) {
        continue;
      }
      sugerencias.add(
        SugerenciaMenu(
          plato: plato,
          insumos: [
            for (final i in insumos) disponibles[i.toLowerCase()]!.nombre,
          ],
          motivo: item['motivo']?.toString().trim() ?? '',
          origen: OrigenSugerencia.ia,
        ),
      );
    }
    return sugerencias;
  }

  static String _num(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}
