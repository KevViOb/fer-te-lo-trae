// La prueba del ayudante del que dependen seis redes de arquitectura.
//
// **Por qué tiene prueba propia, y no es celo.** `sinComentarios` es lo único que separa «esta
// red vigila el código» de «esta red vigila el archivo». Si un día dejara de quitar una forma de
// comentario, las seis volverían a prohibir documentar el error que previenen —la **lección**— y
// **nada se pondría en rojo**: la suite entera seguiría en verde, porque hoy ningún archivo de
// `lib/` tiene un comentario que nombre lo prohibido. Un ayudante silencioso que deja de ayudar
// es exactamente la prueba que no puede fallar del **B-05**.
//
// **Los datos tienen la forma de los de producción**, no solo su tamaño: las dos interpolaciones
// con comillas adentro son las dos que `lib/` tiene de verdad, copiadas de
// `pantalla_de_facturas.dart` y de `numero_de_documento.dart`. Es la lección de la sesión 11, la
// del doble que usaba «Ana P.» donde va un UUID.

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

void main() {
  group('quita los comentarios', () {
    test('el de línea que empieza la línea', () {
      expect(sinComentarios('// DateTime.now(\nfinal a = 1;'), '\nfinal a = 1;');
    });

    test('el de documentación', () {
      expect(sinComentarios('/// habla por HttpClient\nclass A {}'), '\nclass A {}');
    });

    test('el que viene detrás de código, que es la mitad que faltaba', () {
      // Las tres copias que esta rama unificó descartaban líneas enteras, así que un comentario
      // pegado al final de una línea de código seguía prohibido. Es documentación igual.
      expect(
        sinComentarios('final a = reloj.ahora(); // antes esto era DateTime.now()'),
        'final a = reloj.ahora(); ',
      );
    });

    test('el de bloque, conservando sus saltos de línea', () {
      expect(sinComentarios('a;/* uno\ndos */b;'), 'a;\nb;');
    });

    test('el de bloque anidado, que Dart admite', () {
      expect(sinComentarios('a;/* fuera /* dentro */ todavía fuera */b;'), 'a;b;');
    });
  });

  group('no toca lo que está dentro de un literal de texto', () {
    test('un `//` dentro de comillas es un dato, no un comentario', () {
      expect(
        sinComentarios("const url = 'https://ejemplo.cr/a';"),
        "const url = 'https://ejemplo.cr/a';",
      );
    });

    test('la comilla escapada no cierra el literal', () {
      expect(
        sinComentarios(r"const s = 'no\'cierra'; // fuera"),
        r"const s = 'no\'cierra'; ",
      );
    });

    test('en un literal crudo la barra invertida no escapa nada', () {
      expect(sinComentarios(r"const s = r'a\'; // fuera"), r"const s = r'a\'; ");
    });

    test('un literal de tres comillas cruza saltos de línea', () {
      expect(sinComentarios("const s = '''a\n// b\nc'''; // fuera"),
          "const s = '''a\n// b\nc'''; ");
    });
  });

  group('la interpolación con comillas adentro no corta el literal antes de tiempo', () {
    test('la de `pantalla_de_facturas.dart`', () {
      const String real = "' · \${f.cliente ?? 'Sin cliente'}' // fuera";
      expect(sinComentarios(real), "' · \${f.cliente ?? 'Sin cliente'}' ");
    });

    test('la de `numero_de_documento.dart`', () {
      const String real =
          "'\${serie.prefijo}-\${valor.toString().padLeft(digitos, '0')}'; // fuera";
      expect(
        sinComentarios(real),
        "'\${serie.prefijo}-\${valor.toString().padLeft(digitos, '0')}'; ",
      );
    });

    test('un comentario dentro de la interpolación sí se quita', () {
      expect(sinComentarios("'\${a /* nota */}'"), "'\${a }'");
    });
  });

  test('los números de línea no se corren', () {
    const String fuente = 'a;\n// dos\n/* tres\ncuatro */\ncinco;';
    expect(sinComentarios(fuente).split('\n').length, fuente.split('\n').length);
  });
}
