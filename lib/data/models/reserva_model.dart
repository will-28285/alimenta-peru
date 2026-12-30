import 'package:cloud_firestore/cloud_firestore.dart';

class ReservaModel {
  final String id;
  final String plato;
  final String fecha;
  final int cantidad;

  const ReservaModel({
    required this.id,
    required this.plato,
    required this.fecha,
    this.cantidad = 1,
  });

  factory ReservaModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return ReservaModel(
      id: doc.id,
      plato: data['menu'] as String? ?? 'Menú',
      fecha: data['fecha'] as String? ?? '',
      cantidad: (data['cantidad'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Menú del día visto por el comensal.
class MenuDelDia {
  final String id;
  final String plato;

  /// Raciones que quedan por reservar.
  final int raciones;

  /// Raciones reservadas por los comensales (RF-08).
  final int reservadas;

  /// Platos cocinados al registrar el menú (null en menús antiguos).
  final int? preparadas;

  const MenuDelDia({
    required this.id,
    required this.plato,
    required this.raciones,
    this.reservadas = 0,
    this.preparadas,
  });

  factory MenuDelDia.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return MenuDelDia(
      id: doc.id,
      plato: data['plato'] as String? ?? 'Menú del día',
      raciones: (data['raciones'] as num?)?.toInt() ?? 0,
      reservadas: (data['reservadas'] as num?)?.toInt() ?? 0,
      preparadas: (data['preparadas'] as num?)?.toInt(),
    );
  }
}

/// Comensal que reservó raciones hoy (para la pantalla de raciones).
class ReservaDelDia {
  final String uid;
  final String nombre;
  final String dni;

  /// Raciones reservadas hoy (máximo 2).
  final int cantidad;

  /// Último menú que reservó.
  final String menuId;

  const ReservaDelDia({
    required this.uid,
    required this.nombre,
    required this.dni,
    required this.cantidad,
    required this.menuId,
  });

  factory ReservaDelDia.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>? ?? {};
    final nombre = '${d['nombre'] ?? ''} ${d['apellido'] ?? ''}'.trim();
    return ReservaDelDia(
      uid: doc.id,
      nombre: nombre.isEmpty ? (d['email'] as String? ?? 'Comensal') : nombre,
      dni: (d['dni'] ?? '').toString(),
      cantidad: (d['conteoReservas'] as num?)?.toInt() ?? 0,
      menuId: d['ultimoMenuReservado'] as String? ?? '',
    );
  }
}
