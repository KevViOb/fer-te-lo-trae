import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_abono.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

/// Un día de septiembre a las 15:00.
final DateTime _hoy = DateTime.utc(2026, 9, 4, 15, 0);

const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);

class _Diario {
  final List<String> pasos = <String>[];
}

/// El doble de las cuentas.
class _Cuentas implements RepositorioCuentasPorCobrar {
  @override
  Future<List<Abono>> abonosDe(String documentoId) async =>
      const <Abono>[];

  @override
  Future<List<CuentaDeLaDeuda>> deudaDe(String clienteId) =>
      throw UnimplementedError('este doble no detalla la deuda de un cliente');

  @override
  Future<List<DeudaDeCliente>> quienesDeben() =>
      throw UnimplementedError('este doble no lista deudores');
  _Cuentas(this._diario, {this.cuenta, this.fallaAlRegistrar = false});

  final _Diario _diario;
  final CuentaPorCobrar? cuenta;
  final bool fallaAlRegistrar;

  final List<Abono> registrados = <Abono>[];
  final List<CuentaPorCobrar> guardadas = <CuentaPorCobrar>[];

  @override
  Future<void> anular(CuentaPorCobrar c, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula cuentas');

  @override
  Future<void> abrir(CuentaPorCobrar c, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no abre cuentas');

  @override
  Future<Colones> saldoDe(String clienteId) =>
      throw UnimplementedError('este doble no consolida por cliente');

  @override
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId) async {
    _diario.pasos.add('leer la cuenta');
    return cuenta;
  }

  @override
  Future<void> registrarAbono(Abono abono, CuentaPorCobrar c, UnidadDeTrabajo uow) async {
    _diario.pasos.add('registrar el abono');
    if (fallaAlRegistrar) {
      throw StateError('falla al registrar el abono');
    }
    registrados.add(abono);
    guardadas.add(c);
  }
}

/// El doble de los documentos.
class _Documentos implements RepositorioDocumentos {
  @override
  Future<IngresosPorForma> ingresosPorFormaDe(Periodo periodo) =>
      throw UnimplementedError('este doble no desglosa los ingresos por forma de pago');

  @override
  Future<LoMasVendido> loMasVendidoDe(Periodo periodo) =>
      throw UnimplementedError('este doble no arma el reporte de lo mas vendido');

  @override
  Future<TotalDelPeriodo> totalDe(Periodo periodo) =>
      throw UnimplementedError('este doble no calcula el total de un periodo');

  @override
  Future<List<TotalDelPeriodo>> serieMensualDe(int anio) =>
      throw UnimplementedError('este doble no calcula la serie mensual');

  @override
  Future<CierreCaja> cierreDe(DiaContable dia) =>
      throw UnimplementedError('este doble no calcula el cierre del dia');

  _Documentos(this._diario);

  final _Diario _diario;
  final List<String> marcadas = <String>[];

  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) async {
    _diario.pasos.add('marcar la factura pagada');
    marcadas.add(facturaId);
  }

  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula facturas');

  @override
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no guarda');
  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca convertidas');
  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista facturas');
  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');
  @override
  Future<Factura?> porId(String id) => throw UnimplementedError('este doble no busca');
  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) =>
      throw UnimplementedError('este doble no reporta');
  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) =>
      throw UnimplementedError('este doble no enlaza');
  @override
  Future<Cotizacion?> cotizacionPorId(String id) =>
      throw UnimplementedError('este doble no busca cotizaciones');
}

class _Motor implements MotorTransaccional {
  _Motor(this._diario, {this.fallaAlConfirmar = false});

  final _Diario _diario;
  final bool fallaAlConfirmar;
  int abiertas = 0;

  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) async {
    abiertas++;
    _diario.pasos.add('abre transacción');
    try {
      final T r = await trabajo('contexto-de-prueba');
      if (fallaAlConfirmar) {
        throw StateError('la transacción falló al confirmar');
      }
      _diario.pasos.add('confirma');
      return r;
    } catch (_) {
      _diario.pasos.add('deshace');
      rethrow;
    }
  }
}

