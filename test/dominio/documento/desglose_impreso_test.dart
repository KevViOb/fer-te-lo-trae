import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/desglose_impreso.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final DateTime _ahora = DateTime.utc(2026, 8, 30, 15, 30);

LineaDocumento _linea({
  required String descripcion,
  required int precio,
  int cantidad = 1,
  Descuento descuento = const SinDescuento(),
  int orden = 1,
}) =>
    LineaProducto(
      id: 'l-$orden',
      orden: orden,
      descripcion: descripcion,
      cantidad: cantidad,
      precioUnitario: Colones.de(precio),
      descuento: descuento,
    );

Documento _factura(
  List<LineaDocumento> lineas, {
  Descuento descuentoTotal = const SinDescuento(),
}) =>
    Factura(
      id: 'f-1',
      numero: NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
      fechaHora: _ahora,
      clienteId: null,
      usuarioId: 'id-rafael',
      dispositivoId: 'uuid-computadora',
      lineas: lineas,
      descuentoTotal: descuentoTotal,
      diaContable: DiaContable.deEmision(_ahora),
      estado: EstadoDeFactura.emitida,
      pagos: const <Pago>[],
    );

Documento _casoDeReferencia() => Factura(
      id: 'f-1',
      numero: NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
      fechaHora: _ahora,
      clienteId: null,
      usuarioId: 'id-rafael',
      dispositivoId: 'uuid-computadora',
      lineas: <LineaDocumento>[
        _linea(descripcion: 'Tenis', precio: 30000, descuento: DescuentoPorcentaje(10)),
        _linea(descripcion: 'Sudadera', precio: 23000, orden: 2),
        LineaServicio(
          id: 'l-3',
          orden: 3,
          descripcion: 'Arreglo de ruedo',
          cantidad: 1,
          precioUnitario: Colones.de(10000),
          descuento: const SinDescuento(),
        ),
      ],
      descuentoTotal: DescuentoPorcentaje(10),
      diaContable: DiaContable.deEmision(_ahora),
      estado: EstadoDeFactura.emitida,
      pagos: const <Pago>[],
    );

/// Vuelve a leer el entero desde la cadena impresa.
int _leido(String celda) {
  final String digitos = celda.replaceAll(RegExp(r'[^0-9]'), '');
  return digitos.isEmpty ? 0 : int.parse(digitos);
}

