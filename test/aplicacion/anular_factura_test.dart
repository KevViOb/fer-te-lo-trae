import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/anular_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/bitacora.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/confirmacion_de_devolucion.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

/// Cuándo se anula.
final DateTime _ahora = DateTime.utc(2026, 9, 13, 16, 45, 12);

const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);

const String _motivo = 'Se registró dos veces';

class _Diario {
  final List<String> pasos = <String>[];
}

/// El doble del puerto de documentos.
class _Documentos implements RepositorioDocumentos {
  _Documentos(this._diario, this.factura);

  final _Diario _diario;
  final Factura? factura;
  final List<Anulacion> anuladas = <Anulacion>[];

  @override
  Future<Factura?> porId(String id) async {
    _diario.pasos.add('leer la factura');
    return factura;
  }

  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) async {
    _diario.pasos.add('anular');
    anuladas.add(anulacion);
  }

  @override
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no guarda');
  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista facturas');
  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');
  @override
  Future<Cotizacion?> cotizacionPorId(String id) =>
      throw UnimplementedError('este doble no busca cotizaciones');
  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) =>
      throw UnimplementedError('este doble no cruza cotización con factura');
  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca convertidas');
  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca pagadas');
  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) =>
      throw UnimplementedError('este doble no mide conversión');
  @override
  Future<CierreCaja> cierreDe(DiaContable dia) =>
      throw UnimplementedError('este doble no calcula el cierre');
  @override
  Future<TotalDelPeriodo> totalDe(Periodo periodo) =>
      throw UnimplementedError('este doble no calcula totales');
  @override
  Future<List<TotalDelPeriodo>> serieMensualDe(int anio) =>
      throw UnimplementedError('este doble no calcula la serie');
  @override
  Future<IngresosPorForma> ingresosPorFormaDe(Periodo periodo) =>
      throw UnimplementedError('este doble no desglosa ingresos');
  @override
  Future<LoMasVendido> loMasVendidoDe(Periodo periodo) =>
      throw UnimplementedError('este doble no arma lo más vendido');
}

class _Cuentas implements RepositorioCuentasPorCobrar {
  _Cuentas(this._diario, this.cuenta);

  final _Diario _diario;
  final CuentaPorCobrar? cuenta;

  /// Las cuentas que el caso de uso mandó anular, como llegaron.
  final List<CuentaPorCobrar> anuladas = <CuentaPorCobrar>[];

  /// Simula la carrera que el adaptador detecta contando filas.
  bool cambioMientrasTanto = false;

  @override
  Future<List<Abono>> abonosDe(String documentoId) async =>
      const <Abono>[];

  @override
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId) async {
    _diario.pasos.add('leer la cuenta');
    return cuenta;
  }

  @override
  Future<void> anular(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async {
    _diario.pasos.add('anular cuenta');
    if (cambioMientrasTanto) {
      throw CuentaQueCambio(cuenta.id);
    }
    anuladas.add(cuenta);
  }
  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no abre cuentas');
  @override
  Future<Colones> saldoDe(String clienteId) =>
      throw UnimplementedError('este doble no suma saldos');
  @override
  Future<void> registrarAbono(Abono abono, CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no registra abonos');
  @override
  Future<List<DeudaDeCliente>> quienesDeben() =>
      throw UnimplementedError('este doble no lista deudores');
  @override
  Future<List<CuentaDeLaDeuda>> deudaDe(String clienteId) =>
      throw UnimplementedError('este doble no detalla deudas');
}

/// Anota si el asiento llegó con la unidad de trabajo o suelto.
class _Bitacora implements Bitacora {
  _Bitacora(this._diario);

  final _Diario _diario;
  final List<AsientoBitacora> asientos = <AsientoBitacora>[];

  @override
  Future<void> asentar(AsientoBitacora asiento, {UnidadDeTrabajo? uow}) async {
    _diario.pasos.add(uow == null ? 'asentar suelto' : 'asentar');
    asientos.add(asiento);
  }
}

class _Motor implements MotorTransaccional {
  _Motor(this._diario);

  final _Diario _diario;

  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) async {
    _diario.pasos.add('abre transacción');
    try {
      final T r = await trabajo('contexto-de-prueba');
      _diario.pasos.add('confirma');
      return r;
    } catch (_) {
      _diario.pasos.add('deshace');
      rethrow;
    }
  }
}