Future<PermisoSimple> _permisoDeAbonos(Sesion sesion) async {
  final ControlDeAcceso control = ControlDeAcceso(
    repositorioUsuarios: RepositorioUsuariosEnMemoria(),
    segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
    bitacora: BitacoraEnMemoria(),
    reloj: RelojFijo(_hoy),
    identificadores: GeneradorEnSecuencia(),
    autenticacion: Autenticacion(DerivadorFalso()),
  );
  return await control.autorizar(sesion, Accion.registrarAbonos) as PermisoSimple;
}

Future<Permiso> _autorizar(Sesion sesion, Accion accion) async {
  final ControlDeAcceso control = ControlDeAcceso(
    repositorioUsuarios: RepositorioUsuariosEnMemoria(),
    segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
    bitacora: BitacoraEnMemoria(),
    reloj: RelojFijo(_hoy),
    identificadores: GeneradorEnSecuencia(),
    autenticacion: Autenticacion(DerivadorFalso()),
  );
  return control.autorizar(sesion, accion);
}

/// La cuenta que dejó una venta de agosto, para que el día contable del abono se distinga.
CuentaPorCobrar _cuenta({int debe = 45000}) => CuentaPorCobrar(
      id: 'cxc-1',
      documentoId: 'f-de-agosto',
      clienteId: 'c-ana',
      montoOriginal: Colones.de(debe),
    );

class _Escenario {
  /// [sinCuenta] existe porque un nulo por omisión no distinguía los dos casos.
  _Escenario({
    CuentaPorCobrar? cuenta,
    bool sinCuenta = false,
    bool fallaAlConfirmar = false,
    bool fallaAlRegistrar = false,
    DateTime? ahora,
  }) : diario = _Diario() {
    cuentas = _Cuentas(
      diario,
      cuenta: sinCuenta ? null : (cuenta ?? _cuenta()),
      fallaAlRegistrar: fallaAlRegistrar,
    );
    documentos = _Documentos(diario);
    motor = _Motor(diario, fallaAlConfirmar: fallaAlConfirmar);
    caso = RegistrarAbono(
      cuentas: cuentas,
      documentos: documentos,
      ejecutor: EjecutorDeTransacciones(motor),
      reloj: RelojFijo(ahora ?? _hoy),
    );
  }

  final _Diario diario;
  late final _Cuentas cuentas;
  late final _Documentos documentos;
  late final _Motor motor;
  late final RegistrarAbono caso;

  Future<CuentaPorCobrar> abonar(
    int monto, {
    Sesion sesion = _rafael,
    String id = 'ab-1',
    String? clienteALaVista = 'c-ana',
    int? saldoALaVista,
  }) async =>
      caso.ejecutar(
        permiso: await _permisoDeAbonos(sesion),
        idUsuario: sesion.idUsuario,
        facturaId: 'f-de-agosto',
        clienteId: clienteALaVista,
        saldoALaVista: saldoALaVista == null
            ? cuentas.cuenta?.saldo ?? Colones.cero
            : Colones.de(saldoALaVista),
        abonoId: id,
        forma: FormaDePago.sinpe,
        monto: Colones.de(monto),
      );
}

