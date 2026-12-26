/// Lo que se ve de un texto escrito a mano.
library;

/// Controles (menos el tabulador y los saltos, que cuentan como espacio), marcas de dirección y
/// caracteres de ancho cero.
final RegExp _quitados = RegExp(r'[\u0000-\u0008\u000E-\u001F\u007F-\u009F'
    r'\u061C\u200B\u200E\u200F\u202A-\u202E\u2066-\u2069\u206A-\u206F\uFEFF]');

/// Lo que queda pero solo no muestra nada.
final RegExp _nadaVisible = RegExp(
  r'^[\s\u00AD\u034F\u115F\u1160\u180E\u200C\u200D\u2060-\u2064\u2800\u3164'
  r'\uFE00-\uFE0F\uFFA0\uFFF9-\uFFFB\u{E0000}-\u{E007F}]*$',
  unicode: true,
);

/// Si [caracter] es de los que se quitan de cualquier texto.
bool seQuita(String caracter) => _quitados.hasMatch(caracter);

/// Si [texto] no muestra nada por sí solo.
bool noMuestraNada(String texto) => _nadaVisible.hasMatch(texto);

/// [texto] sin lo que no se ve y con los extremos recortados.
String soloLoVisible(String texto) {
  final String limpio = texto.replaceAll(_quitados, '').trim();
  return _nadaVisible.hasMatch(limpio) ? '' : limpio;
}
