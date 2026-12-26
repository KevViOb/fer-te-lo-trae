/// Devuelve [fuente] sin sus comentarios, conservando los saltos de línea.
String sinComentarios(String fuente) {
  final StringBuffer salida = StringBuffer();
  _copiarCodigo(fuente, 0, salida, dentroDeInterpolacion: false);
  return salida.toString();
}

/// Copia código desde [inicio], descartando comentarios.
int _copiarCodigo(
  String fuente,
  int inicio,
  StringBuffer salida, {
  required bool dentroDeInterpolacion,
}) {
  int i = inicio;
  int llavesAbiertas = 0;

  while (i < fuente.length) {
    if (dentroDeInterpolacion) {
      if (fuente[i] == '{') {
        llavesAbiertas++;
      } else if (fuente[i] == '}') {
        if (llavesAbiertas == 0) {
          return i;
        }
        llavesAbiertas--;
      }
    }

    if (fuente.startsWith('//', i)) {
      while (i < fuente.length && fuente[i] != '\n') {
        i++;
      }
      continue;
    }

    if (fuente.startsWith('/*', i)) {
      i = _saltarBloque(fuente, i, salida);
      continue;
    }

    final int trasElTexto = _copiarTexto(fuente, i, salida);
    if (trasElTexto != i) {
      i = trasElTexto;
      continue;
    }

    salida.write(fuente[i]);
    i++;
  }

  return i;
}

/// Salta el comentario de bloque que empieza en [inicio], escribiendo solo sus saltos de línea.
int _saltarBloque(String fuente, int inicio, StringBuffer salida) {
  int profundidad = 0;
  int i = inicio;

  while (i < fuente.length) {
    if (fuente.startsWith('/*', i)) {
      profundidad++;
      i += 2;
      continue;
    }
    if (fuente.startsWith('*/', i)) {
      profundidad--;
      i += 2;
      if (profundidad == 0) {
        return i;
      }
      continue;
    }
    if (fuente[i] == '\n') {
      salida.write('\n');
    }
    i++;
  }

  return i;
}

/// Copia entero el literal de texto que empieza en [inicio] y devuelve la posición siguiente.
int _copiarTexto(String fuente, int inicio, StringBuffer salida) {
  int i = inicio;

  final bool crudo = fuente[i] == 'r' &&
      i + 1 < fuente.length &&
      (fuente[i + 1] == "'" || fuente[i + 1] == '"') &&
      !_esParteDeIdentificador(inicio > 0 ? fuente[inicio - 1] : ' ');
  if (crudo) {
    i++;
  }

  if (i >= fuente.length || (fuente[i] != "'" && fuente[i] != '"')) {
    return inicio;
  }

  final String comilla = fuente[i];
  final String triple = comilla * 3;
  final bool esTriple = fuente.startsWith(triple, i);
  final String cierre = esTriple ? triple : comilla;

  salida.write(fuente.substring(inicio, i + cierre.length));
  i += cierre.length;

  while (i < fuente.length) {
    if (!crudo && fuente[i] == r'\' && i + 1 < fuente.length) {
      salida.write(fuente.substring(i, i + 2));
      i += 2;
      continue;
    }

    if (fuente.startsWith(cierre, i)) {
      salida.write(cierre);
      return i + cierre.length;
    }

    if (!crudo && fuente.startsWith(r'${', i)) {
      salida.write(r'${');
      i = _copiarCodigo(fuente, i + 2, salida, dentroDeInterpolacion: true);
      if (i < fuente.length) {
        salida.write('}');
        i++;
      }
      continue;
    }

    if (!esTriple && fuente[i] == '\n') {
      return i;
    }

    salida.write(fuente[i]);
    i++;
  }

  return i;
}

bool _esParteDeIdentificador(String caracter) =>
    RegExp(r'[A-Za-z0-9_$]').hasMatch(caracter);
