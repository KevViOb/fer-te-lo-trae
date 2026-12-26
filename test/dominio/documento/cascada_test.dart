import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

/// El caso de referencia.
BorradorDeFactura _casoDeReferencia() => BorradorDeFactura()
  ..agregar(
    LineaProducto(
      id: 'l-1',
      orden: 0,
      descripcion: 'Tenis',
      cantidad: 1,
      precioUnitario: Colones.de(30000),
      descuento: const SinDescuento(),
    ),
  )
  ..agregar(
    LineaProducto(
      id: 'l-2',
      orden: 0,
      descripcion: 'Sudadera',
      cantidad: 1,
      precioUnitario: Colones.de(23000),
      descuento: const SinDescuento(),
    ),
  )
  ..agregar(
    LineaServicio(
      id: 'l-3',
      orden: 0,
      descripcion: 'Arreglo de ruedo',
      cantidad: 1,
      precioUnitario: Colones.de(10000),
      descuento: const SinDescuento(),
    ),
  );

void main() {
  group('el caso de referencia de la decisión', () {
    test('sin descuentos, el subtotal y el total son ₡63 000', () {
      final BorradorDeFactura b = _casoDeReferencia();

      expect(b.subtotal, Colones.de(63000));
      expect(b.total, Colones.de(63000));
    });

    test('con 10 % a los tenis y 10 % al total, el total es ₡54 000', () {
      final BorradorDeFactura b = _casoDeReferencia()
        ..aplicarDescuento(1, DescuentoPorcentaje(10))
        ..descuentoTotal = DescuentoPorcentaje(10);

      expect(b.total, Colones.de(54000));
    });

    test('el descuento del total va sobre el subtotal rebajado, no sobre el bruto', () {
      final BorradorDeFactura b = _casoDeReferencia()
        ..aplicarDescuento(1, DescuentoPorcentaje(10))
        ..descuentoTotal = DescuentoPorcentaje(10);

      expect(b.subtotal, Colones.de(60000), reason: 'la línea rebajada deja el subtotal en 60 000');
      expect(b.montoDescuentoTotal, Colones.de(6000), reason: '10 % de 60 000, no de 63 000');
      expect(b.total, Colones.de(54000), reason: 'y no 53 700, que es el error que se evita');
    });

    test('el mismo total llegando por un monto fijo', () {
      final BorradorDeFactura b = _casoDeReferencia()
        ..aplicarDescuento(1, DescuentoPorcentaje(10))
        ..descuentoTotal = DescuentoMonto(6000);

      expect(b.total, Colones.de(54000));
    });
  });

  group('los dos niveles usan el mismo camino', () {
    test('sin descuentos de línea, el del total va sobre el subtotal bruto', () {
      final BorradorDeFactura b = _casoDeReferencia()
        ..descuentoTotal = DescuentoPorcentaje(10);

      expect(b.montoDescuentoTotal, Colones.de(6300));
      expect(b.total, Colones.de(56700));
    });

    test('un descuento al total mayor que el subtotal deja el total en cero', () {
      final BorradorDeFactura b = _casoDeReferencia()
        ..descuentoTotal = DescuentoMonto(80000);

      expect(b.montoDescuentoTotal, Colones.de(63000));
      expect(b.total, Colones.cero);
    });

    test('el 100 % al total deja el total en cero', () {
      final BorradorDeFactura b = _casoDeReferencia()
        ..descuentoTotal = DescuentoPorcentaje(100);

      expect(b.total, Colones.cero);
    });

    test('el redondeo del total es el mismo que el de la línea', () {
      final BorradorDeFactura b = BorradorDeFactura()
        ..agregar(
          LineaProducto(
            id: 'l-1',
            orden: 0,
            descripcion: 'Gorra',
            cantidad: 1,
            precioUnitario: Colones.de(333),
            descuento: const SinDescuento(),
          ),
        )
        ..descuentoTotal = DescuentoPorcentaje(33);

      expect(b.montoDescuentoTotal, Colones.de(110));
      expect(b.total, Colones.de(223));
    });

    test('con el subtotal en cero, el descuento del total también es cero', () {
      final BorradorDeFactura b = _casoDeReferencia()
        ..aplicarDescuento(1, DescuentoPorcentaje(100))
        ..aplicarDescuento(2, DescuentoPorcentaje(100))
        ..aplicarDescuento(3, DescuentoPorcentaje(100))
        ..descuentoTotal = DescuentoPorcentaje(50);

      expect(b.subtotal, Colones.cero);
      expect(b.montoDescuentoTotal, Colones.cero);
      expect(b.total, Colones.cero);
    });
  });

  group('el total se recalcula, no se congela', () {
    test('poner el descuento del total antes o después de uno de línea da lo mismo', () {
      final BorradorDeFactura primeroElTotal = _casoDeReferencia()
        ..descuentoTotal = DescuentoPorcentaje(10)
        ..aplicarDescuento(1, DescuentoPorcentaje(10));

      final BorradorDeFactura primeroLaLinea = _casoDeReferencia()
        ..aplicarDescuento(1, DescuentoPorcentaje(10))
        ..descuentoTotal = DescuentoPorcentaje(10);

      expect(primeroElTotal.total, Colones.de(54000));
      expect(primeroElTotal.total, primeroLaLinea.total);
    });

    test('cambiar un descuento de línea después mueve el monto del total', () {
      final BorradorDeFactura b = _casoDeReferencia()
        ..descuentoTotal = DescuentoPorcentaje(10);

      expect(b.montoDescuentoTotal, Colones.de(6300));

      b.aplicarDescuento(1, DescuentoPorcentaje(10));

      expect(b.montoDescuentoTotal, Colones.de(6000), reason: 'el subtotal bajó, el monto también');
      expect(b.total, Colones.de(54000));
    });

    test('quitar una línea también lo mueve, y el descuento se conserva', () {
      final BorradorDeFactura b = _casoDeReferencia()
        ..descuentoTotal = DescuentoPorcentaje(10);

      b.quitar(3);

      expect(b.subtotal, Colones.de(53000));
      expect(b.montoDescuentoTotal, Colones.de(5300));
      expect(b.descuentoTotal, DescuentoPorcentaje(10), reason: 'el descuento no se pierde');
    });
  });

  group('un solo descuento por documento', () {
    test('aplicar otro descuento al total reemplaza al anterior', () {
      final BorradorDeFactura b = _casoDeReferencia()
        ..descuentoTotal = DescuentoPorcentaje(10)
        ..descuentoTotal = DescuentoPorcentaje(20);

      expect(b.montoDescuentoTotal, Colones.de(12600), reason: '20 % de 63 000, no 10 % y luego 20 %');
      expect(b.total, Colones.de(50400));
    });
  });
}
