import 'package:cloud_firestore/cloud_firestore.dart';

/// Insumo usado en un menú.
class InsumoMenu {
  final String producto;
  final num cantidad;
  final String unidad;

  const InsumoMenu({
    required this.producto,
    required this.cantidad,
    required this.unidad,
  });
}

/// Menú registrado, para el historial del registro de menús.
class MenuRegistradoModel {
  final String id;
  final String plato;
  final DateTime? fecha;
  final List<InsumoMenu> insumos;
  final String cocinera;
  final num raciones;

  /// Lo que no alcanzó al sincronizar: otro teléfono usó ese stock antes.
  final List<InsumoMenu> faltantes;

  /// Registrado en el teléfono y aún sin confirmar por la nube.
  final bool pendiente;

  const MenuRegistradoModel({
    required this.id,
    required this.plato,
    required this.fecha,
    required this.insumos,
    this.cocinera = '',
    this.raciones = 0,
    this.faltantes = const [],
    this.pendiente = false,
  });

  factory MenuRegistradoModel.fromFirestore(DocumentSnapshot doc) =>
      MenuRegistradoModel.fromMap(
        doc.id,
        doc.data() as Map<String, dynamic>? ?? {},
      );

  factory MenuRegistradoModel.fromMap(
    String id,
    Map<String, dynamic> d, {
    bool pendiente = false,
  }) {
    return MenuRegistradoModel(
      id: id,
      plato: d['plato']?.toString() ?? 'Menú',
      fecha: d['fecha'] is Timestamp
          ? (d['fecha'] as Timestamp).toDate()
          : null,
      insumos: _insumos(d['insumos']),
      cocinera: d['cocinera']?.toString() ?? '',
      raciones: (d['raciones'] as num?) ?? 0,
      faltantes: _insumos(d['faltantes']),
      pendiente: pendiente,
    );
  }

  static List<InsumoMenu> _insumos(Object? lista) => [
    for (final raw in (lista as List?) ?? const [])
      if (raw is Map)
        InsumoMenu(
          producto: raw['producto']?.toString() ?? '',
          cantidad: (raw['cantidad'] as num?) ?? 0,
          unidad: raw['unidad']?.toString() ?? 'kg',
        ),
  ];
}

/// Una fila del reporte de salidas: insumo usado en un menú o salida
/// extraordinaria (merma, transferencia, ajuste).
class SalidaRegistro {
  final DateTime hora;
  final String producto;
  final num cantidad;
  final String unidad;
  final String motivo;
  final bool esExtraordinaria;

  const SalidaRegistro({
    required this.hora,
    required this.producto,
    required this.cantidad,
    required this.unidad,
    required this.motivo,
    required this.esExtraordinaria,
  });
}
