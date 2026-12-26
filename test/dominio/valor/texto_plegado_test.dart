import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/valor/texto_plegado.dart';

void main() {
  group('plegado — las tildes', () {
    test('pliega las cinco vocales con tilde aguda, que es el caso normal', () {
      expect(plegado('café'), 'cafe');
      expect(plegado('Pérez'), 'perez');
      expect(plegado('Solís'), 'solis');
      expect(plegado('camión'), 'camion');
      expect(plegado('común'), 'comun');
    });

    test('las dos grafías del mismo artículo caen en la misma clave', () {
      expect(plegado('café'), plegado('cafe'));
      expect(plegado('Café 200'), plegado('cafe 200'));
    });

    test('pliega la diéresis, que en español solo aparece en la u', () {
      expect(plegado('pingüino'), 'pinguino');
    });

    test('pliega grave y circunflejo, que no son del español pero entran por el teclado', () {
      expect(plegado('à'), 'a');
      expect(plegado('è'), 'e');
      expect(plegado('î'), 'i');
      expect(plegado('ô'), 'o');
      expect(plegado('û'), 'u');
    });
  });

  group('plegado — las mayúsculas', () {
    test('baja a minúsculas, así que la misma palabra en dos cajas es una sola', () {
      expect(plegado('COCA 600'), 'coca 600');
      expect(plegado('Coca 600'), plegado('coca 600'));
      expect(plegado('CAFÉ'), plegado('cafe'));
    });
  });

  group('plegado — la eñe NO se pliega, y es deliberado', () {
    test('«piña» y «pina» son dos artículos distintos', () {
      expect(plegado('piña'), 'piña');
      expect(plegado('piña'), isNot(plegado('pina')));
    });

    test('«Muñoz» y «Munoz» siguen siendo dos apellidos, que es el caso de la historia', () {
      expect(plegado('Muñoz'), isNot(plegado('Munoz')));
    });

    test('la eñe mayúscula baja de caja pero no pierde la virgulilla', () {
      expect(plegado('PIÑA'), 'piña');
    });
  });

  group('plegado — la forma de la función', () {
    test('plegar dos veces da lo mismo que plegar una', () {
      for (final String texto in <String>['Café', 'PIÑA', 'Ana Pérez', 'coca 600']) {
        expect(plegado(plegado(texto)), plegado(texto), reason: 'no es idempotente con «$texto»');
      }
    });

    test('un texto sin nada que plegar vuelve igual, salvo la caja', () {
      expect(plegado('coca 600'), 'coca 600');
      expect(plegado('8888-1111'), '8888-1111');
    });

    test('el vacío no es un caso especial', () {
      expect(plegado(''), '');
    });
  });
}
