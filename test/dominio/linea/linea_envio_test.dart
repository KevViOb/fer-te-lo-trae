import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_envio.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

LineaEnvio _envio(int monto, {Descuento descuento = const SinDescuento(), int orden = 1}) =>
    LineaEnvio(
      id: 'l-envio',
      orden: orden,
      monto: Colones.de(monto),
      descuento: descuento,
    );

void main() {
  group('LineaEnvio — la forma del tipo', () {
    test('la cantidad es uno y no hay parámetro para cambiarla', () {
      expect(_envio(3000).cantidad, 1);
    });

    test('el precio bruto es el monto, sin multiplicar por nada', () {
      expect(_envio(3000).precioBruto, Colones.de(3000));
      expect(_envio(3000).monto, Colones.de(3000));
    });

    test('la descripción la fija la clase y es la que se imprime', () {
      expect(_envio(3000).lineaImpresa(), 'Envío a domicilio');
      expect(_envio(3000).descripcion, LineaEnvio.descripcionDelEnvio);
    });

    test('se nombra Envío en pantalla y ENVIO en la base', () {
      expect(_envio(3000).etiqueta, 'Envío');
      expect(_envio(3000).tipoPersistido, 'ENVIO');
    });

    test('no admite cantidad múltiple y no es una línea de venta', () {
      expect(_envio(3000).admiteCantidadMultiple, isFalse);
      expect(_envio(3000).esLineaDeVenta, isFalse);
    });

    test('conOrden y conDescuento devuelven un envío, no una línea genérica', () {
      final LineaEnvio movido = _envio(3000).conOrden(4);
      expect(movido, isA<LineaEnvio>());
      expect(movido.orden, 4);
      expect(movido.monto, Colones.de(3000));

      final LineaEnvio rebajado = _envio(3000).conDescuento(DescuentoPorcentaje(10));
      expect(rebajado, isA<LineaEnvio>());
      expect(rebajado.monto, Colones.de(3000));
      expect(rebajado.subtotal, Colones.de(2700));
    });

    test('un envío de ₡0 es legítimo', () {
      expect(_envio(0).subtotal, Colones.cero);
      expect(_envio(0).lineaImpresa(), 'Envío a domicilio');
    });
  });

  group('LineaEnvio — el descuento, que hereda del padre', () {
    test('un porcentaje rebaja el envío como a cualquier línea', () {
      final LineaEnvio linea = _envio(3000, descuento: DescuentoPorcentaje(10));

      expect(linea.montoDescuento, Colones.de(300));
      expect(linea.subtotal, Colones.de(2700));
    });

    test('un descuento en colones mayor que el envío se topa, no queda en negativo', () {
      final LineaEnvio linea = _envio(3000, descuento: DescuentoMonto(5000));

      expect(linea.montoDescuento, Colones.de(3000));
      expect(linea.subtotal, Colones.cero);
    });

    test('el redondeo del envío, con un importe que de verdad redondea', () {
      final LineaEnvio linea = _envio(3450, descuento: DescuentoPorcentaje(7));

      expect(linea.montoDescuento, Colones.de(242));
      expect(linea.subtotal, Colones.de(3208));
    });

    test('₡3 000 al 7 % no redondea, y por eso no sirve para probar el redondeo', () {
      expect(_envio(3000, descuento: DescuentoPorcentaje(7)).montoDescuento, Colones.de(210));
    });
  });

  group('LineaEnvio — la alerta del 40 %', () {
    test('un 41 % sobre el envío supera el umbral', () {
      expect(_envio(5000, descuento: DescuentoPorcentaje(41)).superaUmbralDescuento, isTrue);
    });

    test('un 40 % exacto no lo supera', () {
      expect(_envio(5000, descuento: DescuentoPorcentaje(40)).superaUmbralDescuento, isFalse);
    });

    test('el borde donde el umbral cómodo se equivoca: ₡104 con ₡42 sí lo supera', () {
      expect(
        _envio(104, descuento: DescuentoMonto(42)).superaUmbralDescuento,
        isTrue,
      );
    });

    test('un envío sin descuento nunca supera el umbral', () {
      expect(_envio(3000).superaUmbralDescuento, isFalse);
    });
  });
}