void main() {
  group('RegistrarAbono — el camino feliz', () {
    test('el abono se registra y el saldo baja en su monto', () async {
      final _Escenario e = _Escenario();

      final CuentaPorCobrar despues = await e.abonar(15000);

      expect(despues.saldo, Colones.de(30000));
      expect(e.cuentas.registrados.single.monto, Colones.de(15000));
      expect(e.cuentas.guardadas.single.saldo, Colones.de(30000));
    });

    test('el abono queda con su fecha y contra su cuenta', () async {
      final _Escenario e = _Escenario();

      await e.abonar(15000);

      expect(e.cuentas.registrados.single.fechaHora, _hoy);
      expect(e.cuentas.registrados.single.cuentaId, 'cxc-1');
    });

    test('el abono queda con quién lo recibió', () async {
      final _Escenario e = _Escenario();

      await e.abonar(15000);

      expect(e.cuentas.registrados.single.usuarioId, _rafael.idUsuario);
    });

    test('y es el MISMO identificador con el que se pidió el permiso', () async {
      final _Escenario e = _Escenario();

      await e.caso.ejecutar(
        permiso: await _permisoDeAbonos(_rafael),
        idUsuario: _rafael.idUsuario,
        facturaId: 'f-de-agosto',
        clienteId: 'c-ana',
        saldoALaVista: Colones.de(45000),
        abonoId: 'ab-9',
        forma: FormaDePago.sinpe,
        monto: Colones.de(1000),
      );

      expect(e.cuentas.registrados.single.usuarioId, _rafael.idUsuario);
    });

    test('con abono parcial la cuenta sigue abierta y la factura NO se toca', () async {
      final _Escenario e = _Escenario();

      await e.abonar(15000);

      expect(e.cuentas.guardadas.single.estado, EstadoDeCuenta.abierta);
      expect(
        e.documentos.marcadas,
        isEmpty,
        reason: 'Todavía se debe. Marcarla pagada acá sería decir que la deuda se saldó.',
      );
    });

    test('si la cuenta ya es de otro cliente que el que se veía, no se abona', () async {
      for (final String? aLaVista in <String?>['c-otro', null]) {
        final _Escenario e = _Escenario();

        await expectLater(
          e.abonar(15000, clienteALaVista: aLaVista),
          throwsA(isA<CuentaQueCambio>()
              .having((CuentaQueCambio f) => f.cuentaId, 'la cuenta', 'cxc-1')),
        );

        expect(e.diario.pasos, <String>['leer la cuenta']);
      }
    });

    test('el abono que cubre el saldo deja la cuenta saldada', () async {
      final _Escenario e = _Escenario();

      final CuentaPorCobrar despues = await e.abonar(45000);

      expect(despues.saldo, Colones.cero);
      expect(despues.estado, EstadoDeCuenta.saldada);
    });

    test('y la factura pasa a pagada', () async {
      final _Escenario e = _Escenario();

      await e.abonar(45000);

      expect(e.documentos.marcadas, <String>['f-de-agosto']);
    });
  });

  group('RegistrarAbono — el día contable', () {
    test('el día contable es el de HOY, no el de la venta', () async {
      final _Escenario e = _Escenario();

      await e.abonar(15000);

      expect(e.cuentas.registrados.single.diaContable, DiaContable.deTexto('2026-09-04'));
    });

    test('el corte de las 22:00 se aplica al abono', () async {
      final _Escenario e = _Escenario(ahora: DateTime.utc(2026, 9, 4, 22, 30));

      await e.abonar(15000);

      expect(
        e.cuentas.registrados.single.diaContable,
        DiaContable.deTexto('2026-09-05'),
        reason: 'Un abono recibido después del corte cuenta para el día siguiente, igual que '
            'una venta. Es la misma regla y no una segunda.',
      );
    });

    test('la fecha y el día contable salen del MISMO instante', () async {
      final DateTime borde = DateTime.utc(2026, 9, 4, 22, 0);
      final _Escenario e = _Escenario(ahora: borde);

      await e.abonar(15000);

      expect(e.cuentas.registrados.single.fechaHora, borde);
      expect(e.cuentas.registrados.single.diaContable, DiaContable.deTexto('2026-09-05'));
    });
  });

  group('RegistrarAbono — el orden y lo que falla', () {
    test('la cuenta se lee ANTES de abrir la transacción', () async {
      final _Escenario e = _Escenario();

      await e.abonar(15000);

      expect(
        e.diario.pasos.indexOf('leer la cuenta'),
        lessThan(e.diario.pasos.indexOf('abre transacción')),
      );
    });

    test('el orden completo de los pasos', () async {
      final _Escenario e = _Escenario();

      await e.abonar(45000);

      expect(e.diario.pasos, <String>[
        'leer la cuenta',
        'abre transacción',
        'registrar el abono',
        'marcar la factura pagada',
        'confirma',
      ]);
    });

    test('abonar más que el saldo se rechaza SIN abrir la transacción', () async {
      final _Escenario e = _Escenario();

      await expectLater(e.abonar(45001), throwsA(isA<AbonoExcedeElSaldo>()));

      expect(e.diario.pasos, <String>['leer la cuenta']);
      expect(e.motor.abiertas, 0);
      expect(e.cuentas.registrados, isEmpty);
    });

    test('sobre una cuenta anulada lanza CuentaAnulada, sin abrir la transacción', () async {
      final _Escenario e = _Escenario(
        cuenta: CuentaPorCobrar.rehidratada(
          id: 'cxc-1',
          documentoId: 'f-de-agosto',
          clienteId: 'c-ana',
          montoOriginal: Colones.de(45000),
          saldo: Colones.de(30000),
          estado: EstadoDeCuenta.anulada,
        ),
      );

      await expectLater(e.abonar(15000), throwsA(isA<CuentaAnulada>()));

      expect(e.motor.abiertas, 0);
      expect(e.cuentas.registrados, isEmpty);
      expect(e.documentos.marcadas, isEmpty);
    });

    test('una factura sin cuenta por cobrar se rechaza y se explica', () async {
      final _Escenario e = _Escenario(sinCuenta: true);

      await expectLater(
        e.abonar(15000),
        throwsA(
          isA<FacturaSinCuentaPorCobrar>()
              .having((FacturaSinCuentaPorCobrar f) => f.facturaId, 'facturaId', 'f-de-agosto'),
        ),
      );
      expect(e.motor.abiertas, 0);
    });

    test('si la transacción no confirma, no queda nada', () async {
      final _Escenario e = _Escenario(fallaAlConfirmar: true);

      await expectLater(e.abonar(45000), throwsA(isA<StateError>()));

      expect(e.diario.pasos.last, 'deshace');
    });

    test('si registrar el abono falla, la factura no se marca', () async {
      final _Escenario e = _Escenario(fallaAlRegistrar: true);

      await expectLater(e.abonar(45000), throwsA(isA<StateError>()));

      expect(e.documentos.marcadas, isEmpty);
      expect(e.diario.pasos, contains('deshace'));
    });
  });

  group('RegistrarAbono — la deuda que se ve', () {
    test('si la cuenta ya no tiene ese saldo, no se registra nada', () async {
      for (final int visto in <int>[60000, 30000]) {
        final _Escenario e = _Escenario();

        await expectLater(e.abonar(10000, saldoALaVista: visto), throwsA(isA<CuentaQueCambio>()));
        expect(e.diario.pasos, <String>['leer la cuenta']);
      }
    });
  });

  group('RegistrarAbono — las tres formas de pago', () {
    Future<Abono> conForma(FormaDePago forma, {int? entregado}) async {
      final _Escenario e = _Escenario();
      await e.caso.ejecutar(
        permiso: await _permisoDeAbonos(_rafael),
        idUsuario: _rafael.idUsuario,
        facturaId: 'f-de-agosto',
        clienteId: 'c-ana',
        saldoALaVista: Colones.de(45000),
        abonoId: 'ab-1',
        forma: forma,
        monto: Colones.de(15000),
        efectivoEntregado: entregado == null ? null : Colones.de(entregado),
      );
      return e.cuentas.registrados.single;
    }

    test('en efectivo, sin entregado, el pago vale lo que el abono', () async {
      final Abono a = await conForma(FormaDePago.efectivo);

      expect(a.forma, FormaDePago.efectivo);
      expect(a.pago.vuelto, Colones.cero);
    });

    test('en efectivo, entregando de más, hay vuelto y el abono no crece', () async {
      final Abono a = await conForma(FormaDePago.efectivo, entregado: 20000);

      expect(a.monto, Colones.de(15000));
      expect(a.pago.vuelto, Colones.de(5000));
    });

    test('por transferencia, que es la rama que nadie recorría', () async {
      final Abono a = await conForma(FormaDePago.transferencia);

      expect(a.forma, FormaDePago.transferencia);
      expect(a.pago.vuelto, Colones.cero);
    });
  });

  group('RegistrarAbono — el permiso', () {
    test('se exige antes de cualquier efecto', () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.caso.ejecutar(
          permiso: await _permisoDeAbonos(_rafael),
          idUsuario: 'otro-usuario',
          facturaId: 'f-de-agosto',
          clienteId: 'c-ana',
          saldoALaVista: Colones.de(45000),
          abonoId: 'ab-1',
          forma: FormaDePago.sinpe,
          monto: Colones.de(15000),
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(e.diario.pasos, isEmpty);
    });

    test('la colaboradora NO puede registrar abonos: la fila se abrió, no se copió', () async {
      expect(await _autorizar(_gabriela, Accion.registrarAbonos), isA<Denegado>());
    });

    test('y la colaboradora sí puede fiar, que es la otra mitad', () async {
      expect(await _autorizar(_gabriela, Accion.registrarVentaFiada), isA<PermisoSimple>());
    });
  });
}
