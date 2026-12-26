import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

/// Lo que un cliente quedó debiendo por una venta fiada.
void main() {
  CuentaPorCobrar cuenta({int monto = 12000}) => CuentaPorCobrar(
        id: 'cuenta-1',
        documentoId: 'factura-1',
        clienteId: 'cliente-1',
        montoOriginal: Colones.de(monto),
      );

  group('abrir una cuenta por cobrar', () {
    test('nace abierta y con el saldo entero', () {
      final CuentaPorCobrar abierta = cuenta();

      expect(abierta.saldo, Colones.de(12000));
      expect(abierta.montoOriginal, Colones.de(12000));
      expect(abierta.estado, EstadoDeCuenta.abierta);
    });

    test('guarda a quién se le fía y por cuál venta', () {
      final CuentaPorCobrar abierta = cuenta();

      expect(abierta.clienteId, 'cliente-1');
      expect(abierta.documentoId, 'factura-1');
    });

    test('una cuenta de cero no es una deuda y se rechaza al construirla', () {
      expect(
        () => cuenta(monto: 0),
        throwsA(isA<CuentaSinDeuda>().having(
          (CuentaSinDeuda e) => e.mensaje,
          'el mensaje dice qué hacer en su lugar',
          contains('la venta está pagada'),
        )),
      );
    });

    test('el monto fiado es lo que quedó sin pagar, no el total de la factura', () {
      final CuentaPorCobrar parcial = cuenta(monto: 8000);

      expect(parcial.montoOriginal, Colones.de(8000));
    });
  });

  group('EstadoDeCuenta', () {
    test('la clave que se guarda es estable y sin tilde', () {
      expect(EstadoDeCuenta.abierta.clave, 'ABIERTA');
    });

    test('el inventario son tres valores: anulada entró con la historia', () {
      expect(
        EstadoDeCuenta.values,
        <EstadoDeCuenta>[
          EstadoDeCuenta.abierta,
          EstadoDeCuenta.saldada,
          EstadoDeCuenta.anulada,
        ],
      );
    });

    test('una clave desconocida falla con la clave adentro del mensaje', () {
      expect(
        () => EstadoDeCuenta.desdeClave('NO_EXISTE'),
        throwsA(isA<ArgumentError>().having(
          (ArgumentError e) => e.invalidValue,
          'lleva la clave que no se pudo leer',
          'NO_EXISTE',
        )),
      );
    });

    test('la clave que se escribe es la que se lee, para los tres valores', () {
      expect(EstadoDeCuenta.desdeClave('ABIERTA'), EstadoDeCuenta.abierta);
      expect(EstadoDeCuenta.desdeClave('SALDADA'), EstadoDeCuenta.saldada);
      expect(EstadoDeCuenta.desdeClave('ANULADA'), EstadoDeCuenta.anulada);
    });

    test('la clave que se escribe es la que se lee', () {
      expect(EstadoDeCuenta.desdeClave('ABIERTA'), EstadoDeCuenta.abierta);
    });

    test('cuentanSusAbonos: abierta y saldada sí, anulada no', () {
      expect(
        <EstadoDeCuenta, bool>{
          for (final EstadoDeCuenta estado in EstadoDeCuenta.values)
            estado: estado.cuentanSusAbonos,
        },
        <EstadoDeCuenta, bool>{
          EstadoDeCuenta.abierta: true,
          EstadoDeCuenta.saldada: true,
          EstadoDeCuenta.anulada: false,
        },
      );
    });
  });

  CuentaPorCobrar guardada({required int saldo, required EstadoDeCuenta estado}) =>
      CuentaPorCobrar.rehidratada(
        id: 'cuenta-1',
        documentoId: 'factura-1',
        clienteId: 'cliente-1',
        montoOriginal: Colones.de(30000),
        saldo: Colones.de(saldo),
        estado: estado,
      );

  group('anular', () {
    test('una abierta con abonos queda anulada, con el saldo y lo fiado intactos', () {
      final CuentaPorCobrar anulada =
          guardada(saldo: 12000, estado: EstadoDeCuenta.abierta).anular();

      expect(anulada.saldo, Colones.de(12000));
      expect(anulada.montoOriginal, Colones.de(30000));
      expect(anulada.id, 'cuenta-1');
      expect(anulada.documentoId, 'factura-1');
      expect(anulada.clienteId, 'cliente-1');
      expect(anulada.estado, EstadoDeCuenta.anulada);
    });

    test('una saldada también se anula: es la R4 con todo lo fiado abonado', () {
      final CuentaPorCobrar anulada =
          guardada(saldo: 0, estado: EstadoDeCuenta.saldada).anular();

      expect(anulada.estado, EstadoDeCuenta.anulada);
      expect(anulada.saldo, Colones.cero);
      expect(anulada.montoOriginal, Colones.de(30000));
    });
  });

  group('abonado — lo fiado menos lo que falta', () {
    test('en una cuenta recién abierta es cero', () {
      expect(cuenta().abonado, Colones.cero);
    });

    test('con abonos parciales es lo que ya entró', () {
      expect(guardada(saldo: 12000, estado: EstadoDeCuenta.abierta).abonado, Colones.de(18000));
    });

    test('en una saldada es todo lo fiado', () {
      expect(guardada(saldo: 0, estado: EstadoDeCuenta.saldada).abonado, Colones.de(30000));
    });
  });

  group('abonar sobre una cuenta anulada', () {
    Abono abono(int monto) => Abono(
          pago: PagoEfectivo(
            id: 'abono-1',
            monto: Colones.de(monto),
            fechaHora: DateTime.utc(2026, 9, 14, 10),
            efectivoEntregado: Colones.de(monto),
          ),
          cuentaId: 'cuenta-1',
          diaContable: DiaContable.delCalendario(DateTime(2026, 9, 14)),
          usuarioId: 'u-rafael',
        );

    test('se rechaza aunque el saldo lo cubra, incluso el abono que la saldaría', () {
      final CuentaPorCobrar anulada = guardada(saldo: 12000, estado: EstadoDeCuenta.anulada);

      expect(
        () => anulada.abonar(abono(12000)),
        throwsA(isA<CuentaAnulada>().having(
          (CuentaAnulada e) => e.cuentaId,
          'nombra la cuenta',
          'cuenta-1',
        )),
      );
    });

    test('con un monto mayor que el saldo, CuentaAnulada va antes que AbonoExcedeElSaldo', () {
      final CuentaPorCobrar anulada = guardada(saldo: 12000, estado: EstadoDeCuenta.anulada);

      expect(() => anulada.abonar(abono(20000)), throwsA(isA<CuentaAnulada>()));
    });
  });

  group('corregir la factura de una cuenta', () {
    CuentaPorCobrar conAbonos({required int fiado, required int saldo}) =>
        CuentaPorCobrar.rehidratada(
          id: 'cuenta-1',
          documentoId: 'factura-1',
          clienteId: 'cliente-1',
          montoOriginal: Colones.de(fiado),
          saldo: Colones.de(saldo),
          estado: saldo == 0 ? EstadoDeCuenta.saldada : EstadoDeCuenta.abierta,
        );

    test('sin abonos, la deuda pasa a ser la nueva, suba o baje', () {
      for (final int nueva in <int>[9000, 15000]) {
        final CuentaPorCobrar corregida = cuenta().corregir(
          montoOriginal: Colones.de(nueva),
          clienteId: 'cliente-1',
        );

        expect(corregida.montoOriginal, Colones.de(nueva));
        expect(corregida.saldo, Colones.de(nueva));
        expect(corregida.estado, EstadoDeCuenta.abierta);
        expect(corregida.id, 'cuenta-1');
        expect(corregida.documentoId, 'factura-1');
      }
    });

    test('con abonos, el saldo es la deuda nueva menos lo abonado, que no cambia', () {
      final CuentaPorCobrar corregida = conAbonos(fiado: 12000, saldo: 7000).corregir(
        montoOriginal: Colones.de(20000),
        clienteId: 'cliente-1',
      );

      expect(corregida.saldo, Colones.de(15000));
      expect(corregida.montoOriginal, Colones.de(20000));
      expect(corregida.abonado, Colones.de(5000), reason: 'Lo abonado es del cliente: no se toca.');
      expect(corregida.estado, EstadoDeCuenta.abierta);
    });

    test('la deuda nueva igual a lo abonado salda la cuenta', () {
      final CuentaPorCobrar corregida = conAbonos(fiado: 12000, saldo: 7000).corregir(
        montoOriginal: Colones.de(5000),
        clienteId: 'cliente-1',
      );

      expect(corregida.saldo, Colones.cero);
      expect(corregida.estado, EstadoDeCuenta.saldada);
    });

    test('una saldada que sube vuelve a deber la diferencia', () {
      final CuentaPorCobrar corregida = conAbonos(fiado: 12000, saldo: 0).corregir(
        montoOriginal: Colones.de(15000),
        clienteId: 'cliente-1',
      );

      expect(corregida.saldo, Colones.de(3000));
      expect(corregida.abonado, Colones.de(12000));
      expect(corregida.estado, EstadoDeCuenta.abierta);
    });

    test('un colón menos que lo abonado se rechaza diciendo las dos cifras', () {
      expect(
        () => conAbonos(fiado: 12000, saldo: 7000).corregir(
          montoOriginal: Colones.de(4999),
          clienteId: 'cliente-1',
        ),
        throwsA(isA<DeudaNoCubreLoAbonado>()
            .having((DeudaNoCubreLoAbonado e) => e.abonado, 'lo abonado', Colones.de(5000))
            .having((DeudaNoCubreLoAbonado e) => e.deudaNueva, 'la deuda', Colones.de(4999))),
      );
    });

    test('con abonos no se cambia ni se quita el cliente', () {
      for (final String? otro in <String?>['cliente-2', null]) {
        expect(
          () => conAbonos(fiado: 12000, saldo: 7000)
              .corregir(montoOriginal: Colones.de(12000), clienteId: otro),
          throwsA(isA<CambioDeClienteConAbonos>().having(
            (CambioDeClienteConAbonos e) => e.abonado,
            'lo abonado',
            Colones.de(5000),
          )),
          reason: 'Pasó con el cliente $otro',
        );
      }
    });

    test('sin abonos, la deuda pasa entera al otro cliente', () {
      final CuentaPorCobrar corregida = cuenta().corregir(
        montoOriginal: Colones.de(12000),
        clienteId: 'cliente-2',
      );

      expect(corregida.clienteId, 'cliente-2');
      expect(corregida.saldo, Colones.de(12000));
    });

    test('dejar de ser fiada la deja saldada en cero, con el cliente que tenía', () {
      final CuentaPorCobrar corregida =
          cuenta().corregir(montoOriginal: Colones.cero, clienteId: null);

      expect(corregida.montoOriginal, Colones.cero);
      expect(corregida.saldo, Colones.cero);
      expect(corregida.estado, EstadoDeCuenta.saldada);
      expect(corregida.clienteId, 'cliente-1', reason: 'No hay cuenta sin cliente.');
    });

    test('una anulada no se corrige, y eso va antes que lo abonado', () {
      final CuentaPorCobrar anulada = guardada(saldo: 7000, estado: EstadoDeCuenta.anulada);

      expect(
        () => anulada.corregir(montoOriginal: Colones.de(1), clienteId: 'cliente-2'),
        throwsA(isA<CuentaAnulada>()),
      );
    });
  });

  group('lo cobrado de más, después de juntar dos equipos', () {
    CuentaPorCobrar cobradaDeMas({EstadoDeCuenta estado = EstadoDeCuenta.saldada}) =>
        CuentaPorCobrar.rehidratada(
          id: 'cuenta-1',
          documentoId: 'factura-1',
          clienteId: 'cliente-1',
          montoOriginal: Colones.de(12000),
          saldo: Colones.cero,
          cobradoDeMas: Colones.de(3000),
          estado: estado,
        );

    test('lo abonado lo incluye: es la plata que entró, no lo fiado', () {
      expect(cobradaDeMas().abonado, Colones.de(15000));
    });

    test('no se le abona nada más', () {
      final Abono otro = Abono(
        pago: PagoElectronico(
          id: 'ab-1',
          monto: Colones.de(1),
          fechaHora: DateTime.utc(2026, 9, 4),
          canal: CanalElectronico.sinpe,
        ),
        cuentaId: 'cuenta-1',
        diaContable: DiaContable.deTexto('2026-09-04'),
        usuarioId: 'u-rafael',
      );

      expect(() => cobradaDeMas().abonar(otro), throwsA(isA<AbonoExcedeElSaldo>()));
    });

    test('anular lo conserva: es parte de lo que queda por devolver', () {
      final CuentaPorCobrar anulada = cobradaDeMas().anular();

      expect(anulada.cobradoDeMas, Colones.de(3000));
      expect(anulada.abonado, Colones.de(15000));
    });

    test('corregir un texto se puede, y no mueve ninguna cifra', () {
      final CuentaPorCobrar corregida =
          cobradaDeMas().corregir(montoOriginal: Colones.de(12000), clienteId: 'cliente-1');

      expect(corregida.saldo, Colones.cero);
      expect(corregida.cobradoDeMas, Colones.de(3000));
      expect(corregida.abonado, Colones.de(15000));
      expect(corregida.estado, EstadoDeCuenta.saldada);
    });

    test('subir lo fiado se come primero lo cobrado de más, y después vuelve a deber', () {
      for (final (int nueva, int saldo, int deMas, EstadoDeCuenta estado)
          in <(int, int, int, EstadoDeCuenta)>[
        (14000, 0, 1000, EstadoDeCuenta.saldada),
        (15000, 0, 0, EstadoDeCuenta.saldada),
        (17000, 2000, 0, EstadoDeCuenta.abierta),
      ]) {
        final CuentaPorCobrar corregida =
            cobradaDeMas().corregir(montoOriginal: Colones.de(nueva), clienteId: 'cliente-1');

        expect(corregida.saldo, Colones.de(saldo), reason: 'Fiando $nueva');
        expect(corregida.cobradoDeMas, Colones.de(deMas), reason: 'Fiando $nueva');
        expect(corregida.estado, estado, reason: 'Fiando $nueva');
        expect(corregida.abonado, Colones.de(15000), reason: 'Fiando $nueva');
      }
    });

    test('bajar lo fiado se sigue rechazando, aunque sea un colón', () {
      expect(
        () => cobradaDeMas().corregir(montoOriginal: Colones.de(11999), clienteId: 'cliente-1'),
        throwsA(isA<DeudaNoCubreLoAbonado>()
            .having((DeudaNoCubreLoAbonado e) => e.abonado, 'lo abonado', Colones.de(15000))),
      );
    });

    test('no se le cambia ni se le quita el cliente', () {
      for (final String? otro in <String?>['cliente-2', null]) {
        expect(
          () => cobradaDeMas().corregir(montoOriginal: Colones.de(12000), clienteId: otro),
          throwsA(isA<CambioDeClienteConAbonos>()),
          reason: 'Pasó con el cliente $otro',
        );
      }
    });

    group('la venta que ganó es de contado y sin cliente, y el otro equipo ya le había abonado', () {
      final CuentaPorCobrar todoDeMas = CuentaPorCobrar.rehidratada(
        id: 'cuenta-1',
        documentoId: 'factura-1',
        clienteId: 'cliente-1',
        montoOriginal: Colones.cero,
        saldo: Colones.cero,
        cobradoDeMas: Colones.de(3000),
        estado: EstadoDeCuenta.saldada,
      );

      test('corregirle un texto se puede: no se le quita un cliente que no tenía', () {
        final CuentaPorCobrar corregida = todoDeMas.corregir(
          montoOriginal: Colones.cero,
          clienteId: null,
          facturaSinCliente: true,
        );

        expect(corregida.clienteId, 'cliente-1', reason: 'Los abonos siguen siendo suyos.');
        expect(corregida.cobradoDeMas, Colones.de(3000));
      });

      test('ponerle a otro se rechaza, y ponerle el que abonó se puede', () {
        expect(
          () => todoDeMas.corregir(
            montoOriginal: Colones.cero,
            clienteId: 'cliente-2',
            facturaSinCliente: true,
          ),
          throwsA(isA<CambioDeClienteConAbonos>()),
        );
        expect(
          todoDeMas
              .corregir(
                montoOriginal: Colones.de(4000),
                clienteId: 'cliente-1',
                facturaSinCliente: true,
              )
              .saldo,
          Colones.de(1000),
        );
      });
    });
  });
}
