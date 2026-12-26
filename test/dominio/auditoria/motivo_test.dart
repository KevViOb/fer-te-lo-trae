import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/correccion.dart';

void main() {
  for (final (String cual, String Function(String) motivo, Matcher vacio)
      in <(String, String Function(String), Matcher)>[
    (
      'anular',
      (String t) => MotivoDeAnulacion(t).texto,
      isA<MotivoDeAnulacionVacio>(),
    ),
    (
      'corregir',
      (String t) => MotivoDeCorreccion(t).texto,
      isA<MotivoDeCorreccionVacio>(),
    ),
  ]) {
    group('el motivo de $cual', () {
      for (final String invisible in <String>[
        '\u200B',
        '\u2800',
        '\u200E\u200F',
        '\u0000',
        '\u00AD',
        ' \u200B \u2800\n\u0007',
      ]) {
        final String nombre =
            invisible.runes.map((int r) => r.toRadixString(16).toUpperCase()).join(' ');
        test('con solo $nombre no se construye: no se vería nada', () {
          expect(() => motivo(invisible), throwsA(vacio));
        });
      }

      test('pierde los caracteres de control y las marcas de dirección', () {
        expect(motivo('Le\u0000 cobré\u0007 de\u200E más\u202E'), 'Le cobré de más');
      });

      test('va en un solo renglón: los saltos y tabuladores pasan a espacio', () {
        expect(motivo('Le cobré\nde más'), 'Le cobré de más');
        expect(motivo('Le cobré\r\nde más'), 'Le cobré de más');
        expect(motivo('Le\tcobré\n\n\nde\u2028más\u0085ayer'), 'Le cobré de más ayer');
      });

      test('conserva tildes, emojis compuestos y el doble espacio del medio', () {
        const String cocinera = '\u{1F469}\u200D\u{1F373}';
        expect(motivo('  Pidió  otra cosa $cocinera '), 'Pidió  otra cosa $cocinera');
      });
    });
  }
}
