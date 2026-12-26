import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_envio.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

LineaProducto _producto(int precio, {Descuento descuento = const SinDescuento()}) => LineaProducto(
      id: 'l-1',
      orden: 1,
      descripcion: 'Tenis',
      cantidad: 1,
      precioUnitario: Colones.de(precio),
      descuento: descuento,
      talla: '38',
    );

final LineaEnvio _envio = LineaEnvio(
  id: 'l-2',
  orden: 2,
  monto: Colones.de(2000),
  descuento: const SinDescuento(),
);

PagoEfectivo _pago(int monto) => PagoEfectivo(
      id: 'p-$monto',
      monto: Colones.de(monto),
      fechaHora: DateTime.utc(2026, 9, 6, 15),
      efectivoEntregado: Colones.de(monto),
    );

final DateTime _emision = DateTime.utc(2026, 9, 6, 15, 30);

/// 20 000 menos el 10 %, más 2 000 de envío, menos 1 000 del total.
Factura _factura({
  EstadoDeFactura estado = EstadoDeFactura.pagada,
  List<Pago>? pagos,
  Anulacion? anulacion,
}) =>
    Factura(
      id: 'f-1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
      fechaHora: _emision,
      diaContable: DiaContable.deTexto('2026-09-06'),
      clienteId: 'c-1',
      usuarioId: 'u-gab',
      dispositivoId: 'd-1',
      lineas: <LineaDocumento>[_producto(20000, descuento: DescuentoPorcentaje(10)), _envio],
      descuentoTotal: DescuentoMonto(1000),
      estado: estado,
      pagos: pagos ?? <Pago>[_pago(19000)],
      cotizacionOrigenId: 'cot-1',
      anulacion: anulacion,
    );

void main() {
  group('BorradorDeFactura.desde', () {
    test('dice lo mismo que la factura: líneas, descuentos, cliente y pagos', () {
      final Factura factura = _factura();

      final BorradorDeFactura borrador = BorradorDeFactura.desde(factura);

      expect(borrador.lineas, hasLength(2));
      final LineaProducto producto = borrador.lineas.first as LineaProducto;
      expect(producto.id, 'l-1');
      expect(producto.talla, '38');
      expect(producto.descuento, DescuentoPorcentaje(10));
      expect(borrador.lineas.last, isA<LineaEnvio>());
      expect(borrador.descuentoTotal, DescuentoMonto(1000));
      expect(borrador.clienteId, 'c-1');
      expect(borrador.pagos, factura.pagos);
      expect(borrador.total, Colones.de(19000));
      expect(borrador.seFia, isFalse);
      expect(borrador.estaCobrado, isTrue, reason: 'Abrirla no puede pedir que se cobre de nuevo.');
    });

    test('una fiada en parte se abre fiada por lo que faltó pagar', () {
      final BorradorDeFactura borrador = BorradorDeFactura.desde(
        _factura(estado: EstadoDeFactura.fiada, pagos: <Pago>[_pago(7000)]),
      );

      expect(borrador.seFia, isTrue);
      expect(borrador.montoFiado, Colones.de(12000));
    });

    test('una fiada que se terminó de pagar con abonos también se abre fiada', () {
      final BorradorDeFactura borrador = BorradorDeFactura.desde(
        _factura(estado: EstadoDeFactura.pagada, pagos: <Pago>[_pago(7000)]),
      );

      expect(borrador.seFia, isTrue);
      expect(borrador.estaCobrado, isTrue);
    });

    test('una emitida, anterior a los pagos, se abre sin cobrar y sin fiar', () {
      final BorradorDeFactura borrador = BorradorDeFactura.desde(
        _factura(estado: EstadoDeFactura.emitida, pagos: const <Pago>[]),
      );

      expect(borrador.lineas, hasLength(2));
      expect(borrador.seFia, isFalse, reason: 'No hay constancia de que alguien la deba.');
      expect(borrador.estaCobrado, isFalse);
    });

    test('editar el borrador no toca la factura', () {
      final Factura factura = _factura();
      BorradorDeFactura.desde(factura)
        ..quitar(1)
        ..clienteId = null;

      expect(factura.lineas, hasLength(2));
      expect(factura.clienteId, 'c-1');
    });
  });

  group('BorradorDeFactura.copia', () {
    test('dice lo mismo, con el fiado y los pagos incluidos', () {
      final BorradorDeFactura borrador = BorradorDeFactura.desde(
        _factura(estado: EstadoDeFactura.fiada, pagos: <Pago>[_pago(7000)]),
      );

      final BorradorDeFactura copia = borrador.copia();

      expect(
        copia.lineas.map((LineaDocumento l) => (l.orden, l.id, l.subtotal)),
        borrador.lineas.map((LineaDocumento l) => (l.orden, l.id, l.subtotal)),
      );
      expect(copia.descuentoTotal, DescuentoMonto(1000));
      expect(copia.clienteId, 'c-1');
      expect(copia.pagos, borrador.pagos);
      expect(copia.montoFiado, Colones.de(12000));
    });

    test('lo que se le haga al original no la toca', () {
      final BorradorDeFactura borrador = BorradorDeFactura.desde(_factura());
      final BorradorDeFactura copia = borrador.copia();

      borrador
        ..quitar(1)
        ..clienteId = null
        ..marcarFiada(fiada: true);

      expect(copia.lineas, hasLength(2));
      expect(copia.clienteId, 'c-1');
      expect(copia.estaCobrado, isTrue);
      expect(copia.seFia, isFalse);
    });
  });

  group('Factura.corregida', () {
    final DateTime ahora = DateTime.utc(2026, 9, 20, 10);

    Factura corregir(Factura factura) => factura.corregida(
          clienteId: null,
          lineas: <LineaDocumento>[_producto(15000)],
          descuentoTotal: const SinDescuento(),
          pagos: <Pago>[_pago(15000)],
          estado: EstadoDeFactura.pagada,
          corregidaEn: ahora,
        );

    test('cambia el contenido y dice cuándo', () {
      final Factura corregida = corregir(_factura());

      expect(corregida.total, Colones.de(15000));
      expect(corregida.clienteId, isNull);
      expect(corregida.pagos.single.monto, Colones.de(15000));
      expect(corregida.corregidaEn, ahora);
    });

    test('conserva número, fecha, día, vendedora, equipo y cotización de origen', () {
      final Factura corregida = corregir(_factura(
        estado: EstadoDeFactura.fiada,
        pagos: const <Pago>[],
      ));

      expect(corregida.estado, EstadoDeFactura.pagada);
      expect(corregida.id, 'f-1');
      expect(corregida.numero.valor, 8001);
      expect(corregida.fechaHora, _emision);
      expect(corregida.diaContable, DiaContable.deTexto('2026-09-06'));
      expect(corregida.usuarioId, 'u-gab');
      expect(corregida.dispositivoId, 'd-1');
      expect(corregida.cotizacionOrigenId, 'cot-1');
    });

    test('una anulada no se puede corregir ni por error de programación', () {
      final Factura anulada = _factura(
        estado: EstadoDeFactura.anulada,
        anulacion: Anulacion(
          id: 'an-1',
          facturaId: 'f-1',
          usuarioId: 'u-rafael',
          motivo: MotivoDeAnulacion('Se registró dos veces'),
          fechaHora: ahora,
          montoPorDevolver: null,
        ),
      );

      expect(() => corregir(anulada), throwsArgumentError);
    });

    test('una factura que nadie corrigió no dice ninguna fecha', () {
      expect(_factura().corregidaEn, isNull);
    });
  });
}
