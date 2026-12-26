import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

LineaProducto _producto(String nombre, int precio, {int orden = 1, int cantidad = 1}) =>
    LineaProducto(
      id: 'l-$orden',
      orden: orden,
      descripcion: nombre,
      cantidad: cantidad,
      precioUnitario: Colones.de(precio),
      descuento: const SinDescuento(),
    );

LineaServicio _servicio(String nombre, int precio, {int orden = 3}) => LineaServicio(
      id: 'l-$orden',
      orden: orden,
      descripcion: nombre,
      cantidad: 1,
      precioUnitario: Colones.de(precio),
      descuento: const SinDescuento(),
    );

Factura _factura(List<LineaDocumento> lineas, {String? clienteId}) => Factura(
      id: 'f-1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 1),
      fechaHora: DateTime.utc(2026, 8, 24, 15, 30),
      diaContable: DiaContable.deEmision(DateTime(2026, 8, 24, 15, 30)),
      clienteId: clienteId,
      usuarioId: 'u-1',
      dispositivoId: 'd-1',
      lineas: lineas,
      descuentoTotal: const SinDescuento(),
      estado: EstadoDeFactura.emitida,
      pagos: const <Pago>[],
    );

void main() {
  group('Factura — la aritmética', () {
    test('el subtotal es la suma de los subtotales de las líneas', () {
      final Factura factura = _factura(<LineaDocumento>[
        _producto('Tenis', 30000, orden: 1),
        _producto('Sudadera', 23000, orden: 2),
        _servicio('Arreglo de ruedo', 10000),
      ]);

      expect(factura.subtotal, Colones.de(63000));
    });

    test('sin descuentos, el total es igual al subtotal', () {
      final Factura factura = _factura(<LineaDocumento>[
        _producto('Tenis', 30000, orden: 1),
        _producto('Sudadera', 23000, orden: 2),
        _servicio('Arreglo de ruedo', 10000),
      ]);

      expect(factura.total, factura.subtotal);
      expect(factura.montoDescuentoTotal, Colones.cero);
    });

    test('una línea con cantidad multiplica antes de sumar', () {
      final Factura factura = _factura(<LineaDocumento>[
        _producto('Tenis', 30000, orden: 1, cantidad: 2),
        _servicio('Arreglo', 10000),
      ]);

      expect(factura.subtotal, Colones.de(70000));
    });

    test('con una sola línea, el subtotal es esa línea', () {
      final Factura factura = _factura(<LineaDocumento>[_producto('Tenis', 30000)]);

      expect(factura.subtotal, Colones.de(30000));
    });
  });

  group('Factura — lo que la vuelve completa por construcción', () {
    test('lleva número, día contable, usuario y equipo', () {
      final Factura factura = _factura(<LineaDocumento>[_producto('Tenis', 30000)]);

      expect(factura.numero.presentado, 'F-0001');
      expect(factura.diaContable.texto, '2026-08-24');
      expect(factura.usuarioId, 'u-1');
      expect(factura.dispositivoId, 'd-1');
    });

    test('puede no llevar cliente', () {
      final Factura factura = _factura(<LineaDocumento>[_producto('Tenis', 30000)]);

      expect(factura.clienteId, isNull);
    });

    test('lleva el cliente cuando se eligió uno', () {
      final Factura factura = _factura(
        <LineaDocumento>[_producto('Tenis', 30000)],
        clienteId: 'c-7',
      );

      expect(factura.clienteId, 'c-7');
    });

    test('no puede existir sin líneas', () {
      expect(
        () => _factura(<LineaDocumento>[]),
        throwsA(isA<DocumentoSinLineas>()),
      );
    });

    test('sus líneas no se pueden modificar desde afuera', () {
      final Factura factura = _factura(<LineaDocumento>[_producto('Tenis', 30000)]);

      expect(
        () => factura.lineas.add(_producto('Colado', 1, orden: 9)),
        throwsUnsupportedError,
      );
    });

    test('nace emitida', () {
      expect(
        _factura(<LineaDocumento>[_producto('Tenis', 30000)]).estado,
        EstadoDeFactura.emitida,
      );
    });
  });

  group('Factura — qué es y cómo se etiqueta', () {
    test('es un Documento', () {
      expect(_factura(<LineaDocumento>[_producto('Tenis', 30000)]), isA<Documento>());
    });

    test('se etiqueta FACTURA', () {
      expect(_factura(<LineaDocumento>[_producto('Tenis', 30000)]).etiqueta, 'FACTURA');
    });

    test('se persiste con tipo FACTURA', () {
      expect(_factura(<LineaDocumento>[_producto('Tenis', 30000)]).tipoPersistido, 'FACTURA');
    });
  });

  group('EstadoDeFactura — la clave que se guarda', () {
    test('ida y vuelta por la clave, para los estados que existen', () {
      for (final EstadoDeFactura estado in EstadoDeFactura.values) {
        expect(EstadoDeFactura.desdeClave(estado.clave), estado);
      }
    });

    test('una clave desconocida lanza nombrándola', () {
      expect(
        () => EstadoDeFactura.desdeClave('NO_EXISTE'),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.toString(),
            'menciona la clave',
            contains('NO_EXISTE'),
          ),
        ),
      );
    });
  });

  group('EstadoDeFactura — qué cuenta como venta', () {
    test('emitida, pagada y fiada cuentan; anulada no', () {
      expect(
        EstadoDeFactura.values.where((EstadoDeFactura e) => e.cuentaComoVenta).toList(),
        <EstadoDeFactura>[EstadoDeFactura.emitida, EstadoDeFactura.pagada, EstadoDeFactura.fiada],
      );
    });
  });

  group('Factura — la anulación va con su estado', () {
    final Anulacion registro = Anulacion(
      id: 'an-1',
      facturaId: 'f-1',
      usuarioId: 'u-1',
      motivo: MotivoDeAnulacion('Se registró dos veces'),
      fechaHora: DateTime.utc(2026, 8, 25, 9),
      montoPorDevolver: null,
    );

    Factura facturaCon(EstadoDeFactura estado, Anulacion? anulacion) => Factura(
          id: 'f-1',
          numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 1),
          fechaHora: DateTime.utc(2026, 8, 24, 15, 30),
          diaContable: DiaContable.deEmision(DateTime(2026, 8, 24, 15, 30)),
          clienteId: null,
          usuarioId: 'u-1',
          dispositivoId: 'd-1',
          lineas: <LineaDocumento>[_producto('Tenis', 30000)],
          descuentoTotal: const SinDescuento(),
          estado: estado,
          pagos: const <Pago>[],
          anulacion: anulacion,
        );

    test('una anulada lleva su anulación', () {
      expect(facturaCon(EstadoDeFactura.anulada, registro).anulacion, same(registro));
    });

    test('una anulada SIN su anulación no se construye', () {
      expect(() => facturaCon(EstadoDeFactura.anulada, null), throwsArgumentError);
    });

    test('una anulación con cualquier otro estado tampoco', () {
      for (final EstadoDeFactura estado in EstadoDeFactura.values) {
        if (estado == EstadoDeFactura.anulada) {
          continue;
        }
        expect(
          () => facturaCon(estado, registro),
          throwsArgumentError,
          reason: 'Una factura ${estado.name} con registro de anulación diría dos cosas a la vez.',
        );
      }
    });

    test('una factura sin anular se sigue construyendo sin anulación', () {
      expect(_factura(<LineaDocumento>[_producto('Tenis', 30000)]).anulacion, isNull);
    });
  });
}
