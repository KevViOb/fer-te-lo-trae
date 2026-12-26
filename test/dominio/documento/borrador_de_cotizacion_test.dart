import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final DateTime _ahora = DateTime.utc(2026, 9, 3, 15, 30);

LineaProducto _producto(String nombre, int precio) => LineaProducto(
      id: 'l-$nombre',
      orden: 0,
      descripcion: nombre,
      cantidad: 1,
      precioUnitario: Colones.de(precio),
      descuento: const SinDescuento(),
    );

LineaServicio _servicio(String nombre, int precio) => LineaServicio(
      id: 'l-$nombre',
      orden: 0,
      descripcion: nombre,
      cantidad: 1,
      precioUnitario: Colones.de(precio),
      descuento: const SinDescuento(),
    );

BorradorDeCotizacion _borrador() =>
    BorradorDeCotizacion(venceEl: Vencimiento.porOmision(_ahora));

void main() {
  group('el vencimiento', () {
    test('nace con el que se le dio, que es el de tres días', () {
      expect(_borrador().venceEl.cuando, DateTime.utc(2026, 9, 6, 15, 30));
    });

    test('se puede cambiar antes de emitir', () {
      final BorradorDeCotizacion borrador = _borrador()
        ..venceEl = Vencimiento.el(DateTime.utc(2026, 9, 20, 17), desde: _ahora);

      expect(borrador.venceEl.cuando, DateTime.utc(2026, 9, 20, 17));
    });
  });

  group('hereda las reglas de armado del documento', () {
    test('numera las líneas en orden y sin huecos', () {
      final BorradorDeCotizacion borrador = _borrador()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_producto('Sudadera', 23000))
        ..agregar(_servicio('Arreglo', 10000));

      borrador.quitar(2);

      expect(borrador.lineas.map((dynamic l) => l.orden), <int>[1, 2]);
    });

    test('sin líneas de venta no se puede emitir', () {
      expect(
        _borrador().exigirEmisible,
        throwsA(isA<DocumentoSinLineas>()),
      );
    });

    test('la cascada de la decisión da los ₡54 000 del ejemplo de referencia', () {
      final BorradorDeCotizacion borrador = _borrador()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_producto('Sudadera', 23000))
        ..agregar(_servicio('Arreglo', 10000));

      borrador.aplicarDescuento(1, DescuentoPorcentaje(10));
      borrador.descuentoTotal = DescuentoPorcentaje(10);

      expect(borrador.subtotal, Colones.de(60000));
      expect(borrador.total, Colones.de(54000));
    });

    test('los descuentos excesivos se calculan igual que en una factura', () {
      final BorradorDeCotizacion borrador = _borrador()..agregar(_producto('Tenis', 30000));

      borrador.aplicarDescuento(1, DescuentoPorcentaje(41));

      expect(borrador.descuentosExcesivos, hasLength(1));
    });

    test('un descuento del total excesivo también se ve, sin ninguna línea rebajada', () {
      final BorradorDeCotizacion borrador = _borrador()..agregar(_producto('Tenis', 30000));

      borrador.descuentoTotal = DescuentoPorcentaje(60);

      expect(borrador.descuentosExcesivos, hasLength(1));
    });
  });
}
