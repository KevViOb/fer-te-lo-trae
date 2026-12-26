import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/compras_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

CompraDeCliente _compra(EstadoDeFactura estado, int total, {int debe = 0}) => CompraDeCliente(
      factura: ResumenDeFactura(
        id: '$total',
        numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 1),
        fechaHora: DateTime.utc(2026, 12, 1),
        diaContable: DiaContable.deTexto('2026-12-01'),
        cliente: 'Ana',
        estado: estado,
        total: Colones.de(total),
      ),
      debe: Colones.de(debe),
    );

void main() {
  test('cuántas, cuánto compró y cuánto debe; las anuladas no suman', () {
    final TotalesDeCompras totales = TotalesDeCompras.de(<CompraDeCliente>[
      _compra(EstadoDeFactura.pagada, 1000),
      _compra(EstadoDeFactura.fiada, 2000, debe: 500),
      _compra(EstadoDeFactura.emitida, 300),
      _compra(EstadoDeFactura.anulada, 9000),
    ]);

    expect(totales.cuantas, 3);
    expect(totales.comprado, Colones.de(3300));
    expect(totales.debe, Colones.de(500));
  });
}
