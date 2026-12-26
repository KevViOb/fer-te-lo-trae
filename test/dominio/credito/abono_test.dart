import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final DateTime _hoy = DateTime.utc(2026, 9, 4, 15, 0);

Abono _abono({
  required int monto,
  String id = 'ab-1',
  String cuentaId = 'cxc-1',
  int? entregado,
  DateTime? cuando,
}) =>
    Abono(
      pago: entregado == null
          ? PagoElectronico(
              id: id,
              monto: Colones.de(monto),
              fechaHora: cuando ?? _hoy,
              canal: CanalElectronico.sinpe,
            )
          : PagoEfectivo(
              id: id,
              monto: Colones.de(monto),
              fechaHora: cuando ?? _hoy,
              efectivoEntregado: Colones.de(entregado),
            ),
      cuentaId: cuentaId,
      diaContable: DiaContable.deEmision(cuando ?? _hoy),
      usuarioId: 'u-rafael',
    );

CuentaPorCobrar _cuenta({int debe = 45000}) => CuentaPorCobrar(
      id: 'cxc-1',
      documentoId: 'doc-1',
      clienteId: 'c-ana',
      montoOriginal: Colones.de(debe),
    );

void main() {
  group('Abono — lo que lleva', () {
    test('lleva monto, forma, fecha y día contable', () {
      final Abono a = _abono(monto: 10000);

      expect(a.monto, Colones.de(10000));
      expect(a.forma, FormaDePago.sinpe);
      expect(a.fechaHora, _hoy);
      expect(a.diaContable, DiaContable.deTexto('2026-09-04'));
      expect(a.cuentaId, 'cxc-1');
    });

    test('el id es el del pago: una fila, una identidad', () {
      expect(_abono(monto: 10000, id: 'ab-7').id, 'ab-7');
    });

    test('lleva quién lo recibió', () {
      expect(_abono(monto: 10000).usuarioId, 'u-rafael');
    });

    test('un abono que NACE no puede quedarse sin autor', () {
      expect(_abono(monto: 10000).usuarioId, isNotNull);
    });

    test('un abono REHIDRATADO puede no tener autor, y eso es una respuesta', () {
      final Abono a = Abono.rehidratado(
        pago: PagoElectronico(
          id: 'ab-viejo',
          monto: Colones.de(5000),
          fechaHora: _hoy,
          canal: CanalElectronico.sinpe,
        ),
        cuentaId: 'cxc-1',
        diaContable: DiaContable.deEmision(_hoy),
        usuarioId: null,
      );

      expect(a.usuarioId, isNull);
      expect(a.monto, Colones.de(5000));
    });

    test('hereda del pago que un abono de cero no se construye', () {
      expect(() => _abono(monto: 0), throwsA(isA<PagoInvalido>()));
    });

    test('en efectivo, entregar de más da vuelto y NO agranda el abono', () {
      final Abono a = _abono(monto: 10000, entregado: 15000);

      expect(a.monto, Colones.de(10000));
      expect(a.pago.vuelto, Colones.de(5000));
    });

    test('un abono electrónico no tiene dónde guardar un excedente', () {
      expect(_abono(monto: 10000).pago.vuelto, Colones.cero);
    });

    test('el día contable respeta el corte de las 22:00', () {
      final DateTime tarde = DateTime.utc(2026, 9, 4, 22, 30);

      expect(
        _abono(monto: 1000, cuando: tarde).diaContable,
        DiaContable.deTexto('2026-09-05'),
        reason: 'Es la misma regla con que se resuelve el día de una venta: después de las 22:00 '
            'el dinero cuenta para el día siguiente.',
      );
    });
  });

  group('CuentaPorCobrar.abonar', () {
    test('un abono parcial baja el saldo exactamente en su monto', () {
      final CuentaPorCobrar despues = _cuenta().abonar(_abono(monto: 15000));

      expect(despues.saldo, Colones.de(30000));
      expect(despues.montoOriginal, Colones.de(45000), reason: 'lo fiado no cambia');
    });

    test('con saldo pendiente la cuenta sigue abierta', () {
      expect(_cuenta().abonar(_abono(monto: 15000)).estado, EstadoDeCuenta.abierta);
    });

    test('el abono que cubre el saldo lo deja en cero', () {
      expect(_cuenta().abonar(_abono(monto: 45000)).saldo, Colones.cero);
    });

    test('y deja la cuenta saldada', () {
      expect(_cuenta().abonar(_abono(monto: 45000)).estado, EstadoDeCuenta.saldada);
    });

    test('abonar más que el saldo se rechaza, con las dos cifras adentro', () {
      expect(
        () => _cuenta().abonar(_abono(monto: 45001)),
        throwsA(
          isA<AbonoExcedeElSaldo>()
              .having((AbonoExcedeElSaldo e) => e.saldo, 'saldo', Colones.de(45000))
              .having((AbonoExcedeElSaldo e) => e.intentado, 'intentado', Colones.de(45001)),
        ),
      );
    });

    test('el borde es «mayor que», no «mayor o igual»: abonar el saldo exacto se acepta', () {
      expect(_cuenta().abonar(_abono(monto: 45000)).saldo, Colones.cero);
    });

    test('sobre una cuenta saldada, cualquier abono se rechaza y sin regla nueva', () {
      final CuentaPorCobrar saldada = _cuenta().abonar(_abono(monto: 45000));

      expect(
        () => saldada.abonar(_abono(monto: 1, id: 'ab-2')),
        throwsA(isA<AbonoExcedeElSaldo>()),
        reason: 'Con saldo cero cualquier monto lo excede. No hace falta una comprobación aparte '
            'sobre el estado, y agregarla sería una segunda forma de decir lo mismo.',
      );
    });

    test('abonar no muta: la cuenta original conserva su saldo', () {
      final CuentaPorCobrar antes = _cuenta();
      antes.abonar(_abono(monto: 15000));

      expect(antes.saldo, Colones.de(45000));
      expect(antes.estado, EstadoDeCuenta.abierta);
    });

    test('dos abonos seguidos se acumulan', () {
      final CuentaPorCobrar dos = _cuenta()
          .abonar(_abono(monto: 15000))
          .abonar(_abono(monto: 20000, id: 'ab-2'));

      expect(dos.saldo, Colones.de(10000));
      expect(dos.estado, EstadoDeCuenta.abierta);
    });
  });
}
