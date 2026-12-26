import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

/// El generador del papel, que no puede nombrar el identificador del cliente.
const String _generador = 'lib/adaptadores/salida/pdf/generador_pdf_impreso.dart';

/// El único archivo de `lib/` autorizado a llamar a `generar`.
const String _productorDelPapel = 'lib/nucleo/aplicacion/casos/producir_papel.dart';

void main() {
  group('el cliente en el papel', () {
    test('el generador no nombra clienteId en su código', () {
      final String fuente = File(_generador).readAsStringSync();

      expect(
        fuente,
        contains('implements GeneradorPDF'),
        reason: 'Este inventario apunta a un archivo que ya no es el generador del papel, así que '
            'la comprobación de abajo no miraría nada.',
      );

      expect(
        sinComentarios(fuente),
        isNot(contains('clienteId')),
        reason: 'El generador volvió a leer el identificador del cliente. Hasta la decisión el papel '
            'imprimía `Cliente: <UUID>`: el cliente llega resuelto en un `ClienteImpreso`, que es '
            'lo único que el papel puede nombrar.',
      );
    });

    test('solo producir_papel.dart llama a generar', () {
      final List<String> infractores = <String>[];
      bool elAutorizadoLlama = false;
      int mirados = 0;

      for (final FileSystemEntity entrada in Directory('lib').listSync(recursive: true)) {
        if (entrada is! File || !entrada.path.endsWith('.dart')) {
          continue;
        }
        mirados++;
        final String ruta = entrada.path.replaceAll(r'\', '/');
        final bool llama = sinComentarios(entrada.readAsStringSync()).contains('.generar(');
        if (ruta.endsWith(_productorDelPapel)) {
          elAutorizadoLlama = llama;
        } else if (llama) {
          infractores.add(ruta);
        }
      }

      expect(mirados, greaterThan(0), reason: 'El recorrido no miró ni un archivo.');
      expect(
        elAutorizadoLlama,
        isTrue,
        reason: '`producir_papel.dart` ya no llama a `generar`, así que este inventario declara un '
            'autorizado que no existe y la comprobación de abajo dejaría de significar algo.',
      );
      expect(
        infractores,
        isEmpty,
        reason: 'Estos archivos llaman al generador sin pasar por `producir_papel.dart`, y pueden '
            'imprimir sin su cliente un documento que lo lleva, o una fiada sin su saldo. Si de verdad corresponde, '
            'se agrega a este inventario a propósito.\n\n${infractores.join('\n')}',
      );
    });
  });
}
