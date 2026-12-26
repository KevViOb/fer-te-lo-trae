/// Los caracteres con que se escribe un secreto que alguien va a copiar a mano.
abstract final class AlfabetoSinConfusiones {
  /// Los diez dígitos y las letras, sin I, L, O ni U.
  static const String caracteres = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  static const int largoDelGrupo = 4;

  /// Escribe [azar] con [caracteres].
  static String desdeBytes(List<int> azar) {
    final StringBuffer texto = StringBuffer();
    int pendientes = 0;
    int cuantos = 0;
    for (final int byte in azar) {
      pendientes = (pendientes << 8) | (byte & 0xFF);
      cuantos += 8;
      while (cuantos >= 5) {
        cuantos -= 5;
        texto.write(caracteres[pendientes >> cuantos]);
        pendientes &= (1 << cuantos) - 1;
      }
    }
    return texto.toString();
  }

  /// Lo que se escribe a mano, llevado a la forma en que se deriva.
  static String normalizar(String escrito) => escrito
      .replaceAll(RegExp(r'[\s\-\u2010-\u2015\u2212]'), '')
      .toUpperCase()
      .replaceAll('O', '0')
      .replaceAll(RegExp('[IL]'), '1');

  /// En grupos de cuatro separados por guiones, como se le muestra a la persona.
  static String enGrupos(String texto) => <String>[
        for (int i = 0; i < texto.length; i += largoDelGrupo)
          texto.substring(i, i + largoDelGrupo),
      ].join('-');
}
