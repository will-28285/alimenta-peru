import 'package:cloud_firestore/cloud_firestore.dart';

/// Pregunta del cuestionario TAM (Davis, 1989), adaptado al comedor.
class PreguntaTam {
  final String id;
  final String constructo;
  final String texto;
  const PreguntaTam(this.id, this.constructo, this.texto);
}

/// Modelo de Aceptación Tecnológica: cuatro constructos, escala Likert 1–5.
class Tam {
  static const utilidad = 'UP';
  static const facilidad = 'FUP';
  static const actitud = 'AU';
  static const intencion = 'IU';

  static const constructos = {
    utilidad: 'Utilidad percibida',
    facilidad: 'Facilidad de uso percibida',
    actitud: 'Actitud hacia el uso',
    intencion: 'Intención de uso',
  };

  static const escala = {
    1: 'Totalmente en desacuerdo',
    2: 'En desacuerdo',
    3: 'Ni de acuerdo ni en desacuerdo',
    4: 'De acuerdo',
    5: 'Totalmente de acuerdo',
  };

  static const preguntas = [
    PreguntaTam(
      'UP1',
      utilidad,
      'La app me ayuda a controlar el inventario del comedor más rápido.',
    ),
    PreguntaTam(
      'UP2',
      utilidad,
      'Con la app sé mejor cuánto queda de cada insumo.',
    ),
    PreguntaTam(
      'UP3',
      utilidad,
      'Las alertas me ayudan a que no falten insumos.',
    ),
    PreguntaTam(
      'UP4',
      utilidad,
      'La app ayuda a que se pierdan menos alimentos por vencimiento.',
    ),
    PreguntaTam('FUP1', facilidad, 'Aprender a usar la app fue fácil para mí.'),
    PreguntaTam(
      'FUP2',
      facilidad,
      'Es fácil registrar ingresos, salidas y menús en la app.',
    ),
    PreguntaTam(
      'FUP3',
      facilidad,
      'Los textos y botones de la app se entienden con claridad.',
    ),
    PreguntaTam(
      'FUP4',
      facilidad,
      'Puedo usar la app aunque no haya internet en el comedor.',
    ),
    PreguntaTam('AU1', actitud, 'Me gusta usar la app en el comedor.'),
    PreguntaTam('AU2', actitud, 'Usar la app es una buena idea.'),
    PreguntaTam('IU1', intencion, 'Pienso seguir usando la app.'),
    PreguntaTam(
      'IU2',
      intencion,
      'Recomendaría la app a otros comedores populares.',
    ),
  ];
}

class EncuestaTam {
  final String id;
  final String uid;
  final String rol;

  /// AAAA-MM: una respuesta por persona y mes (la última reemplaza).
  final String periodo;
  final Map<String, int> respuestas;
  final DateTime? fecha;

  const EncuestaTam({
    required this.id,
    required this.uid,
    required this.rol,
    required this.periodo,
    required this.respuestas,
    this.fecha,
  });

  /// Promedio de un constructo; null si no respondió ninguna de sus preguntas.
  double? promedio(String constructo) {
    final v = [
      for (final p in Tam.preguntas)
        if (p.constructo == constructo && respuestas[p.id] != null)
          respuestas[p.id]!,
    ];
    return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
  }

  double? get promedioGeneral {
    final v = respuestas.values.toList();
    return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
  }

  factory EncuestaTam.fromMap(String id, Map<String, dynamic> d) => EncuestaTam(
    id: id,
    uid: d['uid'] as String? ?? '',
    rol: d['rol'] as String? ?? '',
    periodo: d['periodo'] as String? ?? '',
    respuestas: {
      for (final e in ((d['respuestas'] as Map?) ?? const {}).entries)
        e.key as String: (e.value as num).toInt(),
    },
    fecha: d['fecha'] is Timestamp ? (d['fecha'] as Timestamp).toDate() : null,
  );
}
