import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/models/beneficiario_model.dart';
import 'package:alimentaperu_app/data/services/beneficiario_service.dart';

/// RF-06: padrón de beneficiarios con control de DNI duplicado.
class PadronBeneficiariosViewModel extends ChangeNotifier {
  PadronBeneficiariosViewModel(this._beneficiarios);

  final BeneficiarioService _beneficiarios;

  bool _guardando = false;
  bool get guardando => _guardando;

  Stream<List<BeneficiarioModel>> padronStream() =>
      _beneficiarios.padronStream();

  /// Filtra por nombre, apellido o DNI (sin distinguir mayúsculas).
  static List<BeneficiarioModel> filtrar(
    List<BeneficiarioModel> lista,
    String texto,
  ) {
    final t = texto.trim().toLowerCase();
    if (t.isEmpty) return lista;
    return lista
        .where(
          (b) =>
              b.nombreCompleto.toLowerCase().contains(t) || b.dni.contains(t),
        )
        .toList();
  }

  static const mensajeConsentimiento =
      'Marca que la persona aceptó el uso de sus datos.';

  /// Crea o actualiza. Retorna el mensaje de error, o null si se guardó.
  /// Un registro nuevo exige [consentimiento] (Ley N.° 29733).
  Future<String?> guardar({
    String? dniOriginal,
    required String dni,
    required String nombres,
    required String apellidos,
    required String? categoria,
    bool consentimiento = false,
  }) async {
    final error = BeneficiarioModel.validar(
      dni: dni,
      nombres: nombres,
      apellidos: apellidos,
      categoria: categoria,
    );
    if (error != null) return error;
    if (dniOriginal == null && !consentimiento) return mensajeConsentimiento;
    final b = BeneficiarioModel(
      dni: dni.trim(),
      nombres: nombres,
      apellidos: apellidos,
      categoria: categoria!,
    );
    return _ejecutar(() async {
      if (dniOriginal == null) {
        await _beneficiarios.crear(b);
      } else {
        await _beneficiarios.actualizar(dniOriginal, b);
      }
      return null;
    });
  }

  Future<String?> eliminar(String dni) => _ejecutar(() async {
    await _beneficiarios.eliminar(dni);
    return null;
  });

  /// Agrega al padrón a los comensales registrados en la app que aún no
  /// están (solo admin, firestore.rules). Sin avisos ni errores: se llama al
  /// abrir el padrón y las raciones servidas. Devuelve cuántos agregó.
  Future<int> importarSilencioso() async {
    try {
      return await _beneficiarios.importarDesdeUsuarios().timeout(
        const Duration(seconds: 15),
      );
    } catch (_) {
      return 0;
    }
  }

  /// Mientras el padrón está abierto, suma a cada comensal que se registra
  /// en la app. Emite cuántos agregó en cada cambio.
  Stream<int> importacionesEnVivo() => _beneficiarios
      .comensalesStream()
      .handleError((Object _) {})
      .asyncMap((_) => importarSilencioso());

  /// Importa del padrón anterior. Retorna el mensaje para la usuaria.
  Future<String> importarPadronAnterior() async {
    String? resultado;
    final error = await _ejecutar(() async {
      final n = await _beneficiarios.importarDesdeUsuarios();
      resultado = switch (n) {
        0 => 'Todos los comensales registrados ya están en el padrón.',
        1 => 'Se agregó 1 comensal al padrón. Revisa su categoría.',
        _ => 'Se agregaron $n comensales al padrón. Revisa su categoría.',
      };
      return null;
    });
    return error ?? resultado!;
  }

  Future<String?> _ejecutar(Future<String?> Function() accion) async {
    _guardando = true;
    notifyListeners();
    try {
      return await accion();
    } on DniDuplicadoException catch (e) {
      return e.toString();
    } catch (_) {
      return 'No se pudo guardar. Revisa la conexión e intenta de nuevo.';
    } finally {
      _guardando = false;
      notifyListeners();
    }
  }
}
