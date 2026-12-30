import 'package:cloud_firestore/cloud_firestore.dart';

/// Categorías de vulnerabilidad del padrón (RF-06).
/// Ajustar esta lista si la tesis define otras.
class CategoriaVulnerabilidad {
  static const ninoMenor5 = 'Niño o niña menor de 5 años';
  static const gestanteLactante = 'Gestante o madre lactante';
  static const adultoMayor = 'Adulto mayor';
  static const discapacidad = 'Persona con discapacidad';
  static const tbc = 'Paciente con TBC';
  static const pobrezaExtrema = 'Pobreza extrema';

  /// Solo para personas importadas del padrón anterior, que no la tenían.
  static const porEvaluar = 'Por evaluar';

  static const elegibles = [
    ninoMenor5,
    gestanteLactante,
    adultoMayor,
    discapacidad,
    tbc,
    pobrezaExtrema,
  ];

  static const todas = [...elegibles, porEvaluar];
}

class BeneficiarioModel {
  /// El DNI es también el id del documento: no puede haber duplicados.
  final String dni;
  final String nombres;
  final String apellidos;
  final String categoria;

  /// Día (AAAAMMDD, hora de Lima) de la última entrega y raciones de ese día.
  final int diaEntrega;
  final int racionesEntregadas;

  const BeneficiarioModel({
    required this.dni,
    required this.nombres,
    required this.apellidos,
    required this.categoria,
    this.diaEntrega = 0,
    this.racionesEntregadas = 0,
  });

  String get nombreCompleto => '$nombres $apellidos'.trim();

  int racionesDelDia(int dia) => diaEntrega == dia ? racionesEntregadas : 0;

  static final _dniValido = RegExp(r'^\d{8}$');

  /// Mensaje para la usuaria, o null si los datos son válidos.
  static String? validar({
    required String dni,
    required String nombres,
    required String apellidos,
    required String? categoria,
  }) {
    if (!_dniValido.hasMatch(dni.trim())) {
      return 'El DNI debe tener 8 números.';
    }
    if (nombres.trim().isEmpty) return 'Escribe los nombres.';
    if (apellidos.trim().isEmpty) return 'Escribe los apellidos.';
    if (categoria == null ||
        !CategoriaVulnerabilidad.todas.contains(categoria)) {
      return 'Elige la categoría de vulnerabilidad.';
    }
    return null;
  }

  factory BeneficiarioModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return BeneficiarioModel(
      dni: doc.id,
      nombres: data['nombres'] as String? ?? '',
      apellidos: data['apellidos'] as String? ?? '',
      categoria:
          data['categoria'] as String? ?? CategoriaVulnerabilidad.porEvaluar,
      diaEntrega: (data['diaEntrega'] as num?)?.toInt() ?? 0,
      racionesEntregadas: (data['racionesEntregadas'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> datosPersonales() => {
    'dni': dni.trim(),
    'nombres': nombres.trim(),
    'apellidos': apellidos.trim(),
    'categoria': categoria,
  };
}
