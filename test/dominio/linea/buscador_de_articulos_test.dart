import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/articulo_escrito.dart';
import 'package:fertelotrae/nucleo/dominio/linea/buscador_de_articulos.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

ArticuloEscrito _articulo(
  String descripcion, {
  int precio = 1000,
  int dia = 1,
  String documento = 'f-1',
  int orden = 1,
  ClaseDeArticulo clase = ClaseDeArticulo.producto,
}) =>
    ArticuloEscrito(
      clase: clase,
      descripcion: descripcion,
      precioUnitario: Colones.de(precio),
      vendidoEn: DateTime.utc(2026, 12, dia),
      documentoId: documento,
      orden: orden,
    );

List<String> _nombres(List<ArticuloEscrito> a) =>
    <String>[for (final ArticuloEscrito x in a) x.descripcion];

void main() {
  test('desde tres caracteres, sin contar los espacios de las puntas', () {
    final BuscadorDeArticulos b = BuscadorDeArticulos(<ArticuloEscrito>[_articulo('Tenis')]);

    expect(b.buscar('te'), isEmpty);
    expect(b.buscar('  te   '), isEmpty);
    expect(b.buscar('   '), isEmpty);
    expect(_nombres(b.buscar('ten')), <String>['Tenis']);
    expect(_nombres(b.buscar('  ten ')), <String>['Tenis']);
  });

  test('hasta cinco, la más reciente primero', () {
    final BuscadorDeArticulos b = BuscadorDeArticulos(<ArticuloEscrito>[
      for (final int dia in <int>[3, 7, 1, 6, 2, 5, 4])
        _articulo('Bolso $dia', dia: dia, documento: 'f-$dia'),
    ]);

    expect(_nombres(b.buscar('bolso')),
        <String>['Bolso 7', 'Bolso 6', 'Bolso 5', 'Bolso 4', 'Bolso 3']);
  });

  test('en cualquier parte del texto, sin tildes ni mayúsculas ni espacios de más', () {
    final BuscadorDeArticulos b = BuscadorDeArticulos(<ArticuloEscrito>[
      _articulo('Tenis Nike'),
      _articulo('Pantalón   corto', documento: 'f-2'),
    ]);

    expect(_nombres(b.buscar('NIKE')), <String>['Tenis Nike']);
    expect(_nombres(b.buscar('talon cor')), <String>['Pantalón corto']);
    expect(_nombres(b.buscar('talón  CORTO')), <String>['Pantalón corto']);
    expect(b.buscar('adidas'), isEmpty);
  });

  test('la eñe distingue', () {
    final BuscadorDeArticulos b = BuscadorDeArticulos(<ArticuloEscrito>[_articulo('Piñata')]);

    expect(b.buscar('pina'), isEmpty);
    expect(b.buscar('piña'), hasLength(1));
  });

  test('el mismo artículo sale una vez, como se escribió la última', () {
    final BuscadorDeArticulos b = BuscadorDeArticulos(<ArticuloEscrito>[
      _articulo('camisón azul', precio: 3000, dia: 2, documento: 'f-2'),
      _articulo('Camison  Azul', precio: 4000, dia: 5, documento: 'f-5'),
      _articulo('CAMISÓN AZUL', precio: 1000, dia: 1),
    ]);

    final List<ArticuloEscrito> salen = b.buscar('cami');

    expect(_nombres(salen), <String>['Camison Azul']);
    expect(salen.single.precioUnitario, Colones.de(4000));
  });

  test('en la misma fecha desempata el identificador, y después el lugar, venga como venga', () {
    final List<ArticuloEscrito> ventas = <ArticuloEscrito>[
      _articulo('Gorra', precio: 100, documento: 'a', orden: 9),
      _articulo('Gorra', precio: 200, documento: 'b', orden: 1),
      _articulo('Gorra', precio: 300, documento: 'b', orden: 2),
    ];

    for (final List<ArticuloEscrito> orden in <List<ArticuloEscrito>>[
      ventas,
      ventas.reversed.toList(),
    ]) {
      expect(BuscadorDeArticulos(orden).buscar('gorra').single.precioUnitario, Colones.de(300));
    }
  });

  test('como producto y como servicio salen los dos', () {
    final BuscadorDeArticulos b = BuscadorDeArticulos(<ArticuloEscrito>[
      _articulo('Ruedo', precio: 500),
      _articulo('Ruedo', precio: 900, dia: 2, clase: ClaseDeArticulo.servicio),
    ]);

    expect(
      <ClaseDeArticulo>[for (final ArticuloEscrito a in b.buscar('rue')) a.clase],
      <ClaseDeArticulo>[ClaseDeArticulo.servicio, ClaseDeArticulo.producto],
    );
  });

  test('lo que no se ve no sale: ni marcas de dirección ni descripciones vacías', () {
    final BuscadorDeArticulos b = BuscadorDeArticulos(<ArticuloEscrito>[
      _articulo('Fal\u202eda\u200b'),
      _articulo('\u200b\u200b\u200b\u200b', documento: 'f-2'),
    ]);

    expect(_nombres(b.buscar('falda')), <String>['Falda']);
    expect(b.buscar('\u200b\u200b\u200b'), isEmpty);
  });

  test('los saltos y los espacios de más pasan a uno: nada escrito abajo parece un precio', () {
    final BuscadorDeArticulos b = BuscadorDeArticulos(<ArticuloEscrito>[
      _articulo('Camisa\n₡1 000\r\n\tazul\u2028larga\u00a0\u3164 \u2800fin'),
    ]);

    expect(_nombres(b.buscar('camisa')), <String>['Camisa ₡1 000 azul larga fin']);
  });

  test('lo invisible entre espacios no los conserva, ni deja espacios en las puntas', () {
    for (final String invisible in <String>[
      '\u200b', '\u200c', '\u200d', '\u2060', '\u00ad', '\ufeff', '\ufe0f', '\u202e', '\u{e0020}',
    ]) {
      final BuscadorDeArticulos b = BuscadorDeArticulos(<ArticuloEscrito>[
        _articulo('$invisible Camisa${' $invisible' * 60}₡1 000 $invisible'),
      ]);

      expect(_nombres(b.buscar('camisa')), <String>['Camisa ₡1 000'],
          reason: invisible.runes.first.toRadixString(16));
    }
  });

  test('los emojis que se arman con varios siguen enteros', () {
    const String familia = 'Taza \u{1F468}\u200d\u{1F469}\u200d\u{1F467} \u2764\ufe0f';
    final BuscadorDeArticulos b =
        BuscadorDeArticulos(<ArticuloEscrito>[_articulo(familia)]);

    expect(_nombres(b.buscar('taza')), <String>[familia]);
  });

  test('las claves de clase son las que guardan las líneas', () {
    expect(
      ClaseDeArticulo.producto.clave,
      LineaProducto(
        id: 'l',
        orden: 1,
        descripcion: 'x',
        cantidad: 1,
        precioUnitario: Colones.cero,
        descuento: const SinDescuento(),
      ).tipoPersistido,
    );
    expect(
      ClaseDeArticulo.servicio.clave,
      LineaServicio(
        id: 'l',
        orden: 1,
        descripcion: 'x',
        cantidad: 1,
        precioUnitario: Colones.cero,
        descuento: const SinDescuento(),
      ).tipoPersistido,
    );
  });
}
