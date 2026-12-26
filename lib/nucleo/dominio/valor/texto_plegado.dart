/// Cuándo dos textos escritos a mano son el mismo.
library;

const Map<String, String> _equivalencias = <String, String>{
  'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u',
  'à': 'a', 'è': 'e', 'ì': 'i', 'ò': 'o', 'ù': 'u',
  'â': 'a', 'ê': 'e', 'î': 'i', 'ô': 'o', 'û': 'u',
};

/// El texto como se compara.
String plegado(String texto) {
  final StringBuffer plegado = StringBuffer();
  for (final String letra in texto.toLowerCase().split('')) {
    plegado.write(_equivalencias[letra] ?? letra);
  }
  return plegado.toString();
}
