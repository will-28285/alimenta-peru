import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:alimentaperu_app/data/collections.dart';

class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  /// GoogleSignIn se inicializa una sola vez por proceso.
  static Future<void>? _googleListo;

  User? get currentUser => _auth.currentUser;
  String? get currentUid => _auth.currentUser?.uid;

  Future<UserCredential> signIn(String email, String password) {
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password.trim(),
    );
  }

  /// Abre el selector de cuentas de Google e inicia sesión en Firebase.
  /// Devuelve null si el usuario cierra el selector.
  Future<UserCredential?> signInWithGoogle() async {
    final google = GoogleSignIn.instance;
    await (_googleListo ??= google.initialize());
    final GoogleSignInAccount cuenta;
    try {
      cuenta = await google.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
    final credencial = GoogleAuthProvider.credential(
      idToken: cuenta.authentication.idToken,
    );
    return _auth.signInWithCredential(credencial);
  }

  /// Pregunta al servidor con un tiempo máximo; sin red (o si tarda) usa la
  /// copia del teléfono, así la app abre igual sin conexión.
  Future<String?> getRol(String uid) async {
    final ref = _db.collection(Collections.usuarios).doc(uid);
    DocumentSnapshot doc;
    try {
      doc = await ref.get().timeout(const Duration(seconds: 4));
    } catch (_) {
      doc = await ref.get(const GetOptions(source: Source.cache));
    }
    if (!doc.exists) return null;
    final data = doc.data() as Map<String, dynamic>;
    return (data['rol'] ?? 'comensal').toString();
  }

  Future<UserCredential> registrar({
    required String email,
    required String password,
    required String nombre,
    required String apellido,
    required String dni,
    required int edad,
    required String? comedor,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password.trim(),
    );

    await crearPerfil(
      uid: credential.user!.uid,
      email: email,
      nombre: nombre,
      apellido: apellido,
      dni: dni,
      edad: edad,
      comedor: comedor,
    );

    return credential;
  }

  /// Documento del usuario en `usuarios`, siempre como comensal.
  /// Solo se llama cuando la persona aceptó el uso de sus datos (Ley
  /// N.° 29733): lo valida el ViewModel y lo exigen las reglas de Firestore.
  Future<void> crearPerfil({
    required String uid,
    required String email,
    required String nombre,
    required String apellido,
    required String dni,
    required int edad,
    required String? comedor,
  }) {
    return _db.collection(Collections.usuarios).doc(uid).set({
      'nombre': nombre.trim(),
      'apellido': apellido.trim(),
      'dni': dni.trim(),
      'edad': edad,
      'email': email.trim(),
      'comedor': comedor,
      'rol': 'comensal',
      'fecha_registro': FieldValue.serverTimestamp(),
      'consentimiento_datos': true,
      'consentimiento_fecha': FieldValue.serverTimestamp(),
    });
  }

  Future<void> sendPasswordReset(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> signOut() async {
    // Sin esto, el siguiente ingreso con Google reusa la misma cuenta sin
    // mostrar el selector.
    if (_googleListo != null) await GoogleSignIn.instance.signOut();
    await _auth.signOut();
  }
}
