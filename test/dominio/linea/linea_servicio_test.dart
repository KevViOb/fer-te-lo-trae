import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

LineaServicio _arreglo({
  int cantidad = 1,
  int precio = 10000,
  String descripcion = 'Arreglo de ruedo',
}) =>
    LineaServicio(
      id: 'id-2',
      orden: 2,
      descripcion: descripcion,
      cantidad: cantidad,
      precioUnitario: Colones.de(precio),
      descuento: const SinDescuento(),
    );

void main() {
  group('LineaServicio — se construye solo con nombre y precio', () {
    test('no hace falta nada más que descripción y precio', () {
      final LineaServicio linea = _arreglo();

      expect(linea.descripcion, 'Arreglo de ruedo');
      expect(linea.subtotal, Colones.de(10000));
    });

    test('la línea impresa del servicio es solo su descripción', () {
      expect(_arreglo().lineaImpresa(), 'Arreglo de ruedo');
    });

    test('un servicio puede llevar cantidad', () {
      expect(_arreglo(cantidad: 2, precio: 10000).subtotal, Colones.de(20000));
    });
  });

  group('LineaServicio — las validaciones que sí comparte con el producto', () {
    test('una cantidad de cero o negativa se rechaza', () {
      expect(() => _arreglo(cantidad: 0), throwsA(isA<CantidadInvalida>()));
    });

    test('una descripción vacía se rechaza', () {
      expect(() => _arreglo(descripcion: '  '), throwsA(isA<DescripcionVacia>()));
    });

    test('un precio negativo se rechaza', () {
      expect(() => _arreglo(precio: -500), throwsA(isA<ImporteNegativo>()));
    });
  });

  group('LineaServicio — su etiqueta y su tipo persistido', () {
    test('se etiqueta como Servicio', () {
      expect(_arreglo().etiqueta, 'Servicio');
    });

    test('se persiste como SERVICIO', () {
      expect(_arreglo().tipoPersistido, 'SERVICIO');
    });

    test('es una LineaDocumento', () {
      expect(_arreglo(), isA<LineaDocumento>());
    });
  });
}
