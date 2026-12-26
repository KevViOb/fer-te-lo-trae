import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';

void main() {
  group('CodigoCliente', () {
    test('se lee con cuatro dígitos y ceros a la izquierda', () {
      expect(const CodigoCliente(1).presentado, '0001');
      expect(const CodigoCliente(2).presentado, '0002');
      expect(const CodigoCliente(5000).presentado, '5000');
      expect(const CodigoCliente(8000).presentado, '8000');
      expect(const CodigoCliente(9999).presentado, '9999');
    });

    test('el relleno no lo aporta el valor: adentro vive el entero', () {
      const CodigoCliente codigo = CodigoCliente(1);

      expect(codigo.valor, 1);
      expect(codigo.valor, isA<int>());
    });

    test('dos códigos con el mismo entero son el mismo código', () {
      expect(const CodigoCliente(7), const CodigoCliente(7));
      expect(const CodigoCliente(7).hashCode, const CodigoCliente(7).hashCode);
    });

    test('dos códigos con enteros distintos no lo son', () {
      expect(const CodigoCliente(7), isNot(const CodigoCliente(8)));
    });

    test('no lleva serie ni prefijo', () {
      expect(const CodigoCliente(1).toString(), '0001');
      expect(const CodigoCliente(1).toString(), isNot(contains('-')));
    });
  });
}
