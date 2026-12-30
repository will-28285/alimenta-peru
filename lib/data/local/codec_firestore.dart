import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Convierte datos de Firestore a JSON para guardarlos en SQLite, y de vuelta.
///
/// Las fechas se guardan como `{"__ts": milisegundos}` y vuelven como
/// [Timestamp], así los modelos leen igual un documento local que uno remoto.
/// Los [FieldValue] (p. ej. serverTimestamp) no se guardan: los pone el
/// servidor y llegan en la siguiente descarga.
class CodecFirestore {
  static const _claveTs = '__ts';

  static String codificar(Map<String, dynamic> data) =>
      jsonEncode(_aJson(data));

  static Map<String, dynamic> decodificar(String texto) =>
      Map<String, dynamic>.from(_deJson(jsonDecode(texto)) as Map);

  static Object? _aJson(Object? v) {
    if (v is Timestamp) return {_claveTs: v.millisecondsSinceEpoch};
    if (v is DateTime) return {_claveTs: v.millisecondsSinceEpoch};
    if (v is Map) {
      return {
        for (final e in v.entries)
          if (e.value is! FieldValue) e.key.toString(): _aJson(e.value),
      };
    }
    if (v is List) return [for (final x in v) _aJson(x)];
    if (v is double && (v.isNaN || v.isInfinite)) return null;
    return v;
  }

  static Object? _deJson(Object? v) {
    if (v is Map) {
      if (v.length == 1 && v[_claveTs] is int) {
        return Timestamp.fromMillisecondsSinceEpoch(v[_claveTs] as int);
      }
      return <String, dynamic>{
        for (final e in v.entries) e.key as String: _deJson(e.value),
      };
    }
    if (v is List) return [for (final x in v) _deJson(x)];
    return v;
  }
}
