import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';

import 'sin_comentarios.dart';

/// Las jerarquías selladas del dominio, con el archivo donde vive su raíz y los hijos que existen
/// hoy.
const Map<String, _Jerarquia> _jerarquiasSelladas = <String, _Jerarquia>{
  'Descuento': _Jerarquia(
    archivo: 'lib/nucleo/dominio/descuento/descuento.dart',
    hijos: <String>['DescuentoMonto', 'DescuentoPorcentaje', 'SinDescuento'],
    completanDespues: 'nadie: la historia la completó. Un cuarto caso sería alcance nuevo',
  ),
};

class _Jerarquia {
  const _Jerarquia({
    required this.archivo,
    required this.hijos,
    required this.completanDespues,
  });

  final String archivo;
  final List<String> hijos;
  final String completanDespues;
}

void main() {
  group('las jerarquías del dominio que se completan después son selladas', () {
    _jerarquiasSelladas.forEach((String raiz, _Jerarquia jerarquia) {
      test('$raiz está sellada', () {
        final File archivo = File(jerarquia.archivo);
        expect(
          archivo.existsSync(),
          isTrue,
          reason: 'No existe ${jerarquia.archivo}. Si la jerarquía se movió, hay que '
              'actualizar este inventario a propósito.',
        );

        expect(
          sinComentarios(archivo.readAsStringSync()),
          contains('sealed class $raiz'),
          reason:
              'Si $raiz deja de ser sellada, un switch sobre ella puede llevar rama por '
              'omisión, y entonces ${jerarquia.completanDespues} va a agregar su caso sin '
              'que nada señale los lugares que hay que completar. Los va a encontrar de a '
              'uno, en producción.\n\n'
              'Aflojar esto no rompe ninguna compilación: simplemente deja de proteger.',
        );
      });

      test('los hijos de $raiz son exactamente los declarados', () {
        final String fuente = sinComentarios(File(jerarquia.archivo).readAsStringSync());
        final RegExp declaracion = RegExp(
          r'(?:final|base|sealed)\s+class\s+(\w+)\s+extends\s+' + raiz,
        );

        final List<String> enDisco = declaracion
            .allMatches(fuente)
            .map((RegExpMatch m) => m.group(1)!)
            .toList();

        expect(
          enDisco..sort(),
          jerarquia.hijos.toList()..sort(),
          reason:
              'Los hijos de $raiz en disco no son los que este inventario declara. Agregar '
              'uno es legítimo —lo hacen ${jerarquia.completanDespues}— pero tiene que pasar '
              'por acá y ser una decisión, no un descuido.',
        );
      });

      test('los hijos de $raiz son `final`: nadie hereda de un caso para inventar otro', () {
        final String fuente = sinComentarios(File(jerarquia.archivo).readAsStringSync());

        for (final String hijo in jerarquia.hijos) {
          expect(
            fuente,
            contains('final class $hijo'),
            reason: '$hijo tiene que ser `final`. Un caso del que se puede heredar deja de '
                'ser un caso: el switch que lo atiende no sabría qué está atendiendo.',
          );
        }
      });
    });
  });

  group('las jerarquías con polimorfismo no se sellan, y eso también es una decisión', () {
    test('el inventario de arriba no las nombra', () {
      expect(_jerarquiasSelladas.containsKey('Documento'), isFalse);
      expect(_jerarquiasSelladas.containsKey('LineaDocumento'), isFalse);
      expect(_jerarquiasSelladas.containsKey('Pago'), isFalse);
    });

    test('las cuatro raíces de la decisión existen, y las tres de polimorfismo no son selladas', () {
      const Map<String, String> raices = <String, String>{
        'Documento': 'lib/nucleo/dominio/documento/documento.dart',
        'LineaDocumento': 'lib/nucleo/dominio/linea/linea_documento.dart',
        'Pago': 'lib/nucleo/dominio/pago/pago.dart',
        'Descuento': 'lib/nucleo/dominio/descuento/descuento.dart',
      };

      for (final MapEntry<String, String> raiz in raices.entries) {
        final String fuente = File(raiz.value).readAsStringSync();
        final bool sellada = fuente.contains('sealed class ${raiz.key}');
        expect(
          sellada,
          raiz.key == 'Descuento',
          reason: 'La forma de ${raiz.key} cambió. Sellar una jerarquía que se consume por '
              'polimorfismo no compra exhaustividad y obliga a juntar los archivos; dejar de '
              'sellar Descuento quita la red que sí hace trabajo. Si el cambio es a propósito, '
              'este inventario se actualiza a propósito.',
        );
      }
    });
  });

  group('los hijos de Documento son exactamente los dos que la decisión nombra', () {
    const Set<String> hijosDeclarados = <String>{'Factura', 'Cotizacion'};

    test('el inventario coincide con lo que hay en la carpeta', () {
      final List<File> archivos = Directory('lib/nucleo/dominio/documento')
          .listSync()
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))
          .toList();

      expect(archivos, isNotEmpty, reason: 'No se encontró la carpeta de documentos');

      final Set<String> hijos = <String>{};
      for (final File archivo in archivos) {
        hijos.addAll(
          RegExp(r'class\s+(\w+)\s+extends\s+Documento')
              .allMatches(sinComentarios(archivo.readAsStringSync()))
              .map((RegExpMatch m) => m.group(1)!),
        );
      }

      expect(
        hijos,
        isNotEmpty,
        reason: 'Ningún archivo hereda de Documento. O la jerarquía desapareció, o esta '
            'expresión dejó de reconocerla y la prueba pasó sin mirar nada.',
      );

      expect(
        hijos,
        hijosDeclarados,
        reason: 'La decisión declara que Documento se hereda en Factura y Cotizacion, y con la '
            'historia esa jerarquía quedó completa. Un tercer hijo es alcance nuevo y se decide, '
            'no se agrega — y como Documento no es sellada, el compilador no lo diría.',
      );
    });
  });

  group('el borrador es abstracto y tiene sus dos hijas', () {
    test('la raíz es abstracta y no sellada', () {
      final String fuente = sinComentarios(
        File('lib/nucleo/dominio/documento/borrador_de_documento.dart').readAsStringSync(),
      );

      expect(fuente, contains('abstract class BorradorDeDocumento'));
      expect(
        fuente,
        isNot(contains('sealed class BorradorDeDocumento')),
        reason: 'Sellarla obligaría a juntar las dos hijas en el mismo archivo sin comprar '
            'exhaustividad: nadie hace switch sobre un borrador.',
      );
    });

    test('las dos hijas heredan de ella y no una de la otra', () {
      final String factura = sinComentarios(
        File('lib/nucleo/dominio/documento/borrador_de_factura.dart').readAsStringSync(),
      );
      final String cotizacion = sinComentarios(
        File('lib/nucleo/dominio/documento/borrador_de_cotizacion.dart').readAsStringSync(),
      );

      expect(factura, contains('class BorradorDeFactura extends BorradorDeDocumento'));
      expect(cotizacion, contains('class BorradorDeCotizacion extends BorradorDeDocumento'));
    });

    test('el padre no sabe nada de pagos', () {
      final String padre = sinComentarios(
        File('lib/nucleo/dominio/documento/borrador_de_documento.dart').readAsStringSync(),
      );

      for (final String prohibido in <String>['Pago', 'estaCobrado', 'vuelto', 'faltante']) {
        expect(
          padre,
          isNot(contains(prohibido)),
          reason: 'El borrador padre menciona «$prohibido». El cobro es de la factura: una '
              'cotización no se cobra, y subirlo dejaría esos miembros alcanzables desde ella.',
        );
      }
    });
  });

  group('cuentaComoVenta es un switch exhaustivo y sin comodín (historia, criterio 9)', () {
    _custodiarSwitchSinComodin(
      ruta: 'lib/nucleo/dominio/documento/estado_de_factura.dart',
      getter: 'cuentaComoVenta',
      valores: EstadoDeFactura.values,
      enJuego: 'si cuenta como venta: las cinco consultas de dinero leen esta regla',
    );
  });

  group('cuentanSusAbonos es un switch exhaustivo y sin comodín (historia, criterio 9)', () {
    _custodiarSwitchSinComodin(
      ruta: 'lib/nucleo/dominio/credito/estado_de_cuenta.dart',
      getter: 'cuentanSusAbonos',
      valores: EstadoDeCuenta.values,
      enJuego: 'si sus abonos cuentan: las cuatro consultas que suman abonos leen esta regla',
    );
  });
}