Factura _factura({
  EstadoDeFactura estado = EstadoDeFactura.pagada,
  Anulacion? anulacion,
  DateTime? corregidaEn,
}) =>
    Factura(
      id: 'f-1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
      fechaHora: DateTime.utc(2026, 8, 20, 10),
      diaContable: DiaContable.deTexto('2026-08-20'),
      clienteId: 'c-ana',
      usuarioId: 'id-gabriela',
      dispositivoId: 'eq-1',
      lineas: <LineaDocumento>[
        LineaProducto(
          id: 'l-1',
          orden: 1,
          descripcion: 'Tenis',
          cantidad: 1,
          precioUnitario: Colones.de(45000),
          descuento: const SinDescuento(),
        ),
      ],
      descuentoTotal: const SinDescuento(),
      estado: estado,
      pagos: const <Pago>[],
      anulacion: anulacion,
      corregidaEn: corregidaEn,
    );

/// [sinFactura] existe porque un nulo por omisión no distingue los dos casos, que es lo que
/// `registrar_abono_test` aprendió con `sinCuenta`.
CuentaPorCobrar _cuenta({int fiado = 45000, int abonado = 0, EstadoDeCuenta? estado}) =>
    CuentaPorCobrar.rehidratada(
      id: 'cxc-1',
      documentoId: 'f-1',
      clienteId: 'c-ana',
      montoOriginal: Colones.de(fiado),
      saldo: Colones.de(fiado - abonado),
      estado: estado ?? (fiado == abonado ? EstadoDeCuenta.saldada : EstadoDeCuenta.abierta),
    );

class _Escenario {
  _Escenario({Factura? factura, bool sinFactura = false, CuentaPorCobrar? cuenta}) {
    documentos = _Documentos(diario, sinFactura ? null : (factura ?? _factura()));
    bitacora = _Bitacora(diario);
    cuentas = _Cuentas(diario, cuenta);
    caso = AnularFactura(
      documentos: documentos,
      cuentas: cuentas,
      bitacora: bitacora,
      ejecutor: EjecutorDeTransacciones(_Motor(diario)),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
    );
  }

  final _Diario diario = _Diario();
  late final _Documentos documentos;
  late final _Cuentas cuentas;
  late final _Bitacora bitacora;
  late final AnularFactura caso;

  Future<void> anular(
    PermisoSensible permiso, {
    String idUsuario = 'id-rafael',
    String motivo = _motivo,
    ConfirmacionDeDevolucion? devolucion,
  }) =>
      caso.ejecutar(
        permiso: permiso,
        idUsuario: idUsuario,
        facturaId: 'f-1',
        motivo: motivo,
        devolucion: devolucion,
      );
}

Future<Permiso> _autorizar(Sesion sesion, Accion accion) => ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(sesion, accion);

Future<PermisoSensible> _deAnular() async =>
    await _autorizar(_rafael, Accion.anularFactura) as PermisoSensible;

