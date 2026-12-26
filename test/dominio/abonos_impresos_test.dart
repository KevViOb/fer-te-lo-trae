import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final DateTime _venta = DateTime.utc(2026, 12, 1, 15);
final DateTime _hoy = DateTime.utc(2026, 12, 26, 15);

Pago _sinpe(int monto, {int dias = 0}) => PagoElectronico(
      id: 's-$monto-$dias',
      monto: Colones.de(monto),
      fechaHora: _venta.add(Duration(days: dias)),
      canal: CanalElectronico.sinpe,
    );

Abono _abono(Pago pago) => Abono(
      pago: pago,
      cuentaId: 'cta',
      diaContable: DiaContable.deEmision(pago.fechaHora),
      usuarioId: 'u-1',
    );

Factura _factura(
  EstadoDeFactura estado, {
  int precio = 22000,
  List<Pago> pagos = const <Pago>[],
  Descuento descuento = const SinDescuento(),
}) =>
    Factura(
      id: 'f-1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
      fechaHora: _venta,
      diaContable: DiaContable.deEmision(_venta),
      clienteId: 'c-1',
      usuarioId: 'u-1',
      dispositivoId: 'd-1',
      lineas: <LineaDocumento>[
        LineaProducto(
          id: 'l-1',
          orden: 1,
          descripcion: 'Tenis',
          cantidad: 1,
          precioUnitario: Colones.de(precio),
          descuento: const SinDescuento(),
        ),
      ],
      descuentoTotal: descuento,
      estado: estado,
      pagos: pagos,
      anulacion: estado == EstadoDeFactura.anulada
          ? Anulacion(
              id: 'an-1',
              facturaId: 'f-1',
              motivo: MotivoDeAnulacion('Se registró dos veces'),
              usuarioId: 'u-1',
              fechaHora: _hoy,
              montoPorDevolver: null,
            )
          : null,
    );

AbonosImpresos? _de(Factura factura, [List<Pago> abonos = const <Pago>[], String? este]) =>
    AbonosImpresos.de(factura, abonos: abonos.map(_abono).toList(), al: _hoy, abonoId: este);

