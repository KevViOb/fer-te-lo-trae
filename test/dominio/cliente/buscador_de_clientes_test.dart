import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/cliente/buscador_de_clientes.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';

Cliente _cliente(int codigo, String nombre, {String? whatsapp, String? correo}) => Cliente(
      id: 'id-$codigo',
      codigo: CodigoCliente(codigo),
      nombre: nombre,
      whatsapp: whatsapp,
      correo: correo,
      creadoEn: DateTime.utc(2026, 12, 23),
    );

List<String> _nombres(Iterable<Cliente> clientes) =>
    clientes.map((Cliente c) => c.nombre).toList();

List<String> _buscar(List<Cliente> padron, String texto) =>
    _nombres(BuscadorDeClientes(padron).buscar(texto));

final List<Cliente> _padron = <Cliente>[
  _cliente(1, 'Ana Pérez', whatsapp: '8888-1111', correo: 'ana@correo.example'),
  _cliente(8001, 'Bruno Muñoz', whatsapp: '7777-2222', correo: 'bruno@otro.example'),
  _cliente(5000, 'Carla Mora'),
];

void main() {
  group('texto', () {
    test('parte del nombre, sin mayúsculas ni tildes', () {
      expect(_buscar(_padron, 'PEREZ'), <String>['Ana Pérez']);
      expect(_buscar(_padron, '  pér '), <String>['Ana Pérez']);
    });

    test('la eñe se conserva', () {
      expect(_buscar(_padron, 'muñ'), <String>['Bruno Muñoz']);
      expect(_buscar(_padron, 'munoz'), isEmpty);
    });

    test('parte del WhatsApp y del correo', () {
      expect(_buscar(_padron, '7-22'), <String>['Bruno Muñoz']);
      expect(_buscar(_padron, 'OTRO.exa'), <String>['Bruno Muñoz']);
    });

    test('un nombre con números o con guion se sigue encontrando por texto', () {
      final List<Cliente> padron = <Cliente>[
        _cliente(1, 'Soda La 40'),
        _cliente(2, 'Ana Mora-Solís'),
        _cliente(3, 'Bar Km-27'),
      ];

      expect(_buscar(padron, 'la 40'), <String>['Soda La 40']);
      expect(_buscar(padron, 'mora-sol'), <String>['Ana Mora-Solís']);
      expect(_buscar(padron, 'km-27'), <String>['Bar Km-27']);
      expect(_buscar(padron, '40'), <String>['Soda La 40']);
    });
  });

  group('teléfono', () {
    const List<String> formas = <String>[
      '8888-1111',
      '88881111',
      '8888 1111',
      '(506) 8888-1111',
      '+506 8888-1111',
      '506.8888.1111',
    ];

    for (final String guardado in formas) {
      test('guardado «$guardado» aparece escrito de cualquier forma', () {
        final List<Cliente> padron = <Cliente>[
          _cliente(1, 'Ana', whatsapp: guardado),
          _cliente(2, 'Bruno', whatsapp: '7777-2222'),
        ];

        for (final String escrito in formas) {
          expect(_buscar(padron, escrito), <String>['Ana'], reason: 'escrito «$escrito»');
        }
      });
    }

    test('con menos de once dígitos el 506 es parte del número', () {
      final List<Cliente> padron = <Cliente>[
        _cliente(1, 'Ana', whatsapp: '5061-2345'),
        _cliente(2, 'Bruno', whatsapp: '1234-5000'),
      ];

      expect(_buscar(padron, '50612345'), <String>['Ana']);
    });
  });

  group('prefijo del país escrito como prefijo', () {
    final List<Cliente> padron = <Cliente>[
      _cliente(1, 'Ana', whatsapp: '88881111'),
      _cliente(2, 'Bruno', whatsapp: '7777-2222'),
    ];

    for (final String marca in <String>['+506', '(506)', '(+506)', '00506', ' + 506']) {
      test('«$marca» se quita aunque el número esté a medias', () {
        expect(_buscar(padron, '$marca 8888'), <String>['Ana']);
        expect(_buscar(padron, '$marca 8888-11'), <String>['Ana']);
      });

      test('«$marca» solo es como no haber escrito nada', () {
        expect(BuscadorDeClientes.hayQueBuscar('$marca '), isFalse);
        expect(_buscar(<Cliente>[_cliente(1, 'Ana +506 (506) 00506', whatsapp: '+506 (506) 00506')],
            '$marca '), isEmpty);
      });
    }

    test('lo guardado con el prefijo y a medias también se encuentra', () {
      expect(_buscar(<Cliente>[_cliente(1, 'Ana', whatsapp: '+506 8888-11')], '888811'),
          <String>['Ana']);
    });
  });

  group('pegar muchos espacios no congela la pantalla', () {
    for (final String inicio in <String>['(', '+']) {
      test('tras «$inicio»', () {
        final String pegado = '$inicio${' ' * 100000}';
        final Stopwatch reloj = Stopwatch()..start();

        _buscar(_padron, pegado);
        BuscadorDeClientes.digitosDe(pegado);

        expect(reloj.elapsed, lessThan(const Duration(seconds: 2)));
      });
    }
  });

  group('espacios de lo escrito', () {
    test('dos espacios seguidos valen por uno', () {
      expect(_buscar(<Cliente>[_cliente(1, 'Ana Mora')], 'ana  \t mora'), <String>['Ana Mora']);
    });
  });

  group('el WhatsApp tal como está escrito', () {
    test('se encuentra por letras y signos que tenga anotados', () {
      final List<Cliente> padron = <Cliente>[
        _cliente(1, 'Ana', whatsapp: '8888-1111 ext Rosa'),
        _cliente(2, 'Bruno', whatsapp: '7777/2222'),
      ];

      expect(_buscar(padron, 'EXT ros'), <String>['Ana']);
      expect(_buscar(padron, '7/2'), <String>['Bruno']);
    });
  });

  group('código', () {
    test('«0001» y «1» encuentran al 0001', () {
      expect(_buscar(_padron, '0001'), <String>['Ana Pérez']);
      expect(_buscar(<Cliente>[_cliente(1, 'Ana')], '1'), <String>['Ana']);
    });

    test('«80» sigue encontrando al 8001', () {
      expect(_buscar(_padron, '80'), <String>['Bruno Muñoz']);
    });
  });

  group('nada que buscar', () {
    for (final String escrito in <String>['', '   ', '-', '--', '+', ' + ', '()', '.']) {
      test('«$escrito» no coincide con nadie', () {
        final List<Cliente> padron = <Cliente>[
          _cliente(1, 'Ana B. (tienda) - centro +',
              whatsapp: '+506 8888-1111', correo: 'a.b@correo.example'),
        ];

        expect(BuscadorDeClientes.hayQueBuscar(escrito), isFalse);
        expect(_buscar(padron, escrito), isEmpty);
      });
    }

    test('lo demás sí se busca', () {
      expect(BuscadorDeClientes.hayQueBuscar('a'), isTrue);
      expect(BuscadorDeClientes.hayQueBuscar('506'), isTrue);
      expect(BuscadorDeClientes.hayQueBuscar('(506) Soda'), isTrue);
    });
  });

  group('qué parece un número', () {
    test('dígitos con separadores, y nada más', () {
      expect(BuscadorDeClientes.esNumero(' +506 (8888) 11.11 '), isTrue);
      expect(BuscadorDeClientes.esNumero('8888a'), isFalse);
      expect(BuscadorDeClientes.esNumero('- +'), isFalse);
    });
  });

  group('orden', () {
    test('por nombre plegado, y por código si empatan', () {
      final List<Cliente> padron = <Cliente>[
        _cliente(9, 'Ana Mora'),
        _cliente(3, 'Zulema'),
        _cliente(2, 'ana mora'),
        _cliente(5, 'Álvaro'),
      ];
      final BuscadorDeClientes buscador = BuscadorDeClientes(padron);

      expect(buscador.todos.map((Cliente c) => c.codigo.valor), <int>[5, 2, 9, 3]);
      expect(buscador.buscar('mora').map((Cliente c) => c.codigo.valor), <int>[2, 9]);
    });
  });
}
