import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

LineaProducto _tenis({
  int cantidad = 1,
  int precio = 30000,
  String descripcion = 'Tenis',
  String? talla,
  String? color,
  String? marca,
  String? detalle,
}) =>
    LineaProducto(
      id: 'id-1',
      orden: 1,
      descripcion: descripcion,
      cantidad: cantidad,
      precioUnitario: Colones.de(precio),
      descuento: const SinDescuento(),
      talla: talla,
      color: color,
      marca: marca,
      detalle: detalle,
    );

void main() {
  group('LineaProducto — el subtotal', () {
    test('con cantidad uno, el subtotal es el precio', () {
      expect(_tenis(precio: 30000).subtotal, Colones.de(30000));
    });

    test('con cantidad, el subtotal es cantidad por precio', () {
      expect(_tenis(cantidad: 3, precio: 23000).subtotal, Colones.de(69000));
    });

    test('sin descuento, el precio bruto y el subtotal coinciden', () {
      final LineaProducto linea = _tenis(cantidad: 2, precio: 30000);

      expect(linea.precioBruto, Colones.de(60000));
      expect(linea.montoDescuento, Colones.cero);
      expect(linea.subtotal, linea.precioBruto);
    });

    test('un precio de cero es legítimo: un artículo de obsequio dentro de la venta', () {
      expect(_tenis(precio: 0, cantidad: 2).subtotal, Colones.cero);
    });
  });

  group('LineaProducto — las validaciones', () {
    test('una cantidad de cero o negativa se rechaza', () {
      expect(() => _tenis(cantidad: 0), throwsA(isA<CantidadInvalida>()));
      expect(() => _tenis(cantidad: -1), throwsA(isA<CantidadInvalida>()));
    });

    test('un precio negativo se rechaza', () {
      expect(() => _tenis(precio: -1), throwsA(isA<ImporteNegativo>()));
    });

    test('una descripción vacía o de solo espacios se rechaza', () {
      expect(() => _tenis(descripcion: ''), throwsA(isA<DescripcionVacia>()));
      expect(() => _tenis(descripcion: '   '), throwsA(isA<DescripcionVacia>()));
      expect(() => _tenis(descripcion: '\t \n'), throwsA(isA<DescripcionVacia>()));
    });

    test('la descripción se recorta en los extremos y no por dentro', () {
      expect(_tenis(descripcion: '  Tenis de correr  ').descripcion, 'Tenis de correr');
    });
  });

  group('LineaProducto — los atributos salen tal como se escribieron', () {
    test('no se normalizan ni se cambian de caja', () {
      final LineaProducto linea = _tenis(
        talla: 'talla M',
        color: 'azul marino',
        marca: 'adidas',
        detalle: 'sin caja',
      );

      expect(linea.talla, 'talla M');
      expect(linea.color, 'azul marino');
      expect(linea.marca, 'adidas');
      expect(linea.detalle, 'sin caja');
    });

    test('los acentos y la eñe sobreviven', () {
      final LineaProducto linea = _tenis(color: 'café', detalle: 'año pasado, niña');

      expect(linea.color, 'café');
      expect(linea.detalle, 'año pasado, niña');
    });

    test('un atributo en blanco cuenta como no escrito', () {
      final LineaProducto linea = _tenis(talla: '   ', color: '');

      expect(linea.talla, isNull);
      expect(linea.color, isNull);
    });
  });

  group('LineaProducto — la línea impresa', () {
    test('sin ningún atributo, es solo la descripción', () {
      expect(_tenis().lineaImpresa(), 'Tenis');
    });

    test('con todos los atributos, van los cuatro en orden', () {
      final LineaProducto linea = _tenis(
        talla: 'M',
        color: 'azul',
        marca: 'adidas',
        detalle: 'sin caja',
      );

      expect(linea.lineaImpresa(), 'Tenis · M · azul · adidas · sin caja');
    });

    test('con uno solo, no sobra separador', () {
      expect(_tenis(color: 'azul').lineaImpresa(), 'Tenis · azul');
    });

    test('con alguno del medio vacío, no queda separador huérfano', () {
      final LineaProducto linea = _tenis(talla: 'M', marca: 'adidas');

      expect(linea.lineaImpresa(), 'Tenis · M · adidas');
      expect(linea.lineaImpresa(), isNot(contains('··')));
      expect(linea.lineaImpresa(), isNot(contains('·  ·')));
    });

    test('nunca termina ni empieza con el separador', () {
      final List<LineaProducto> casos = <LineaProducto>[
        _tenis(),
        _tenis(talla: 'M'),
        _tenis(detalle: 'sin caja'),
        _tenis(talla: 'M', detalle: 'sin caja'),
      ];

      for (final LineaProducto linea in casos) {
        expect(linea.lineaImpresa().trim(), linea.lineaImpresa());
        expect(linea.lineaImpresa(), isNot(endsWith('·')));
        expect(linea.lineaImpresa(), isNot(startsWith('·')));
      }
    });
  });

  group('LineaProducto — su etiqueta y su tipo persistido', () {
    test('se etiqueta como Producto', () {
      expect(_tenis().etiqueta, 'Producto');
    });

    test('se persiste como PRODUCTO', () {
      expect(_tenis().tipoPersistido, 'PRODUCTO');
    });

    test('es una LineaDocumento', () {
      expect(_tenis(), isA<LineaDocumento>());
    });
  });
}
