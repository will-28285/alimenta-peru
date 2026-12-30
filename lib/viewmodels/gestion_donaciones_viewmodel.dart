import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/models/donacion_model.dart';
import 'package:alimentaperu_app/data/services/donacion_service.dart';

class GestionDonacionesViewModel extends ChangeNotifier {
  GestionDonacionesViewModel(this._donaciones);

  final DonacionService _donaciones;

  Stream<List<DonacionModel>> pendientesStream() =>
      _donaciones.pendientesStream();

  /// Retorna el mensaje de error, o null si se ingresó al inventario.
  Future<String?> validar(String donacionId) async {
    try {
      await _donaciones.validarEIngresarInventario(donacionId);
      return null;
    } on DonacionYaProcesadaException catch (e) {
      return e.toString();
    } catch (_) {
      return 'No se pudo ingresar. Revisa la conexión.';
    }
  }
}