void main() {
  test('lo pagado al vender es el primer abono, y después van los demás', () {
    final AbonosImpresos abonos = _de(
      _factura(EstadoDeFactura.fiada, pagos: <Pago>[
        PagoEfectivo(
          id: 'e-1',
          monto: Colones.de(5000),
          fechaHora: _venta,
          efectivoEntregado: Colones.de(10000),
        ),
      ]),
      <Pago>[_sinpe(7000, dias: 3), _sinpe(3000, dias: 9)],
    )!;

    expect(
      abonos.renglones.map((AbonoImpreso a) => (a.fechaHora, a.forma, a.monto)),
      <(DateTime, String, String)>[
        (_venta, 'Efectivo', '₡5 000'),
        (_venta.add(const Duration(days: 3)), 'SINPE Móvil', '₡7 000'),
        (_venta.add(const Duration(days: 9)), 'SINPE Móvil', '₡3 000'),
      ],
    );
    expect(abonos.totalAbonado, '₡15 000');
    expect(abonos.saldo, '₡7 000');
    expect(abonos.pagadoDeMas, isNull);
    expect(abonos.al, _hoy);
  });

  test('lo pagado al vender lleva la fecha de la venta aunque se haya corregido después', () {
    final AbonosImpresos abonos = _de(
      _factura(EstadoDeFactura.fiada, pagos: <Pago>[_sinpe(15000, dias: 19)]),
      <Pago>[_sinpe(3000, dias: 4)],
    )!;

    expect(
      abonos.renglones.map((AbonoImpreso a) => a.fechaHora),
      <DateTime>[_venta, _venta.add(const Duration(days: 4))],
    );
  });

  test('sin nada pagado, cero abonado y el saldo completo', () {
    final AbonosImpresos abonos = _de(_factura(EstadoDeFactura.fiada))!;

    expect(abonos.renglones, isEmpty);
    expect(abonos.totalAbonado, '₡0');
    expect(abonos.saldo, '₡22 000');
  });

  test('terminada de pagar conserva los abonos y no tiene saldo', () {
    final AbonosImpresos abonos = _de(
      _factura(EstadoDeFactura.pagada, pagos: <Pago>[_sinpe(15000)]),
      <Pago>[_sinpe(7000, dias: 2)],
    )!;

    expect(abonos.renglones, hasLength(2));
    expect(abonos.totalAbonado, '₡22 000');
    expect(abonos.saldo, isNull);
  });

  test('pagada completa desde el inicio no lleva nada', () {
    expect(_de(_factura(EstadoDeFactura.pagada, pagos: <Pago>[_sinpe(22000)])), isNull);
    expect(_de(_factura(EstadoDeFactura.emitida)), isNull);
  });

  test('anulada no lleva nada, aunque tenga abonos', () {
    expect(_de(_factura(EstadoDeFactura.anulada), <Pago>[_sinpe(7000)]), isNull);
  });

  test('pagada de más, la suma cierra', () {
    final AbonosImpresos abonos = _de(
      _factura(EstadoDeFactura.pagada),
      <Pago>[_sinpe(22000), _sinpe(5000, dias: 1)],
    )!;

    expect(abonos.totalAbonado, '₡27 000');
    expect(abonos.saldo, isNull);
    expect(abonos.pagadoDeMas, '₡5 000');
  });

  test('el saldo sale del total con la rebaja, no del subtotal', () {
    final AbonosImpresos abonos = _de(
      _factura(EstadoDeFactura.fiada, descuento: DescuentoMonto(2000), pagos: <Pago>[
        _sinpe(15000),
      ]),
    )!;

    expect(abonos.saldo, '₡5 000');
  });

  group('el abono del que el papel es la prueba', () {
    List<String> montos(AbonosImpresos abonos) =>
        abonos.otros.map((AbonoImpreso a) => a.monto).toList();

    test('sin decir cuál, es el último, y los demás son los anteriores', () {
      final AbonosImpresos abonos = _de(
        _factura(EstadoDeFactura.fiada, pagos: <Pago>[_sinpe(5000)]),
        <Pago>[_sinpe(7000, dias: 3), _sinpe(3000, dias: 9)],
      )!;

      expect(abonos.este!.numero, 3);
      expect(abonos.este!.abono.monto, '₡3 000');
      expect(abonos.este!.abono.fechaHora, _venta.add(const Duration(days: 9)));
      expect(montos(abonos), <String>['₡5 000', '₡7 000']);
      expect(abonos.tituloDeOtros, 'Abonos anteriores');
      expect(abonos.totalAbonado, '₡15 000');
    });

    test('el que se dice, aunque haya llegado otro más nuevo', () {
      final AbonosImpresos abonos = _de(
        _factura(EstadoDeFactura.fiada, pagos: <Pago>[_sinpe(5000)]),
        <Pago>[_sinpe(7000, dias: 3), _sinpe(3000, dias: 9)],
        's-7000-3',
      )!;

      expect(abonos.este!.numero, 2);
      expect(abonos.este!.abono.monto, '₡7 000');
      expect(montos(abonos), <String>['₡5 000', '₡3 000']);
      expect(abonos.tituloDeOtros, 'Otros abonos');
    });

    test('el primero, sin nada pagado al vender, no tiene otros', () {
      final AbonosImpresos abonos =
          _de(_factura(EstadoDeFactura.fiada), <Pago>[_sinpe(7000, dias: 3)])!;

      expect(abonos.este!.numero, 1);
      expect(abonos.otros, isEmpty);
    });

    test('lo pagado al vender no es un abono registrado después', () {
      final AbonosImpresos abonos =
          _de(_factura(EstadoDeFactura.fiada, pagos: <Pago>[_sinpe(5000), _sinpe(2000)]))!;

      expect(abonos.este, isNull);
      expect(montos(abonos), <String>['₡5 000', '₡2 000']);
      expect(abonos.tituloDeOtros, 'Abonos a esta factura');
    });

    test('uno que no es de esta factura no produce papel', () {
      final Factura factura = _factura(EstadoDeFactura.fiada, pagos: <Pago>[_sinpe(5000)]);

      for (final String cual in <String>['de-otra', 's-5000-0']) {
        expect(() => _de(factura, <Pago>[_sinpe(7000, dias: 3)], cual), throwsStateError);
      }
    });
  });
}