void main() {
  group('AnularFactura — el permiso, antes de tocar nada', () {
    test('un permiso de otra acción se rechaza sin leer nada', () async {
      final _Escenario e = _Escenario();
      final PermisoSensible delCierre =
          await _autorizar(_rafael, Accion.consultarCierreYReportes) as PermisoSensible;

      await expectLater(e.anular(delCierre), throwsA(isA<PermisoInvalido>()));
      expect(e.diario.pasos, isEmpty);
    });

    test('un permiso de otra persona se rechaza sin leer nada', () async {
      final _Escenario e = _Escenario();
      final PermisoSensible deRafael = await _deAnular();

      await expectLater(
        e.anular(deRafael, idUsuario: 'id-gabriela'),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(e.diario.pasos, isEmpty);
    });
  });

  test('con el reloj atrasado, la anulación no queda antes que lo que anula', () async {
    final DateTime adelantada = _ahora.add(const Duration(days: 2));
    final _Escenario e = _Escenario(factura: _factura(corregidaEn: adelantada));

    await e.anular(await _deAnular());

    expect(
      e.documentos.anuladas.single.fechaHora,
      adelantada.add(const Duration(milliseconds: 1)),
    );
    expect(e.bitacora.asientos.single.momento, _ahora);
  });

  group('AnularFactura — lo que se rechaza antes de abrir la transacción', () {
    test('un motivo en blanco se rechaza sin ninguna lectura', () async {
      final _Escenario e = _Escenario();
      final PermisoSensible permiso = await _deAnular();

      await expectLater(e.anular(permiso, motivo: '   '), throwsA(isA<MotivoDeAnulacionVacio>()));
      expect(e.diario.pasos, isEmpty);
    });

    test('sin factura → FacturaNoEncontrada, sin abrir la transacción', () async {
      final _Escenario e = _Escenario(sinFactura: true);
      final PermisoSensible permiso = await _deAnular();

      await expectLater(e.anular(permiso), throwsA(isA<FacturaNoEncontrada>()));
      expect(e.diario.pasos, <String>['leer la factura']);
    });

    test('R1 · ya anulada → FacturaYaAnulada, sin escribir nada', () async {
      final _Escenario e = _Escenario(
        factura: _factura(
          estado: EstadoDeFactura.anulada,
          anulacion: Anulacion(
            id: 'an-previa',
            facturaId: 'f-1',
            usuarioId: 'id-rafael',
            motivo: MotivoDeAnulacion('La primera vez'),
            fechaHora: DateTime.utc(2026, 9, 1, 9),
            montoPorDevolver: null,
          ),
        ),
      );
      final PermisoSensible permiso = await _deAnular();

      await expectLater(e.anular(permiso), throwsA(isA<FacturaYaAnulada>()));
      expect(e.diario.pasos, <String>['leer la factura']);
      expect(e.documentos.anuladas, isEmpty);
    });
  });

  group('AnularFactura — la cuenta por cobrar', () {
    test('R3 · con cuenta sin abonos anula las dos, sin confirmación y con monto cero', () async {
      final _Escenario e = _Escenario(
        factura: _factura(estado: EstadoDeFactura.fiada),
        cuenta: _cuenta(),
      );
      final PermisoSensible permiso = await _deAnular();

      await e.anular(permiso);

      expect(e.documentos.anuladas.single.montoPorDevolver, Colones.cero);
      final CuentaPorCobrar anulada = e.cuentas.anuladas.single;
      expect(anulada.estado, EstadoDeCuenta.anulada);
      expect(anulada.saldo, Colones.de(45000), reason: 'Anular no toca el saldo.');
      expect(e.bitacora.asientos.single.detalle, contains('cuenta por cobrar'));
      expect(
        e.bitacora.asientos.single.detalle,
        isNot(contains('devolución')),
        reason: 'Sin abonos no hay nada que devolver: es el caso borde de la ficha.',
      );
    });

    test('la R4 sin confirmación lanza DevolucionSinConfirmar, sin abrir la transacción',
        () async {
      final _Escenario e = _Escenario(
        factura: _factura(estado: EstadoDeFactura.fiada),
        cuenta: _cuenta(abonado: 18000),
      );
      final PermisoSensible permiso = await _deAnular();

      await expectLater(
        e.anular(permiso),
        throwsA(isA<DevolucionSinConfirmar>().having(
          (DevolucionSinConfirmar x) => x.abonado,
          'lleva lo abonado',
          Colones.de(18000),
        )),
      );
      expect(e.diario.pasos, <String>['leer la factura', 'leer la cuenta']);
      expect(e.documentos.anuladas, isEmpty);
      expect(e.cuentas.anuladas, isEmpty);
    });

    test('una confirmación de OTRO monto tampoco sirve', () async {
      final _Escenario e = _Escenario(
        factura: _factura(estado: EstadoDeFactura.fiada),
        cuenta: _cuenta(abonado: 18000),
      );
      final PermisoSensible permiso = await _deAnular();

      await expectLater(
        e.anular(permiso, devolucion: ConfirmacionDeDevolucion(Colones.de(15000))),
        throwsA(isA<DevolucionSinConfirmar>()),
      );
      expect(e.documentos.anuladas, isEmpty);
    });

    test('con la confirmación exacta anula las dos y guarda el monto', () async {
      final _Escenario e = _Escenario(
        factura: _factura(estado: EstadoDeFactura.fiada),
        cuenta: _cuenta(abonado: 18000),
      );
      final PermisoSensible permiso = await _deAnular();

      await e.anular(permiso, devolucion: ConfirmacionDeDevolucion(Colones.de(18000)));

      expect(e.documentos.anuladas.single.montoPorDevolver, Colones.de(18000));
      expect(e.cuentas.anuladas.single.estado, EstadoDeCuenta.anulada);
    });

    test('una fiada saldada es la R4 con todo lo fiado abonado', () async {
      final _Escenario e = _Escenario(
        factura: _factura(estado: EstadoDeFactura.pagada),
        cuenta: _cuenta(abonado: 45000),
      );
      final PermisoSensible permiso = await _deAnular();

      await e.anular(permiso, devolucion: ConfirmacionDeDevolucion(Colones.de(45000)));

      expect(e.documentos.anuladas.single.montoPorDevolver, Colones.de(45000));
      expect(e.cuentas.anuladas.single.estado, EstadoDeCuenta.anulada);
    });

    test('con pago inicial y abonos, el monto por devolver es solo lo abonado', () async {
      final _Escenario e = _Escenario(
        factura: _factura(estado: EstadoDeFactura.fiada),
        cuenta: _cuenta(fiado: 30000, abonado: 18000),
      );
      final PermisoSensible permiso = await _deAnular();

      await e.anular(permiso, devolucion: ConfirmacionDeDevolucion(Colones.de(18000)));

      expect(e.documentos.anuladas.single.montoPorDevolver, Colones.de(18000));
    });

    test('R2 · sin cuenta el monto es nulo, y el asiento es el de siempre', () async {
      final _Escenario e = _Escenario();
      final PermisoSensible permiso = await _deAnular();

      await e.anular(permiso);

      expect(e.documentos.anuladas.single.montoPorDevolver, isNull);
      expect(e.cuentas.anuladas, isEmpty);
      expect(e.bitacora.asientos.single.detalle, isNot(contains('cuenta por cobrar')));
    });

    test('el asiento nombra la cuenta y, en la R4, el monto, del mismo instante', () async {
      final _Escenario e = _Escenario(
        factura: _factura(estado: EstadoDeFactura.fiada),
        cuenta: _cuenta(abonado: 18000),
      );
      final PermisoSensible permiso = await _deAnular();

      await e.anular(permiso, devolucion: ConfirmacionDeDevolucion(Colones.de(18000)));

      final AsientoBitacora asiento = e.bitacora.asientos.single;
      expect(asiento.detalle, contains('cuenta por cobrar'));
      expect(asiento.detalle, contains('18 000'));

      expect(asiento.detalle, endsWith('Motivo: $_motivo'));
      expect(asiento.momento, e.documentos.anuladas.single.fechaHora);
    });

    test('el orden: la cuenta se lee afuera y se anula adentro, entre la anulación y el asiento',
        () async {
      final _Escenario e = _Escenario(
        factura: _factura(estado: EstadoDeFactura.fiada),
        cuenta: _cuenta(),
      );
      final PermisoSensible permiso = await _deAnular();

      await e.anular(permiso);

      expect(e.diario.pasos, <String>[
        'leer la factura',
        'leer la cuenta',
        'abre transacción',
        'anular',
        'anular cuenta',
        'asentar',
        'confirma',
      ]);
    });

    test('CuentaQueCambio que sube del puerto deshace la transacción, y no queda asiento', () async {
      final _Escenario e = _Escenario(
        factura: _factura(estado: EstadoDeFactura.fiada),
        cuenta: _cuenta(),
      );
      e.cuentas.cambioMientrasTanto = true;
      final PermisoSensible permiso = await _deAnular();

      await expectLater(e.anular(permiso), throwsA(isA<CuentaQueCambio>()));
      expect(e.diario.pasos.last, 'deshace');
      expect(e.bitacora.asientos, isEmpty);
    });
  });

  group('AnularFactura — lo que escribe, y en qué orden', () {
    test('anula con el motivo recortado, el autor y la hora del reloj', () async {
      final _Escenario e = _Escenario();
      final PermisoSensible permiso = await _deAnular();

      await e.anular(permiso, motivo: '  $_motivo  ');

      final Anulacion anulacion = e.documentos.anuladas.single;
      expect(anulacion.id, 'id-1');
      expect(anulacion.facturaId, 'f-1');
      expect(anulacion.usuarioId, 'id-rafael');
      expect(anulacion.motivo.texto, _motivo);
      expect(anulacion.fechaHora, _ahora);
    });

    test('las lecturas van afuera y las tres escrituras adentro, en ese orden', () async {
      final _Escenario e = _Escenario();
      final PermisoSensible permiso = await _deAnular();

      await e.anular(permiso);

      expect(e.diario.pasos, <String>[
        'leer la factura',
        'leer la cuenta',
        'abre transacción',
        'anular',
        'asentar',
        'confirma',
      ]);
    });

    test('un asiento factura.anulada con autor, número y motivo, del mismo instante', () async {
      final _Escenario e = _Escenario();
      final PermisoSensible permiso = await _deAnular();

      await e.anular(permiso);

      final AsientoBitacora asiento = e.bitacora.asientos.single;
      expect(asiento.tipo, AsientoDeCorreccion.facturaAnulada);
      expect(asiento.idAutor, 'id-rafael');
      expect(asiento.momento, e.documentos.anuladas.single.fechaHora);
      expect(asiento.detalle, contains('F-8001'));
      expect(asiento.detalle, contains(_motivo));
      expect(
        asiento.id,
        isNot(e.documentos.anuladas.single.id),
        reason: 'Dos filas, dos identidades: las dos salen del generador y no se repiten.',
      );
    });
  });
}
