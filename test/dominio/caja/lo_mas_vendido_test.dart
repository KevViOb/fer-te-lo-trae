import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';

final Periodo _septiembre = Periodo.mes(DiaContable.deTexto('2026-09-06'));

ArticuloVendido _crudo(String descripcion, int cantidad, {TipoDeArticulo? tipo}) =>
    ArticuloVendido(
      descripcion: descripcion,
      tipo: tipo ?? TipoDeArticulo.producto,
      cantidad: cantidad,
    );

List<String> _descripciones(LoMasVendido reporte) =>
    reporte.articulos.map((ArticuloVendido a) => a.descripcion).toList();

void main() {
  group('TipoDeArticulo — dos valores, y el envío no es uno', () {
    test('lleva clave estable y etiqueta legible, como FormaDePago', () {
      expect(TipoDeArticulo.producto.clave, 'PRODUCTO');
      expect(TipoDeArticulo.producto.etiqueta, 'Producto');
      expect(TipoDeArticulo.servicio.clave, 'SERVICIO');
      expect(TipoDeArticulo.servicio.etiqueta, 'Servicio');
    });

    test('son exactamente dos: el envío no tiene dónde escribirse', () {
      expect(TipoDeArticulo.values, hasLength(2));
    });

    test('desdeClave falla con la clave adentro ante ENVIO, en vez de devolver algo', () {
      expect(
        () => TipoDeArticulo.desdeClave('ENVIO'),
        throwsA(isA<ArgumentError>().having((ArgumentError e) => e.invalidValue, 'clave', 'ENVIO')),
      );
    });

    test('desdeClave resuelve las dos claves que la base guarda', () {
      expect(TipoDeArticulo.desdeClave('PRODUCTO'), TipoDeArticulo.producto);
      expect(TipoDeArticulo.desdeClave('SERVICIO'), TipoDeArticulo.servicio);
    });
  });

  group('LoMasVendido — el plegado (criterio de aceptación, quinta decisión)', () {
    test('«café» y «cafe» son un solo renglón, con las dos cantidades sumadas', () {
      final LoMasVendido r = LoMasVendido.de(_septiembre, <ArticuloVendido>[
        _crudo('café', 3),
        _crudo('cafe', 2),
      ]);

      expect(r.articulos, hasLength(1));
      expect(r.articulos.single.cantidad, 5);
    });

    test('también funde la mayúscula, que es la otra mitad de la misma variante', () {
      final LoMasVendido r = LoMasVendido.de(_septiembre, <ArticuloVendido>[
        _crudo('COCA 600', 4),
        _crudo('coca 600', 1),
      ]);

      expect(r.articulos, hasLength(1));
      expect(r.articulos.single.cantidad, 5);
    });

    test('la grafía que se muestra es una REAL, la del renglón que más vendió', () {
      final LoMasVendido r = LoMasVendido.de(_septiembre, <ArticuloVendido>[
        _crudo('cafe', 2),
        _crudo('CAFÉ', 5),
      ]);

      expect(_descripciones(r), <String>['CAFÉ']);
    });

    test('«coca 600» y «Coca Cola 600 ml» siguen siendo dos artículos', () {
      final LoMasVendido r = LoMasVendido.de(_septiembre, <ArticuloVendido>[
        _crudo('coca 600', 3),
        _crudo('Coca Cola 600 ml', 2),
      ]);

      expect(r.articulos, hasLength(2));
    });

    test('la eñe no se pliega: «piña» y «pina» son dos artículos', () {
      final LoMasVendido r = LoMasVendido.de(_septiembre, <ArticuloVendido>[
        _crudo('piña', 3),
        _crudo('pina', 2),
      ]);

      expect(r.articulos, hasLength(2));
    });

    test('el mismo texto con distinto tipo NO se funde: el renglón dice cuál es', () {
      final LoMasVendido r = LoMasVendido.de(_septiembre, <ArticuloVendido>[
        _crudo('ruedo', 3, tipo: TipoDeArticulo.servicio),
        _crudo('ruedo', 2),
      ]);

      expect(r.articulos, hasLength(2));
    });
  });

  group('LoMasVendido — el orden y el corte', () {
    test('sale de mayor a menor cantidad', () {
      final LoMasVendido r = LoMasVendido.de(_septiembre, <ArticuloVendido>[
        _crudo('media', 2),
        _crudo('tenis', 9),
        _crudo('gorra', 5),
      ]);

      expect(_descripciones(r), <String>['tenis', 'gorra', 'media']);
    });

    test('corta en diez, y el corte es del constructor', () {
      final List<ArticuloVendido> quince = List<ArticuloVendido>.generate(
        15,
        (int i) => _crudo('articulo $i', 100 - i),
      );

      expect(LoMasVendido.de(_septiembre, quince).articulos, hasLength(10));
    });

    test('dos con la misma cantidad aparecen los dos, sin colapsar', () {
      final LoMasVendido r = LoMasVendido.de(_septiembre, <ArticuloVendido>[
        _crudo('gorra', 4),
        _crudo('media', 4),
      ]);

      expect(r.articulos, hasLength(2));
      expect(r.articulos.every((ArticuloVendido a) => a.cantidad == 4), isTrue);
    });

    test('dos llamadas iguales dan la MISMA lista en el MISMO orden', () {
      List<ArticuloVendido> filas() => <ArticuloVendido>[
            _crudo('zapato', 4),
            _crudo('gorra', 4),
            _crudo('media', 4),
            _crudo('bolso', 4),
          ];

      expect(
        _descripciones(LoMasVendido.de(_septiembre, filas())),
        _descripciones(LoMasVendido.de(_septiembre, filas().reversed.toList())),
      );
    });

    test('con empate en el décimo puesto entran diez, no once', () {
      final List<ArticuloVendido> conEmpate = <ArticuloVendido>[
        ...List<ArticuloVendido>.generate(9, (int i) => _crudo('alto $i', 50 - i)),
        _crudo('empatado a', 1),
        _crudo('empatado b', 1),
        _crudo('empatado c', 1),
      ];

      expect(LoMasVendido.de(_septiembre, conEmpate).articulos, hasLength(10));
    });

    test('con menos de diez salen los que hay, sin huecos', () {
      final LoMasVendido r = LoMasVendido.de(_septiembre, <ArticuloVendido>[
        _crudo('tenis', 3),
        _crudo('gorra', 1),
      ]);

      expect(r.articulos, hasLength(2));
    });

    test('las cantidades se suman, no se cuentan los renglones', () {
      final LoMasVendido r = LoMasVendido.de(_septiembre, <ArticuloVendido>[
        _crudo('tenis', 7),
        _crudo('tenis', 3),
      ]);

      expect(r.articulos.single.cantidad, 10);
    });

    test('mismo texto, misma cantidad y distinto tipo: el orden NO puede quedar al azar',
        () {
      List<ArticuloVendido> filas() => <ArticuloVendido>[
            _crudo('ruedo', 4, tipo: TipoDeArticulo.servicio),
            _crudo('ruedo', 4),
          ];

      final LoMasVendido uno = LoMasVendido.de(_septiembre, filas());
      final LoMasVendido otro = LoMasVendido.de(_septiembre, filas().reversed.toList());

      expect(uno.articulos, hasLength(2));
      expect(
        uno.articulos.map((ArticuloVendido a) => a.tipo).toList(),
        otro.articulos.map((ArticuloVendido a) => a.tipo).toList(),
        reason: 'dos llamadas con las mismas filas en otro orden dan otro orden',
      );
    });
  });

  group('LoMasVendido — el período vacío', () {
    test('sin ventas la lista queda vacía, no nula', () {
      expect(LoMasVendido.de(_septiembre, const <ArticuloVendido>[]).articulos, isEmpty);
    });

    test('y el período va adentro, para poder nombrarlo en pantalla', () {
      expect(LoMasVendido.de(_septiembre, const <ArticuloVendido>[]).periodo, _septiembre);
    });
  });
}
