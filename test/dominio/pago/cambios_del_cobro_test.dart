import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/pago/cambios_del_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final DateTime _cuando = DateTime.utc(2026, 9, 6, 15);

Pago _efectivo(int monto, {int? entregado}) => PagoEfectivo(
      id: 'e-$monto',
      monto: Colones.de(monto),
      fechaHora: _cuando,
      efectivoEntregado: Colones.de(entregado ?? monto),
    );

Pago _por(CanalElectronico canal, int monto) => PagoElectronico(
      id: '$canal-$monto',
      monto: Colones.de(monto),
      fechaHora: _cuando,
      canal: canal,
    );

Pago _sinpe(int monto) => _por(CanalElectronico.sinpe, monto);

List<CambioDeCobro> _cambios(
  List<Pago> antes,
  List<Pago> despues, {
  int fiadoAntes = 0,
  int fiadoDespues = 0,
}) =>
    cambiosDelCobro(
      pagosAntes: antes,
      fiadoAntes: Colones.de(fiadoAntes),
      pagosDespues: despues,
      fiadoDespues: Colones.de(fiadoDespues),
    );

CambioDeCobro _menos(String forma, int monto) =>
    (forma: forma, monto: Colones.de(monto), sube: false);
CambioDeCobro _mas(String forma, int monto) =>
    (forma: forma, monto: Colones.de(monto), sube: true);

void main() {
  test('de efectivo a SINPE, con el mismo total', () {
    expect(
      _cambios(<Pago>[_efectivo(10000)], <Pago>[_sinpe(10000)]),
      <CambioDeCobro>[_menos('Efectivo', 10000), _mas('SINPE Móvil', 10000)],
    );
  });

  test('varios pagos de la misma forma se suman, y la que no cambió no aparece', () {
    expect(
      _cambios(
        <Pago>[_efectivo(4000), _efectivo(6000), _sinpe(5000)],
        <Pago>[
          _sinpe(2000),
          _efectivo(7000),
          _sinpe(3000),
          _por(CanalElectronico.transferencia, 3000),
        ],
      ),
      <CambioDeCobro>[_menos('Efectivo', 3000), _mas('Transferencia', 3000)],
    );
  });

  test('de contado a fiada, y de fiada a contado', () {
    expect(
      _cambios(<Pago>[_efectivo(20000)], <Pago>[_efectivo(15000)], fiadoDespues: 5000),
      <CambioDeCobro>[_menos('Efectivo', 5000), _mas('Fiado', 5000)],
    );
    expect(
      _cambios(const <Pago>[], <Pago>[_efectivo(20000)], fiadoAntes: 20000),
      <CambioDeCobro>[_mas('Efectivo', 20000), _menos('Fiado', 20000)],
    );
  });

  test('si se cobró igual no hay nada que decir, aunque se haya vuelto a registrar', () {
    expect(_cambios(<Pago>[_efectivo(20000)], <Pago>[_efectivo(20000)]), isEmpty);
    expect(
      _cambios(<Pago>[_efectivo(20000)], <Pago>[_efectivo(12000), _efectivo(8000)]),
      isEmpty,
    );

    expect(
      _cambios(<Pago>[_efectivo(20000)], <Pago>[_efectivo(20000, entregado: 50000)]),
      isEmpty,
    );
    expect(_cambios(const <Pago>[], const <Pago>[], fiadoAntes: 900, fiadoDespues: 900), isEmpty);
  });
}
