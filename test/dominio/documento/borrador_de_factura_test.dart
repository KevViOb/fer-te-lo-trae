import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_envio.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

LineaProducto _producto(String nombre, int precio, {int cantidad = 1}) => LineaProducto(
      id: 'l-$nombre',
      orden: 0,
      descripcion: nombre,
      cantidad: cantidad,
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

LineaEnvio _envio(int monto) => LineaEnvio(
      id: 'l-envio-$monto',
      orden: 0,
      monto: Colones.de(monto),
      descuento: const SinDescuento(),
    );

void main() {
  group('BorradorDeFactura — agregar', () {
    test('nace vacío y sin total', () {
      final BorradorDeFactura borrador = BorradorDeFactura();

      expect(borrador.lineas, isEmpty);
      expect(borrador.subtotal, Colones.cero);
      expect(borrador.total, Colones.cero);
    });

    test('agregar una línea la muestra con su subtotal y actualiza el total', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000));

      expect(borrador.lineas, hasLength(1));
      expect(borrador.lineas.single.subtotal, Colones.de(30000));
      expect(borrador.total, Colones.de(30000));
    });

    test('cada línea agregada suma al total', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_producto('Sudadera', 23000))
        ..agregar(_servicio('Arreglo de ruedo', 10000));

      expect(borrador.subtotal, Colones.de(63000));
      expect(borrador.total, Colones.de(63000));
    });

    test('las líneas se numeran desde uno, en el orden en que entraron', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_producto('Sudadera', 23000))
        ..agregar(_servicio('Arreglo', 10000));

      expect(borrador.lineas.map((LineaDocumento l) => l.orden), <int>[1, 2, 3]);
      expect(
        borrador.lineas.map((LineaDocumento l) => l.descripcion),
        <String>['Tenis', 'Sudadera', 'Arreglo'],
      );
    });
  });

  group('BorradorDeFactura — el tope de un documento', () {
    test('justo en el tope entra, y un colón más se rechaza sin tocar lo que había', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('casa', Colones.tope - 1))
        ..agregar(_producto('llavero', 1));
      expect(borrador.total.monto, Colones.tope);

      expect(
        () => borrador.agregar(_producto('otro', 1)),
        throwsA(isA<ImporteExcesivo>()
            .having((ImporteExcesivo e) => e.motivo, 'motivo', contains('₡999 999 999 999'))),
      );
      expect(borrador.lineas, hasLength(2));
      expect(borrador.total.monto, Colones.tope);
    });

    test('cuenta lo que vale antes de rebajar', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('casa', Colones.tope))
        ..aplicarDescuento(1, DescuentoPorcentaje(100));
      expect(borrador.total, Colones.cero);

      expect(() => borrador.agregar(_producto('otro', 1)), throwsA(isA<ImporteExcesivo>()));
    });
  });

  group('BorradorDeFactura — quitar', () {
    test('quitar recalcula el total', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_producto('Sudadera', 23000))
        ..agregar(_servicio('Arreglo', 10000));

      borrador.quitar(2);

      expect(borrador.total, Colones.de(40000));
    });

    test('quitar la del medio renumera las de atrás, sin dejar hueco', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_producto('Sudadera', 23000))
        ..agregar(_servicio('Arreglo', 10000));

      borrador.quitar(2);

      expect(borrador.lineas.map((LineaDocumento l) => l.orden), <int>[1, 2]);
      expect(borrador.lineas.map((LineaDocumento l) => l.descripcion), <String>['Tenis', 'Arreglo']);
    });

    test('quitar la primera renumera todas', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_producto('Sudadera', 23000));

      borrador.quitar(1);

      expect(borrador.lineas.map((LineaDocumento l) => l.orden), <int>[1]);
      expect(borrador.lineas.single.descripcion, 'Sudadera');
    });

    test('quitar un orden que no existe no rompe ni cambia nada', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000));

      borrador.quitar(7);

      expect(borrador.lineas, hasLength(1));
      expect(borrador.total, Colones.de(30000));
    });

    test('agregar después de quitar sigue la numeración sin hueco', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_producto('Sudadera', 23000));

      borrador.quitar(1);
      borrador.agregar(_servicio('Arreglo', 10000));

      expect(borrador.lineas.map((LineaDocumento l) => l.orden), <int>[1, 2]);
    });
  });

  group('BorradorDeFactura — cuándo se puede emitir', () {
    test('un borrador vacío no se puede emitir', () {
      final BorradorDeFactura borrador = BorradorDeFactura();

      expect(borrador.esEmisible, isFalse);
      expect(borrador.exigirEmisible, throwsA(isA<DocumentoSinLineas>()));
    });

    test('con al menos una línea se puede emitir', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000));

      expect(borrador.esEmisible, isTrue);
      expect(borrador.exigirEmisible, returnsNormally);
    });

    test('quitar la última línea vuelve a impedir la emisión', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000));

      borrador.quitar(1);

      expect(borrador.lineas, isEmpty);
      expect(borrador.esEmisible, isFalse);
      expect(borrador.exigirEmisible, throwsA(isA<DocumentoSinLineas>()));
    });

    test('el mensaje explica que hace falta al menos un artículo', () {
      final BorradorDeFactura borrador = BorradorDeFactura();

      expect(
        () => borrador.exigirEmisible(),
        throwsA(
          isA<DocumentoSinLineas>().having(
            (DocumentoSinLineas e) => e.motivo,
            'motivo',
            contains('artículo'),
          ),
        ),
      );
    });
  });

  group('BorradorDeFactura — el cliente es opcional', () {
    test('nace sin cliente', () {
      expect(BorradorDeFactura().clienteId, isNull);
    });

    test('se le puede asignar uno y quitárselo', () {
      final BorradorDeFactura borrador = BorradorDeFactura()..clienteId = 'c-7';
      expect(borrador.clienteId, 'c-7');

      borrador.clienteId = null;
      expect(borrador.clienteId, isNull);
    });
  });

  group('BorradorDeFactura — el envío', () {
    test('una factura cuya única línea es el envío no se puede emitir', () {
      final BorradorDeFactura borrador = BorradorDeFactura()..agregar(_envio(3000));

      expect(borrador.lineas, hasLength(1));
      expect(borrador.esEmisible, isFalse);
      expect(borrador.exigirEmisible, throwsA(isA<DocumentoSinLineas>()));
    });

    test('con un producto y su envío sí se puede emitir', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_envio(3000));

      expect(borrador.esEmisible, isTrue);
      expect(borrador.total, Colones.de(33000));
    });

    test('un segundo envío no entra al documento', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_envio(3000));

      try {
        borrador.agregar(_envio(4000));
      } on Object {
        // Un fallo acá no cambia el resultado.
      }

      expect(borrador.lineas.whereType<LineaEnvio>(), hasLength(1));
      expect(borrador.total, Colones.de(33000));
    });

    test('el segundo envío se rechaza con un motivo que se puede mostrar', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_envio(3000));

      expect(
        () => borrador.agregar(_envio(4000)),
        throwsA(
          isA<LineaNoRepetible>().having(
            (LineaNoRepetible e) => e.motivo,
            'motivo',
            allOf(contains('envío'), contains('única por documento')),
          ),
        ),
      );
    });

    test('la unicidad es del envío y no de las líneas en general', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_producto('Sudadera', 23000))
        ..agregar(_servicio('Arreglo', 10000))
        ..agregar(_servicio('Bastilla', 4000));

      expect(borrador.lineas, hasLength(4));
    });

    test('la excepción se identifica y arrastra su motivo', () {
      const LineaNoRepetible fallo = LineaNoRepetible('El envío es único');

      expect(fallo.toString(), 'LineaNoRepetible: El envío es único');
    });

    test('quitar el envío permite volver a ponerlo', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_envio(3000));

      borrador.quitar(2);
      borrador.agregar(_envio(4000));

      expect(borrador.lineas.whereType<LineaEnvio>(), hasLength(1));
      expect(borrador.total, Colones.de(34000));
    });

    test('el envío entra en la base del descuento del total', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000))
        ..agregar(_producto('Sudadera', 23000))
        ..agregar(_servicio('Arreglo', 10000))
        ..agregar(_envio(3000))
        ..descuentoTotal = DescuentoPorcentaje(10);

      expect(borrador.subtotal, Colones.de(66000));
      expect(borrador.montoDescuentoTotal, Colones.de(6600));
      expect(borrador.total, Colones.de(59400));
    });
  });

  group('BorradorDeFactura — no se puede tocar por la espalda', () {
    test('la lista que expone no es la suya', () {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000));

      expect(
        () => borrador.lineas.add(_producto('Colado', 1)),
        throwsUnsupportedError,
      );
    });
  });

  group('cambiar el documento descarta lo cobrado', () {
    BorradorDeFactura cobrada() {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(_producto('Tenis', 30000));
      borrador.agregarPago(
        PagoEfectivo(
          id: 'p-1',
          monto: Colones.de(30000),
          efectivoEntregado: Colones.de(30000),
          fechaHora: DateTime.utc(2026, 9, 3, 15, 30),
        ),
      );
      return borrador;
    }

    test('agregar una línea lo descarta', () {
      final BorradorDeFactura borrador = cobrada();
      expect(borrador.estaCobrado, isTrue);

      borrador.agregar(_producto('Sudadera', 23000));

      expect(borrador.pagos, isEmpty);
      expect(borrador.estaCobrado, isFalse);
    });

    test('quitar una línea lo descarta', () {
      final BorradorDeFactura borrador = cobrada()..agregar(_producto('Sudadera', 23000));
      borrador.agregarPago(
        PagoEfectivo(
          id: 'p-2',
          monto: Colones.de(53000),
          efectivoEntregado: Colones.de(53000),
          fechaHora: DateTime.utc(2026, 9, 3, 15, 30),
        ),
      );
      expect(borrador.estaCobrado, isTrue);

      borrador.quitar(2);

      expect(borrador.pagos, isEmpty);
    });

    test('rebajar una línea lo descarta', () {
      final BorradorDeFactura borrador = cobrada();

      borrador.aplicarDescuento(1, DescuentoPorcentaje(10));

      expect(borrador.pagos, isEmpty);
    });

    test('rebajar el total lo descarta', () {
      final BorradorDeFactura borrador = cobrada();

      borrador.descuentoTotal = DescuentoPorcentaje(10);

      expect(borrador.pagos, isEmpty);
    });
  });

  group('BorradorDeFactura — el fiado', () {
    PagoEfectivo pago(int monto) => PagoEfectivo(
          id: 'p-$monto',
          monto: Colones.de(monto),
          efectivoEntregado: Colones.de(monto),
          fechaHora: DateTime.utc(2026, 9, 3, 15, 30),
        );

    BorradorDeFactura deSesentaMil() => BorradorDeFactura()
      ..agregar(_producto('Tenis', 30000))
      ..agregar(_producto('Sudadera', 30000));

    test('sin fiar, nada cambia: lo de la historia sigue dando lo mismo', () {
      final BorradorDeFactura borrador = deSesentaMil();

      expect(borrador.seFia, isFalse);
      expect(borrador.montoFiado, Colones.cero);
      expect(borrador.estaCobrado, isFalse);
    });

    test('fiar el total: cero pagos y la venta queda cobrada', () {
      final BorradorDeFactura borrador = deSesentaMil()..marcarFiada(fiada: true);

      expect(borrador.montoFiado, Colones.de(60000));
      expect(borrador.estaCobrado, isTrue);
    });

    test('fiar parte: lo fiado es exactamente el faltante', () {
      final BorradorDeFactura borrador = deSesentaMil()
        ..agregarPago(pago(20000))
        ..marcarFiada(fiada: true);

      expect(borrador.montoFiado, Colones.de(40000));
      expect(borrador.estaCobrado, isTrue);
    });

    test('pagando todo, fiar no deja nada que cobrar', () {
      final BorradorDeFactura borrador = deSesentaMil()
        ..agregarPago(pago(60000))
        ..marcarFiada(fiada: true);

      expect(borrador.montoFiado, Colones.cero);
      expect(borrador.estaCobrado, isTrue);
    });

    test('el excedente sigue rechazándose con el fiado puesto', () {
      final BorradorDeFactura borrador = deSesentaMil()
        ..agregarPago(PagoEfectivo(
          id: 'p-exceso',
          monto: Colones.de(70000),
          efectivoEntregado: Colones.de(70000),
          fechaHora: DateTime.utc(2026, 9, 3, 15, 30),
        ))
        ..marcarFiada(fiada: true);

      expect(borrador.montoFiado, Colones.cero);
      expect(borrador.estaCobrado, isFalse);
    });

    test('desmarcar el fiado lo devuelve a como estaba', () {
      final BorradorDeFactura borrador = deSesentaMil()
        ..marcarFiada(fiada: true)
        ..marcarFiada(fiada: false);

      expect(borrador.montoFiado, Colones.cero);
      expect(borrador.estaCobrado, isFalse);
    });

    test('cambiar el documento descarta el fiado, igual que los pagos', () {
      final BorradorDeFactura borrador = deSesentaMil()..marcarFiada(fiada: true);
      expect(borrador.estaCobrado, isTrue);

      borrador.agregar(_producto('Gorra', 5000));

      expect(borrador.seFia, isFalse);
      expect(borrador.montoFiado, Colones.cero);
      expect(borrador.estaCobrado, isFalse);
    });

    test('rebajar el total también lo descarta', () {
      final BorradorDeFactura borrador = deSesentaMil()..marcarFiada(fiada: true);

      borrador.descuentoTotal = DescuentoPorcentaje(10);

      expect(borrador.seFia, isFalse);
    });
  });
}
