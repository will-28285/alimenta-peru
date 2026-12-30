import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:alimentaperu_app/data/collections.dart';
import 'package:alimentaperu_app/data/models/beneficiario_model.dart';

class DniDuplicadoException implements Exception {
  const DniDuplicadoException(this.dni);
  final String dni;

  @override
  String toString() => 'Ya existe un beneficiario con DNI $dni.';
}

/// Padrón de beneficiarios y raciones servidas (RF-06).
class BeneficiarioService {
  BeneficiarioService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Texto para el dato que la persona no llenó al registrarse.
  static const porCompletar = 'Por completar';

  CollectionReference get _col => _db.collection(Collections.beneficiarios);

  Stream<List<BeneficiarioModel>> padronStream() {
    return _col
        .orderBy('apellidos')
        .snapshots()
        .map((s) => s.docs.map(BeneficiarioModel.fromFirestore).toList());
  }

  /// Crea el registro. El DNI es el id del documento y se verifica dentro de
  /// una transacción: dos registros simultáneos del mismo DNI no pasan.
  /// Guarda la aceptación del uso de datos (Ley N.° 29733) con su fecha: el
  /// ViewModel la exige antes de llamar y las reglas de Firestore también.
  Future<void> crear(BeneficiarioModel b) {
    final ref = _col.doc(b.dni.trim());
    return _db.runTransaction((tx) async {
      if ((await tx.get(ref)).exists) throw DniDuplicadoException(b.dni);
      tx.set(ref, {
        ...b.datosPersonales(),
        'fecha_registro': FieldValue.serverTimestamp(),
        'consentimiento_datos': true,
        'consentimiento_fecha': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Actualiza los datos. Si cambia el DNI, mueve el registro al nuevo id
  /// (las entregas anteriores quedan en el DNI antiguo como historial).
  Future<void> actualizar(String dniOriginal, BeneficiarioModel b) {
    final nuevo = b.dni.trim();
    if (nuevo == dniOriginal) {
      return _col.doc(nuevo).update(b.datosPersonales());
    }
    return _db.runTransaction((tx) async {
      final viejoRef = _col.doc(dniOriginal);
      final nuevoRef = _col.doc(nuevo);
      final viejo = await tx.get(viejoRef);
      if ((await tx.get(nuevoRef)).exists) throw DniDuplicadoException(nuevo);
      final datos = viejo.data() as Map<String, dynamic>? ?? {};
      tx.set(nuevoRef, {...datos, ...b.datosPersonales()});
      tx.delete(viejoRef);
    });
  }

  Future<void> eliminar(String dni) => _col.doc(dni).delete();

  /// Registra cuántas raciones recibió hoy. Funciona sin conexión: la
  /// escritura queda en la cola de Firestore.
  Future<void> registrarRaciones({
    required String dni,
    required int cantidad,
    required int dia,
    required String usuarioId,
  }) {
    final ref = _col.doc(dni);
    final batch = _db.batch();
    batch.update(ref, {'diaEntrega': dia, 'racionesEntregadas': cantidad});
    batch.set(ref.collection(Collections.entregas).doc('$dia'), {
      'dia': dia,
      'cantidad': cantidad,
      'registrado_por': usuarioId,
      'fecha': FieldValue.serverTimestamp(),
    });
    return batch.commit();
  }

  /// Avisa cada vez que cambia la lista de comensales registrados en la app
  /// (alguien nuevo se registra o completa su perfil).
  Stream<int> comensalesStream() => _db
      .collection(Collections.usuarios)
      .where('rol', isEqualTo: 'comensal')
      .snapshots()
      .map((s) => s.size);

  /// Copia al padrón las personas registradas antes como comensales en
  /// `usuarios`. No borra ni modifica nada; omite DNI inválidos o ya
  /// registrados. Devuelve cuántas se importaron.
  Future<int> importarDesdeUsuarios() async {
    final usuarios = await _db
        .collection(Collections.usuarios)
        .where('rol', isEqualTo: 'comensal')
        .get();
    final existentes = (await _col.get()).docs.map((d) => d.id).toSet();

    final nuevos = <String, Map<String, dynamic>>{};
    for (final u in usuarios.docs) {
      final data = u.data();
      final dni = (data['dni'] ?? '').toString().trim();
      if (!RegExp(r'^\d{8}$').hasMatch(dni) ||
          existentes.contains(dni) ||
          nuevos.containsKey(dni)) {
        continue;
      }
      final nombres = (data['nombre'] ?? '').toString().trim();
      final apellidos = (data['apellido'] ?? '').toString().trim();
      if (nombres.isEmpty && apellidos.isEmpty) continue;
      // Las reglas exigen nombres y apellidos: lo que falte queda para que el
      // admin lo complete, sin frenar al resto.
      nuevos[dni] = {
        'dni': dni,
        'nombres': nombres.isEmpty ? porCompletar : nombres,
        'apellidos': apellidos.isEmpty ? porCompletar : apellidos,
        'categoria': CategoriaVulnerabilidad.porEvaluar,
        'importado_de': u.id,
        'fecha_registro': FieldValue.serverTimestamp(),
      };
    }

    var importados = 0;
    final pendientes = nuevos.entries.toList();
    // Firestore admite hasta 500 escrituras por lote.
    for (var i = 0; i < pendientes.length; i += 450) {
      final grupo = pendientes.skip(i).take(450).toList();
      final batch = _db.batch();
      for (final e in grupo) {
        batch.set(_col.doc(e.key), e.value);
      }
      try {
        await batch.commit();
        importados += grupo.length;
      } on FirebaseException {
        // Un registro rechazado no debe dejar fuera a los demás.
        for (final e in grupo) {
          try {
            await _col.doc(e.key).set(e.value);
            importados++;
          } on FirebaseException {
            continue;
          }
        }
      }
    }
    return importados;
  }
}