/// Las tres pruebas que custodian un getter `bool` de un enum resuelto con `switch (this)`.
void _custodiarSwitchSinComodin({
  required String ruta,
  required String getter,
  required List<Enum> valores,
  required String enJuego,
}) {
  /// El cuerpo del getter sin comentarios.
  String cuerpo() {
    final String fuente = sinComentarios(File(ruta).readAsStringSync());
    final RegExpMatch? declaracion =
        RegExp('bool\\s+get\\s+$getter\\s*=>\\s*switch\\s*\\(this\\)\\s*\\{').firstMatch(fuente);
    expect(
      declaracion,
      isNotNull,
      reason: 'No se encontró `bool get $getter => switch (this) {` en $ruta.',
    );
    final int fin = fuente.indexOf('};', declaracion!.end);
    expect(fin, isNot(-1), reason: 'El getter ya no cierra con `};`: cambió de forma.');
    return fuente.substring(declaracion.start, fin);
  }

  test('decide con un switch sobre el propio estado', () {
    expect(cuerpo(), contains('switch (this)'));
  });

  test('no tiene rama por omisión: ni `_ =>` ni `default`', () {
    final String texto = cuerpo();

    expect(
      RegExp(r'(^|[^\w.])_\s*(when\b[^=]*)?=>', multiLine: true).hasMatch(texto),
      isFalse,
      reason: '$getter tiene una rama `_`. Compila, y con ella un estado nuevo se resuelve sin '
          'que nadie decida $enJuego.',
    );
    expect(texto, isNot(contains('default')));
  });

  test('cada estado del enum está nombrado en el switch', () {
    final String texto = cuerpo();

    expect(valores, isNotEmpty);
    for (final Enum estado in valores) {
      expect(
        RegExp('\\b${estado.name}\\b').hasMatch(texto),
        isTrue,
        reason: '`${estado.name}` no está nombrado en $getter. Si lo atiende un comodín, nadie '
            'decidió $enJuego.',
      );
    }
  });
}
