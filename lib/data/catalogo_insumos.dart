/// Catálogo único de insumos. Antes cada pantalla tenía su propia lista y los
/// nombres no coincidían ("Aceite" / "Aceite vegetal"), con lo que FIFO no
/// encontraba los lotes. Todas las pantallas deben usar esta lista.
class CatalogoInsumos {
  static const porCategoria = <String, List<String>>{
    'Abarrotes': ['Arroz', 'Fideos', 'Aceite', 'Azúcar', 'Sal', 'Huevos'],
    'Menestras': ['Lenteja', 'Frijol', 'Arveja partida', 'Garbanzo'],
    'Verduras': ['Papa', 'Cebolla', 'Tomate', 'Zanahoria', 'Ajo'],
    'Carnes': ['Pollo', 'Carne de res', 'Pescado', 'Cerdo'],
  };

  static const unidades = ['kg', 'lt', 'unid', 'sacos'];

  /// Nombres antiguos que ya existen en Firestore → nombre del catálogo.
  static const _alias = <String, String>{
    'Aceite vegetal': 'Aceite',
    'Frejol': 'Frijol',
    'Res': 'Carne de res',
  };

  static List<String> get categorias => porCategoria.keys.toList();

  /// Categoría del insumo en el catálogo; `Otros` si no está.
  static String categoriaDe(String nombre) {
    final n = normalizar(nombre);
    for (final e in porCategoria.entries) {
      if (e.value.contains(n)) return e.key;
    }
    return otros;
  }

  static const otros = 'Otros';

  /// Nombre único del insumo, aunque se haya escrito distinto: sin
  /// importar mayúsculas, espacios, tildes ni plural ("arroz ", "ARROZ",
  /// "azucar", "papas"), con los nombres antiguos ("Frejol") y con un error
  /// de una o dos letras ("Arros", "Cebola"). Un nombre que no está en el
  /// catálogo solo se limpia (espacios y mayúscula inicial): "quinua" →
  /// "Quinua", "Aceite Primor" queda igual.
  static String normalizar(String nombre) {
    final limpio = nombre.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (limpio.isEmpty) return limpio;
    final alias = _alias[limpio];
    if (alias != null) return alias;
    final clave = _clave(limpio);
    return _indice[clave] ??
        _indice[_singular(clave)] ??
        _parecido(clave) ??
        _parecido(_singular(clave)) ??
        limpio[0].toUpperCase() + limpio.substring(1);
  }

  /// Minúsculas y sin tildes, para comparar.
  static String _clave(String s) {
    const con = 'áéíóúüàèìòù';
    const sin = 'aeiouuaeiou';
    final b = StringBuffer();
    for (final r in s.toLowerCase().runes) {
      final c = String.fromCharCode(r);
      final i = con.indexOf(c);
      b.write(i < 0 ? c : sin[i]);
    }
    return b.toString();
  }

  /// "papas" → "papa", "frejoles" → "frejol", "lentejas" → "lenteja".
  static String _singular(String clave) {
    if (clave.endsWith('es') && clave.length > 4) {
      final sinEs = clave.substring(0, clave.length - 2);
      if (_indice.containsKey(sinEs)) return sinEs;
    }
    if (clave.endsWith('s') && clave.length > 3) {
      return clave.substring(0, clave.length - 1);
    }
    return clave;
  }

  static final Map<String, String> _indice = {
    for (final lista in porCategoria.values)
      for (final n in lista) _clave(n): n,
    for (final e in _alias.entries) _clave(e.key): e.value,
  };

  /// El nombre del catálogo más parecido, si empieza con la misma letra y
  /// la diferencia es de una letra (5 a 7 letras) o dos (8 o más), sin
  /// empate. Los nombres cortos ("Sal", "Ajo", "Pasa") solo se aceptan
  /// exactos, para no confundir productos distintos.
  static String? _parecido(String clave) {
    if (clave.length < 5) return null;
    final maximo = clave.length < 8 ? 1 : 2;
    String? mejor;
    var mejorDist = maximo + 1;
    var empate = false;
    for (final e in _indice.entries) {
      if (e.key[0] != clave[0]) continue;
      if ((e.key.length - clave.length).abs() > maximo) continue;
      final d = _distancia(clave, e.key, maximo);
      if (d < mejorDist) {
        mejorDist = d;
        mejor = e.value;
        empate = false;
      } else if (d == mejorDist && e.value != mejor) {
        empate = true;
      }
    }
    return mejorDist <= maximo && !empate ? mejor : null;
  }

  /// Distancia de edición (Levenshtein), cortada en [tope] + 1.
  static int _distancia(String a, String b, int tope) {
    var previa = List<int>.generate(b.length + 1, (j) => j);
    for (var i = 1; i <= a.length; i++) {
      final fila = List<int>.filled(b.length + 1, 0)..[0] = i;
      var minFila = fila[0];
      for (var j = 1; j <= b.length; j++) {
        final costo = a[i - 1] == b[j - 1] ? 0 : 1;
        fila[j] = [
          previa[j] + 1,
          fila[j - 1] + 1,
          previa[j - 1] + costo,
        ].reduce((x, y) => x < y ? x : y);
        if (fila[j] < minFila) minFila = fila[j];
      }
      if (minFila > tope) return tope + 1;
      previa = fila;
    }
    return previa[b.length];
  }

  /// Nombre del catálogo más sus alias, para consultar lotes antiguos.
  static List<String> nombresEquivalentes(String nombre) {
    final canonico = normalizar(nombre);
    return [
      canonico,
      for (final e in _alias.entries)
        if (e.value == canonico) e.key,
    ];
  }
}