void main() {
  group('la resta cierra en la línea', () {
    test('₡30 000 con 10 % → ₡30 000 − ₡3 000 = ₡27 000', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(
        _factura(<LineaDocumento>[
          _linea(descripcion: 'Tenis', precio: 30000, descuento: DescuentoPorcentaje(10)),
        ]),
      );

      final RenglonImpreso renglon = desglose.renglones.single;

      expect(_leido(renglon.precio) * int.parse(renglon.cantidad) - _leido(renglon.descuento),
          _leido(renglon.importe));
    });

    test('con cantidad 2: 2 × ₡30 000 − ₡6 000 = ₡54 000', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(
        _factura(<LineaDocumento>[
          _linea(
            descripcion: 'Tenis',
            precio: 30000,
            cantidad: 2,
            descuento: DescuentoPorcentaje(10),
          ),
        ]),
      );

      final RenglonImpreso renglon = desglose.renglones.single;

      expect(renglon.cantidad, '2');
      expect(renglon.precio, '₡30 000');
      expect(renglon.descuento, '₡6 000');
      expect(renglon.importe, '₡54 000');
    });
  });

  group('la resta cierra en el bloque de totales', () {
    test('el caso de referencia: ₡60 000 − ₡6 000 = ₡54 000', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(_casoDeReferencia());

      expect(desglose.subtotal, '₡60 000');
      expect(desglose.descuentoDelTotal, isNotNull);
      expect(desglose.total, '₡54 000');

      expect(desglose.descuentoDelTotal!.importe, '−₡6 000');

      expect(
        _leido(desglose.subtotal) - _leido(desglose.descuentoDelTotal!.importe),
        _leido(desglose.total),
      );
    });
  });

  group('la resta cierra siempre, no solo en el caso elegido', () {
    final List<Descuento> descuentos = <Descuento>[
      const SinDescuento(),
      DescuentoMonto(3000),
      DescuentoPorcentaje(10),
      DescuentoPorcentaje(41),
      DescuentoPorcentaje(100),
    ];

    for (final Descuento deLinea in descuentos) {
      for (final Descuento delTotal in descuentos) {
        for (final int cantidad in <int>[1, 3]) {
          test('línea $deLinea × $cantidad, total $delTotal', () {
            final DesgloseImpreso desglose = DesgloseImpreso.de(
              _factura(
                <LineaDocumento>[
                  _linea(
                    descripcion: 'Tenis',
                    precio: 23450,
                    cantidad: cantidad,
                    descuento: deLinea,
                  ),
                  _linea(descripcion: 'Sudadera', precio: 7770, orden: 2),
                ],
                descuentoTotal: delTotal,
              ),
            );

            for (final RenglonImpreso r in desglose.renglones) {
              expect(
                _leido(r.precio) * int.parse(r.cantidad) - _leido(r.descuento),
                _leido(r.importe),
                reason: 'La línea «${r.detalle}» no cuadra en el papel.',
              );
            }

            final int rebajaTotal = desglose.descuentoDelTotal == null
                ? 0
                : _leido(desglose.descuentoDelTotal!.importe);
            expect(
              _leido(desglose.subtotal) - rebajaTotal,
              _leido(desglose.total),
              reason: 'El bloque de totales no cuadra en el papel.',
            );
          });
        }
      }
    }
  });

  group('lo que el cliente lee', () {
    test('las tres celdas, carácter por carácter', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(
        _factura(<LineaDocumento>[
          _linea(descripcion: 'Tenis', precio: 30000, descuento: DescuentoPorcentaje(10)),
        ]),
      );

      final RenglonImpreso renglon = desglose.renglones.single;

      expect(renglon.precio, '₡30 000');
      expect(renglon.descuento, '₡3 000');
      expect(renglon.importe, '₡27 000');
    });

    test('el detalle es el que el dominio arma', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(
        _factura(<LineaDocumento>[_linea(descripcion: 'Tenis', precio: 30000)]),
      );

      expect(desglose.renglones.single.detalle, 'Tenis');
    });

    test('un descuento en colones se lee igual que uno en porcentaje', () {
      final DesgloseImpreso enColones = DesgloseImpreso.de(
        _factura(<LineaDocumento>[
          _linea(descripcion: 'Tenis', precio: 30000, descuento: DescuentoMonto(3000)),
        ]),
      );

      expect(enColones.renglones.single.descuento, '₡3 000');
    });
  });

  group('el bloque de totales', () {
    test('el renglón del descuento se lee como una frase', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(_casoDeReferencia());

      expect(desglose.descuentoDelTotal!.etiqueta, 'Descuento del 10 %');
    });

    test('un descuento del total en colones también se nombra', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(
        _factura(
          <LineaDocumento>[_linea(descripcion: 'Tenis', precio: 30000)],
          descuentoTotal: DescuentoMonto(5000),
        ),
      );

      expect(desglose.descuentoDelTotal!.etiqueta, 'Descuento de ₡5 000');
      expect(desglose.descuentoDelTotal!.importe, '−₡5 000');
    });
  });

  group('sin rebaja no hay ruido', () {
    test('ninguna línea con descuento → no hay columna', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(
        _factura(<LineaDocumento>[
          _linea(descripcion: 'Tenis', precio: 30000),
          _linea(descripcion: 'Sudadera', precio: 23000, orden: 2),
        ]),
      );

      expect(desglose.conColumnaDeDescuento, isFalse);
    });

    test('sin descuento del total → no hay renglón', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(
        _factura(<LineaDocumento>[_linea(descripcion: 'Tenis', precio: 30000)]),
      );

      expect(desglose.descuentoDelTotal, isNull);
    });

    test('una línea rebajada y dos sin rebajar: celda vacía, no ₡0', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(
        _factura(<LineaDocumento>[
          _linea(descripcion: 'Tenis', precio: 30000, descuento: DescuentoPorcentaje(10)),
          _linea(descripcion: 'Sudadera', precio: 23000, orden: 2),
          _linea(descripcion: 'Gorra', precio: 5000, orden: 3),
        ]),
      );

      expect(desglose.conColumnaDeDescuento, isTrue);
      expect(desglose.renglones[0].descuento, '₡3 000');
      expect(desglose.renglones[1].descuento, isEmpty);
      expect(desglose.renglones[2].descuento, isEmpty);
    });
  });

  group('los bordes', () {
    test('una línea al 100 %: el precio final es ₡0 y el regalo se muestra', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(
        _factura(<LineaDocumento>[
          _linea(descripcion: 'Tenis', precio: 30000, descuento: DescuentoPorcentaje(100)),
        ]),
      );

      expect(desglose.renglones.single.descuento, '₡30 000');
      expect(desglose.renglones.single.importe, '₡0');
    });

    test('una línea de ₡0 se imprime como cualquier otra', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(
        _factura(<LineaDocumento>[_linea(descripcion: 'Llavero de regalo', precio: 0)]),
      );

      expect(desglose.renglones.single.precio, '₡0');
      expect(desglose.renglones.single.importe, '₡0');
      expect(desglose.conColumnaDeDescuento, isFalse);
    });

    test('un descuento del total mayor que el subtotal se muestra topado', () {
      final DesgloseImpreso desglose = DesgloseImpreso.de(
        _factura(
          <LineaDocumento>[_linea(descripcion: 'Tenis', precio: 30000)],
          descuentoTotal: DescuentoMonto(80000),
        ),
      );

      expect(desglose.descuentoDelTotal!.importe, '−₡30 000');
      expect(desglose.total, '₡0');
    });
  });
}
