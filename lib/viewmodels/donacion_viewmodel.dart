import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/models/donacion_model.dart';
import 'package:alimentaperu_app/data/algorithm/validacion_lote.dart';
import 'package:alimentaperu_app/data/services/auth_service.dart';
import 'package:alimentaperu_app/data/services/donacion_service.dart';

class DonacionViewModel extends ChangeNotifier {
  DonacionViewModel(this._donaciones, this._auth);

  final DonacionService _donaciones;
  final AuthService _auth;

  String get uid => _auth.currentUid ?? '';

  Stream<List<DonacionModel>> historialStream() {
    if (uid.isEmpty) return const Stream.empty();
    return _donaciones.porDonanteStream(uid);
  }

  static const procedenciaComensal = 'Donación de comensal';

  /// Valida los datos de la donación (RF-02). Null si son válidos.
  String? validar({
    required String? productoNombre,
    required double? cantidadDonada,
    required String? unidad,
    required DateTime? fechaVencimiento,
  }) {
    return ValidacionLote.validar(
      insumo: productoNombre,
      cantidad: cantidadDonada,
      unidad: unidad,
      procedencia: procedenciaComensal,
      fechaVencimiento: fechaVencimiento,
    );
  }

  /// Retorna el mensaje de error, o null si se registró.
  Future<String?> registrarDonacion({
    required String? productoNombre,
    required double? cantidadDonada,
    required String? unidad,
    required String? categoria,
    required DateTime? fechaVencimiento,
  }) async {
    final error = validar(
      productoNombre: productoNombre,
      cantidadDonada: cantidadDonada,
      unidad: unidad,
      fechaVencimiento: fechaVencimiento,
    );
    if (error != null) return error;
    if (categoria == null) return 'Elige la categoría.';
    if (uid.isEmpty) return 'Sesión no válida. Vuelve a ingresar.';

    try {
      await _donaciones.registrar(
        donanteId: uid,
        productoNombre: productoNombre!,
        cantidadDonada: cantidadDonada!,
        unidad: unidad!,
        categoria: categoria,
        fechaVencimiento: fechaVencimiento!,
        procedencia: procedenciaComensal,
      );
      return null;
    } catch (e) {
      debugPrint('Error al registrar: $e');
      return 'No se pudo registrar la donación. Intenta de nuevo.';
    }
  }
}
