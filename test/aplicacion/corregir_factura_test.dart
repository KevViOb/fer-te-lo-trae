import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/corregir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/fallos_de_correccion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/fallos_de_emision.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/producir_papel.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/reglas_del_cobro.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/bitacora.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_de_correcciones.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/correccion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/confirmacion_de_fiado.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/confirmacion_de_descuentos.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/version_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/cambios_del_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 12, 23, 16, 45, 12);
const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela = Sesion(idUsuario: 'id-gab', nombre: 'gabriela', rol: Rol.colaboradora);
const String _motivo = 'Le cobré de más';

class _Documentos implements RepositorioDocumentos {
  _Documentos(this._diario, this.factura);

  final List<String> _diario;
  final Factura? factura;

  /// Lo que alguien toca en la pantalla mientras se lee la factura.
  void Function()? mientrasLee;

  @override
  Future<Factura?> porId(String id) async {
    _diario.add('leer la factura');
    mientrasLee?.call();
    return factura;
  }

  @override
  Object? noSuchMethod(Invocation llamada) =>
      throw UnimplementedError('este doble no hace ${llamada.memberName}');
}

class _Cuentas implements RepositorioCuentasPorCobrar {
  _Cuentas(this._diario, this.cuenta, this.saldos);

  final List<String> _diario;
  final CuentaPorCobrar? cuenta;

  /// Lo que cada cliente debe en total, contando la cuenta de esta factura, como lo suma la base.
  final Map<String, int> saldos;
  final List<CuentaPorCobrar> abiertas = <CuentaPorCobrar>[];

  /// Lo que alguien toca en la pantalla mientras se lee la deuda del cliente.
  void Function()? mientrasLeeLaDeuda;

  @override
  Future<List<Abono>> abonosDe(String documentoId) async =>
      const <Abono>[];

  @override
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId) async {
    _diario.add('leer la cuenta');
    return cuenta;
  }

  @override
  Future<Colones> saldoDe(String clienteId) async {
    _diario.add('leer la deuda previa');
    mientrasLeeLaDeuda?.call();
    return Colones.de(saldos[clienteId] ?? 0);
  }

  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async {
    _diario.add('abrir la cuenta');
    abiertas.add(cuenta);
  }

  @override
  Object? noSuchMethod(Invocation llamada) =>
      throw UnimplementedError('este doble no hace ${llamada.memberName}');
}

class _Correcciones implements RepositorioDeCorrecciones {
  _Correcciones(this._diario);

  final List<String> _diario;
  Factura? leida;
  Factura? corregida;
  ({CuentaPorCobrar leida, CuentaPorCobrar corregida})? cuenta;

  @override
  Future<void> corregir({
    required Factura leida,
    required Factura corregida,
    required ({CuentaPorCobrar leida, CuentaPorCobrar corregida})? cuenta,
    required UnidadDeTrabajo uow,
  }) async {
    _diario.add('corregir');
    this.leida = leida;
    this.corregida = corregida;
    this.cuenta = cuenta;
  }
}

class _Clientes implements RepositorioClientes {
  _Clientes(this._diario);

  final List<String> _diario;

  /// `c-1` es el 0007 y `c-2`, el 0008.
  @override
  Future<Cliente?> porId(String id) async {
    _diario.add('leer el cliente');
    final int? codigo = <String, int>{'c-1': 7, 'c-2': 8}[id];
    return codigo == null
        ? null
        : Cliente(id: id, codigo: CodigoCliente(codigo), nombre: 'Ana Ficticia', creadoEn: _ahora);
  }

  @override
  Object? noSuchMethod(Invocation llamada) =>
      throw UnimplementedError('este doble no hace ${llamada.memberName}');
}

class _Bitacora implements Bitacora {
  _Bitacora(this._diario);

  final List<String> _diario;
  final List<AsientoBitacora> asientos = <AsientoBitacora>[];

  @override
  Future<void> asentar(AsientoBitacora asiento, {UnidadDeTrabajo? uow}) async {
    _diario.add(uow == null ? 'asentar suelto' : 'asentar');
    asientos.add(asiento);
  }
}

class _Motor implements MotorTransaccional {
  _Motor(this._diario);

  final List<String> _diario;

  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) async {
    _diario.add('abre transacción');
    final T r = await trabajo('contexto-de-prueba');
    _diario.add('confirma');
    return r;
  }
}

LineaProducto _producto(int precio, {Descuento descuento = const SinDescuento()}) => LineaProducto(
      id: 'l-1',
      orden: 1,
      descripcion: 'Tenis',
      cantidad: 1,
      precioUnitario: Colones.de(precio),
      descuento: descuento,
    );

PagoEfectivo _efectivo(int monto) => PagoEfectivo(
      id: 'p-1',
      monto: Colones.de(monto),
      fechaHora: _ahora,
      efectivoEntregado: Colones.de(monto),
    );

/// Una venta de 20 000 del 6 de setiembre.
Factura _factura({
  int total = 20000,
  int pagado = 20000,
  String? clienteId,
  EstadoDeFactura? estado,
  DateTime? corregidaEn,
}) {
  final EstadoDeFactura cual =
      estado ?? (pagado < total ? EstadoDeFactura.fiada : EstadoDeFactura.pagada);
  return Factura(
    id: 'f-1',
    numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
    fechaHora: DateTime.utc(2026, 9, 6, 15, 30),
    diaContable: DiaContable.deTexto('2026-09-06'),
    clienteId: clienteId,
    usuarioId: 'id-gab',
    dispositivoId: 'eq-1',
    lineas: <LineaDocumento>[_producto(total)],
    descuentoTotal: const SinDescuento(),
    estado: cual,
    pagos: <Pago>[if (pagado > 0) _efectivo(pagado)],
    cotizacionOrigenId: 'cot-1',
    anulacion: cual != EstadoDeFactura.anulada
        ? null
        : Anulacion(
            id: 'an-1',
            facturaId: 'f-1',
            usuarioId: 'id-rafael',
            motivo: MotivoDeAnulacion('x'),
            fechaHora: _ahora,
            montoPorDevolver: null,
          ),
    corregidaEn: corregidaEn,
  );
}

CuentaPorCobrar _cuenta({required int fiado, int abonado = 0}) => CuentaPorCobrar.rehidratada(
      id: 'k-1',
      documentoId: 'f-1',
      clienteId: 'c-1',
      montoOriginal: Colones.de(fiado),
      saldo: Colones.de(fiado - abonado),
      estado: fiado == abonado ? EstadoDeCuenta.saldada : EstadoDeCuenta.abierta,
    );

/// Un borrador de cero con el total, lo pagado y el cliente que se le digan.
BorradorDeFactura _borrador({
  required int total,
  required int pagado,
  bool fiada = false,
  String? clienteId,
}) {
  final BorradorDeFactura borrador = BorradorDeFactura()
    ..agregar(_producto(total))
    ..clienteId = clienteId
    ..marcarFiada(fiada: fiada);
  if (pagado > 0) {
    borrador.agregarPago(_efectivo(pagado));
  }
  return borrador;
}

/// Lo que se aceptó en el aviso.
typedef _Aceptado = ({int anterior, int nuevo, List<CambioDeCobro>? cobro});

_Aceptado _acepto(int anterior, int nuevo, {List<CambioDeCobro>? cobro}) =>
    (anterior: anterior, nuevo: nuevo, cobro: cobro);

class _Escenario {
  _Escenario({
    Factura? factura,
    bool sinFactura = false,
    CuentaPorCobrar? cuenta,
    Map<String, int> saldos = const <String, int>{},
  })  : documentos = _Documentos(diario, sinFactura ? null : factura ?? _factura()),
        cuentas = _Cuentas(diario, cuenta, saldos) {
    diario.clear();
  }

  static final List<String> diario = <String>[];

  final _Documentos documentos;
  final _Cuentas cuentas;
  final _Correcciones correcciones = _Correcciones(diario);
  final _Bitacora bitacora = _Bitacora(diario);

  /// Los permisos salen de `ControlDeAcceso`, que es la única puerta que los da.
  static ControlDeAcceso control([BitacoraEnMemoria? bitacora]) => ControlDeAcceso(
        repositorioUsuarios: RepositorioUsuariosEnMemoria(),
        segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
        bitacora: bitacora ?? BitacoraEnMemoria(),
        reloj: RelojFijo(_ahora),
        identificadores: GeneradorEnSecuencia(),
        autenticacion: Autenticacion(DerivadorFalso()),
      );

  Future<void> corregir(
    BorradorDeFactura borrador, {
    VersionDeFactura? aLaVista,
    String motivo = _motivo,
    Accion accion = Accion.editarFacturaEmitida,
    _Aceptado? confirmacion,
    bool aceptoElCliente = true,
    ConfirmacionDeDescuentos? descuentos,
    bool conPermisoDeFiado = true,
    ConfirmacionDeFiado? fiado,
  }) async {
    final PermisoSensible permiso = await control().autorizar(_rafael, accion) as PermisoSensible;
    final PermisoSimple? deFiar = conPermisoDeFiado
        ? await control().autorizar(_rafael, Accion.registrarVentaFiada) as PermisoSimple
        : null;
    await CorregirFactura(
      documentos: documentos,
      cuentas: cuentas,
      correcciones: correcciones,
      clientes: _Clientes(diario),
      bitacora: bitacora,
      ejecutor: EjecutorDeTransacciones(_Motor(diario)),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
    ).ejecutar(
      permiso: permiso,
      idUsuario: _rafael.idUsuario,
      facturaId: 'f-1',
      version: aLaVista ??
          VersionDeFactura.de(documentos.factura ?? _factura(), cuentas.cuenta),
      borrador: borrador,
      motivo: motivo,
      confirmacion: confirmacion == null
          ? null
          : ConfirmacionDeCorreccion(
              totalAnterior: Colones.de(confirmacion.anterior),
              totalNuevo: Colones.de(confirmacion.nuevo),
              cobro: confirmacion.cobro ??
                  cambiosDelCobro(
                    pagosAntes: documentos.factura!.pagos,
                    fiadoAntes: cuentas.cuenta?.montoOriginal ?? Colones.cero,
                    pagosDespues: borrador.pagos,
                    fiadoDespues: borrador.montoFiado,
                  ),
              cliente: aceptoElCliente
                  ? cambioDeCliente(documentos.factura!.clienteId, borrador.clienteId)
                  : null,
            ),
      confirmacionDeDescuentos: descuentos,
      permisoDeFiado: deFiar,
      confirmacionDeFiado: fiado,
    );
  }

  /// Que el intento lance [error] y no haya escrito nada.
  Future<void> rechaza(Future<void> intento, Matcher error) async {
    await expectLater(intento, throwsA(error));
    expect(diario, isNot(contains('abre transacción')));
    expect(correcciones.corregida, isNull);
    expect(bitacora.asientos, isEmpty);
  }
}

void main() {
  group('el camino feliz', () {
    test('lee todo afuera y escribe todo adentro, con el asiento al final', () async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000),
        saldos: <String, int>{'c-1': 20000},
      );

      await e.corregir(
        _borrador(total: 25000, pagado: 0, fiada: true, clienteId: 'c-1'),
        confirmacion: _acepto(20000, 25000),
      );

      final int abre = _Escenario.diario.indexOf('abre transacción');
      expect(
        _Escenario.diario.sublist(0, abre),
        everyElement(startsWith('leer')),
        reason: 'Antes de abrir solo se lee.',
      );
      expect(
        _Escenario.diario.sublist(abre),
        <String>['abre transacción', 'corregir', 'asentar', 'confirma'],
        reason: 'Con la transacción abierta no se lee nada, y el asiento no va suelto.',
      );
    });

    test('conserva lo que no se corrige y dice cuándo', () async {
      final _Escenario e = _Escenario();

      await e.corregir(_borrador(total: 15000, pagado: 15000), confirmacion: _acepto(20000, 15000));

      final Factura corregida = e.correcciones.corregida!;
      expect(corregida.total, Colones.de(15000));
      expect(corregida.numero.valor, 8001);
      expect(corregida.diaContable, DiaContable.deTexto('2026-09-06'));
      expect(corregida.usuarioId, 'id-gab', reason: 'La vendió Gabriela, aunque corrija Rafael.');
      expect(corregida.cotizacionOrigenId, 'cot-1');
      expect(corregida.corregidaEn, _ahora);
      expect(e.correcciones.leida, same(e.documentos.factura));
      expect(e.correcciones.cuenta, isNull);
      expect(e.cuentas.abiertas, isEmpty);
    });

    test('el asiento dice quién, cuándo, por qué, y qué decía antes y después', () async {
      final _Escenario e = _Escenario(factura: _factura(clienteId: 'c-1'));

      await e.corregir(
        _borrador(total: 15000, pagado: 15000, clienteId: 'c-2'),
        motivo: '  Le cobré de más ',
        confirmacion: _acepto(20000, 15000),
      );

      final AsientoBitacora asiento = e.bitacora.asientos.single;
      expect(asiento.tipo, 'correccion.factura_corregida');
      expect(asiento.idAutor, 'id-rafael');
      expect(asiento.momento, _ahora);
      expect(asiento.detalle, contains('F-8001'));
      expect(asiento.detalle, contains('Motivo: Le cobré de más'));
      expect(asiento.detalle, contains(Colones.de(20000).presentado));
      expect(asiento.detalle, contains(Colones.de(15000).presentado));
      final Map<String, Object?> antes = jsonDecode(asiento.valorAnterior!) as Map<String, Object?>;
      final Map<String, Object?> despues = jsonDecode(asiento.valorNuevo!) as Map<String, Object?>;
      expect(antes['total'], 20000);
      expect(antes['cliente'], '0007');
      expect(despues['total'], 15000);
      expect(despues['cliente'], '0008');
      expect(
        '${asiento.detalle}${asiento.valorAnterior}${asiento.valorNuevo}',
        isNot(contains('Ana')),
        reason: 'La bitácora no se borra: el nombre del cliente no entra.',
      );
    });
  });

  test('con el reloj atrasado, la marca no retrocede y el asiento dice la hora real', () async {
    final DateTime adelantada = _ahora.add(const Duration(days: 2));
    final _Escenario e = _Escenario(factura: _factura(corregidaEn: adelantada));

    await e.corregir(
      _borrador(total: 15000, pagado: 15000),
      confirmacion: _acepto(20000, 15000),
    );

    expect(
      e.correcciones.corregida!.corregidaEn,
      adelantada.add(const Duration(milliseconds: 1)),
    );
    expect(e.bitacora.asientos.single.momento, _ahora);
  });

  test('el motivo va al final del asiento: no puede hacerse pasar por los totales', () async {
    final _Escenario e = _Escenario();

    await e.corregir(
      _borrador(total: 15000, pagado: 15000),
      motivo: 'ok. Total anterior: ₡1',
      confirmacion: _acepto(20000, 15000),
    );

    expect(
      e.bitacora.asientos.single.detalle,
      'Factura F-8001 corregida. Total anterior: ${Colones.de(20000).presentado}. '
      'Total nuevo: ${Colones.de(15000).presentado}. Motivo: ok. Total anterior: ₡1',
    );
  });

  group('lo que se guarda es lo que había al tocar guardar, aunque el borrador siga cambiando', () {
    test('quitar el pago mientras se lee la deuda no descuadra pagado + saldo = total', () async {
      final _Escenario e = _Escenario(factura: _factura(clienteId: 'c-1'));
      final BorradorDeFactura borrador =
          _borrador(total: 20000, pagado: 5000, fiada: true, clienteId: 'c-1');
      e.cuentas.mientrasLeeLaDeuda = () => borrador.quitarPago(0);

      await e.corregir(borrador, confirmacion: _acepto(20000, 20000));

      expect(borrador.pagos, isEmpty, reason: 'La prueba no diría nada si nadie lo hubiera tocado.');
      final Factura corregida = e.correcciones.corregida!;
      expect(corregida.pagos.map((Pago p) => p.monto), <Colones>[Colones.de(5000)]);
      expect(e.cuentas.abiertas.single.montoOriginal, Colones.de(15000));
      final Map<String, Object?> asentado =
          jsonDecode(e.bitacora.asientos.single.valorNuevo!) as Map<String, Object?>;
      expect(asentado['deuda'], 15000);
      expect((asentado['pagos']! as List<Object?>).length, 1);
    });

    test('pasarla a otro cliente sin haberlo aceptado vuelve a preguntar', () async {
      for (final String? destino in <String?>['c-2', null]) {
        final _Escenario e = _Escenario(factura: _factura(clienteId: 'c-1'));

        await expectLater(
          e.corregir(
            _borrador(total: 20000, pagado: 20000, clienteId: destino),
            confirmacion: _acepto(20000, 20000),
            aceptoElCliente: false,
          ),
          throwsA(
            isA<CorreccionSinConfirmar>().having(
              (CorreccionSinConfirmar f) => f.cliente,
              'cliente',
              (antes: 'c-1', despues: destino),
            ),
          ),
        );
        expect(e.correcciones.corregida, isNull);
      }
    });

    test('desde la primera lectura: ni las líneas, ni el cliente, ni el descuento', () async {
      final _Escenario e = _Escenario(factura: _factura(clienteId: 'c-1'));
      final BorradorDeFactura borrador =
          _borrador(total: 15000, pagado: 15000, clienteId: 'c-1');
      e.documentos.mientrasLee = () => borrador
        ..quitar(1)
        ..descuentoTotal = DescuentoMonto(1)
        ..clienteId = 'c-2';

      await e.corregir(borrador, confirmacion: _acepto(20000, 15000));

      final Factura corregida = e.correcciones.corregida!;
      expect(corregida.total, Colones.de(15000));
      expect(corregida.clienteId, 'c-1');
      expect(corregida.pagos.single.monto, Colones.de(15000));
    });
  });

  group('la deuda', () {
    test('sin abonos se ajusta a la nueva', () async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 5000, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 15000),
        saldos: <String, int>{'c-1': 15000},
      );

      await e.corregir(
        _borrador(total: 12000, pagado: 5000, fiada: true, clienteId: 'c-1'),
        confirmacion: _acepto(20000, 12000),
      );

      expect(e.correcciones.cuenta!.leida, same(e.cuentas.cuenta));
      expect(e.correcciones.cuenta!.corregida.montoOriginal, Colones.de(7000));
      expect(e.correcciones.cuenta!.corregida.saldo, Colones.de(7000));
      expect(e.correcciones.corregida!.estado, EstadoDeFactura.fiada);
    });

    test('con abonos, el saldo se ajusta y lo abonado queda', () async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000, abonado: 8000),
        saldos: <String, int>{'c-1': 12000},
      );

      await e.corregir(
        _borrador(total: 18000, pagado: 0, fiada: true, clienteId: 'c-1'),
        confirmacion: _acepto(20000, 18000),
      );

      expect(e.correcciones.cuenta!.corregida.saldo, Colones.de(10000));
      expect(e.correcciones.cuenta!.corregida.abonado, Colones.de(8000));
      expect(e.correcciones.corregida!.estado, EstadoDeFactura.fiada);
    });

    test('la deuda que baja justo hasta lo abonado deja la factura pagada', () async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000, abonado: 8000),
        saldos: <String, int>{'c-1': 12000},
      );

      await e.corregir(
        _borrador(total: 8000, pagado: 0, fiada: true, clienteId: 'c-1'),
        confirmacion: _acepto(20000, 8000),
      );

      expect(e.correcciones.cuenta!.corregida.estado, EstadoDeCuenta.saldada);
      expect(
        e.correcciones.corregida!.estado,
        EstadoDeFactura.pagada,
        reason: '`pagada` es que no queda deuda, no que se pagó al emitir.',
      );
    });

    test('una saldada que sube vuelve a quedar fiada', () async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1', estado: EstadoDeFactura.pagada),
        cuenta: _cuenta(fiado: 20000, abonado: 20000),
      );

      await e.corregir(
        _borrador(total: 23000, pagado: 0, fiada: true, clienteId: 'c-1'),
        confirmacion: _acepto(20000, 23000),
      );

      expect(e.correcciones.cuenta!.corregida.saldo, Colones.de(3000));
      expect(e.correcciones.cuenta!.corregida.estado, EstadoDeCuenta.abierta);
      expect(e.correcciones.corregida!.estado, EstadoDeFactura.fiada);
    });

    test('de contado a fiada abre la cuenta por lo que queda debiendo', () async {
      final _Escenario e = _Escenario();

      await e.corregir(
        _borrador(total: 20000, pagado: 5000, fiada: true, clienteId: 'c-1'),
        confirmacion: _acepto(20000, 20000),
      );

      expect(e.correcciones.cuenta, isNull);
      final CuentaPorCobrar abierta = e.cuentas.abiertas.single;
      expect(abierta.documentoId, 'f-1');
      expect(abierta.clienteId, 'c-1');
      expect(abierta.montoOriginal, Colones.de(15000));
      expect(e.correcciones.corregida!.estado, EstadoDeFactura.fiada);
      expect(
        _Escenario.diario.sublist(_Escenario.diario.indexOf('abre transacción')),
        <String>['abre transacción', 'corregir', 'abrir la cuenta', 'asentar', 'confirma'],
      );
    });

    test('de fiada a contado la deja saldada en cero, sin borrarla', () async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000),
        saldos: <String, int>{'c-1': 20000},
      );

      await e.corregir(
        _borrador(total: 20000, pagado: 20000),
        confirmacion: _acepto(20000, 20000),
        conPermisoDeFiado: false,
      );

      expect(e.correcciones.cuenta!.corregida.montoOriginal, Colones.cero);
      expect(e.correcciones.cuenta!.corregida.estado, EstadoDeCuenta.saldada);
      expect(e.correcciones.corregida!.estado, EstadoDeFactura.pagada);
      expect(e.correcciones.corregida!.clienteId, isNull);
    });

    test('la cuenta se manda aunque la deuda no cambie: detecta el abono en el medio', () async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000, abonado: 8000),
        saldos: <String, int>{'c-1': 12000},
      );
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(LineaProducto(
          id: 'l-1',
          orden: 1,
          descripcion: 'Bolso',
          cantidad: 1,
          precioUnitario: Colones.de(20000),
          descuento: const SinDescuento(),
        ))
        ..clienteId = 'c-1'
        ..marcarFiada(fiada: true);

      await e.corregir(borrador, confirmacion: _acepto(20000, 20000));

      expect(e.correcciones.cuenta, isNotNull);
      expect(e.correcciones.cuenta!.corregida.saldo, Colones.de(12000));
    });
  });

  group('el aviso dice qué cambia en el cobro', () {
    PagoElectronico sinpe(int monto) => PagoElectronico(
          id: 'p-2',
          monto: Colones.de(monto),
          fechaHora: _ahora,
          canal: CanalElectronico.sinpe,
        );

    /// Los mismos ₡20 000, con ₡10 000 pasados de efectivo a SINPE.
    BorradorDeFactura mitadEnSinpe() => _borrador(total: 20000, pagado: 10000)
      ..agregarPago(sinpe(10000));

    final List<CambioDeCobro> deEfectivoASinpe = <CambioDeCobro>[
      (forma: 'Efectivo', monto: Colones.de(10000), sube: false),
      (forma: 'SINPE Móvil', monto: Colones.de(10000), sube: true),
    ];

    test('sin confirmar, lo lleva aunque el total sea el mismo', () async {
      final _Escenario e = _Escenario();

      await e.rechaza(
        e.corregir(mitadEnSinpe()),
        isA<CorreccionSinConfirmar>()
            .having((CorreccionSinConfirmar f) => f.totalNuevo, 'el total', Colones.de(20000))
            .having((CorreccionSinConfirmar f) => f.cobro, 'el cobro', deEfectivoASinpe),
      );
    });

    test('aceptar los totales con otro cobro no alcanza; con ése, sí', () async {
      final _Escenario e = _Escenario();

      await e.rechaza(
        e.corregir(
          mitadEnSinpe(),
          confirmacion: _acepto(20000, 20000, cobro: const <CambioDeCobro>[]),
        ),
        isA<CorreccionSinConfirmar>(),
      );
      await e.corregir(
        mitadEnSinpe(),
        confirmacion: _acepto(20000, 20000, cobro: deEfectivoASinpe),
      );

      expect(e.correcciones.corregida!.pagos, hasLength(2));
    });

    test('lo fiado se compara con lo que la venta dejó debiendo, no con el saldo', () async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000, abonado: 8000),
        saldos: <String, int>{'c-1': 12000},
      );

      await e.rechaza(
        e.corregir(_borrador(total: 18000, pagado: 0, fiada: true, clienteId: 'c-1')),
        isA<CorreccionSinConfirmar>().having(
          (CorreccionSinConfirmar f) => f.cobro,
          'el cobro',
          <CambioDeCobro>[(forma: 'Fiado', monto: Colones.de(2000), sube: false)],
        ),
      );
    });
  });

  group('lo que no deja pasar', () {
    test('a la colaboradora se le niega y queda asentado', () async {
      final BitacoraEnMemoria bitacora = BitacoraEnMemoria();

      final Permiso permiso = await _Escenario.control(bitacora)
          .autorizar(_gabriela, Accion.editarFacturaEmitida);

      expect(permiso, isA<Denegado>());
      expect(bitacora.porTipo(AsientoDeSeguridad.accesoDenegado), hasLength(1));
    });

    test('el permiso de otra puerta no sirve, y se mira antes de leer nada', () async {
      final _Escenario e = _Escenario();

      await e.rechaza(
        e.corregir(
          _borrador(total: 15000, pagado: 15000),
          accion: Accion.anularFactura,
          confirmacion: _acepto(20000, 15000),
        ),
        isA<PermisoInvalido>(),
      );
      expect(_Escenario.diario, isEmpty);
    });

    test('dejarla fiada exige además el permiso de fiar, antes de leer nada', () async {
      final _Escenario e = _Escenario();

      await e.rechaza(
        e.corregir(
          _borrador(total: 20000, pagado: 0, fiada: true, clienteId: 'c-1'),
          conPermisoDeFiado: false,
          confirmacion: _acepto(20000, 20000),
        ),
        isA<PermisoInvalido>(),
      );
      expect(_Escenario.diario, isEmpty);
    });

    test('sin motivo no sigue, y no lee nada', () async {
      final _Escenario e = _Escenario();

      await e.rechaza(
        e.corregir(
          _borrador(total: 15000, pagado: 15000),
          motivo: '  ',
          confirmacion: _acepto(20000, 15000),
        ),
        isA<MotivoDeCorreccionVacio>(),
      );
      expect(_Escenario.diario, isEmpty);
    });

    test('una factura que no está, o que ya se anuló', () async {
      final _Escenario sin = _Escenario(sinFactura: true);
      await sin.rechaza(
        sin.corregir(_borrador(total: 1000, pagado: 1000)),
        isA<FacturaNoEncontrada>(),
      );

      final _Escenario anulada = _Escenario(factura: _factura(estado: EstadoDeFactura.anulada));
      await anulada.rechaza(
        anulada.corregir(_borrador(total: 1000, pagado: 1000), confirmacion: _acepto(20000, 1000)),
        isA<FacturaYaAnulada>(),
      );
    });

    test('sin aceptar no guarda, y dice el día y los dos totales', () async {
      final _Escenario e = _Escenario();

      await e.rechaza(
        e.corregir(_borrador(total: 15000, pagado: 15000)),
        isA<CorreccionSinConfirmar>()
            .having((CorreccionSinConfirmar f) => f.diaContable.texto, 'el día', '2026-09-06')
            .having((CorreccionSinConfirmar f) => f.totalAnterior, 'antes', Colones.de(20000))
            .having((CorreccionSinConfirmar f) => f.totalNuevo, 'después', Colones.de(15000)),
      );
      await e.rechaza(
        e.corregir(_borrador(total: 15000, pagado: 15000), confirmacion: _acepto(20000, 16000)),
        isA<CorreccionSinConfirmar>(),
      );
    });

    test('la deuda nueva no puede bajar de lo abonado', () async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000, abonado: 8000),
        saldos: <String, int>{'c-1': 12000},
      );

      await e.rechaza(
        e.corregir(
          _borrador(total: 7999, pagado: 0, fiada: true, clienteId: 'c-1'),
          confirmacion: _acepto(20000, 7999),
        ),
        isA<DeudaNoCubreLoAbonado>()
            .having((DeudaNoCubreLoAbonado f) => f.abonado, 'lo abonado', Colones.de(8000)),
      );
      await e.rechaza(
        e.corregir(
          _borrador(total: 20000, pagado: 0, fiada: true, clienteId: 'c-2'),
          confirmacion: _acepto(20000, 20000),
        ),
        isA<CambioDeClienteConAbonos>()
            .having((CambioDeClienteConAbonos f) => f.abonado, 'lo abonado', Colones.de(8000)),
      );
    });

    test('guardar sin cambiar nada lo dice, aunque esté confirmado', () async {
      for (final (Factura factura, CuentaPorCobrar? cuenta) in <(Factura, CuentaPorCobrar?)>[
        (_factura(clienteId: 'c-1'), null),
        (_factura(pagado: 5000, clienteId: 'c-1'), _cuenta(fiado: 15000)),
        (
          _factura(pagado: 0, clienteId: 'c-1', estado: EstadoDeFactura.pagada),
          _cuenta(fiado: 20000, abonado: 20000),
        ),
      ]) {
        final _Escenario e = _Escenario(factura: factura, cuenta: cuenta);
        await e.rechaza(
          e.corregir(BorradorDeFactura.desde(factura), confirmacion: _acepto(20000, 20000)),
          isA<CorreccionSinCambios>(),
        );
      }
    });

    test('las reglas del cobro son las de emitir', () async {
      final _Escenario e = _Escenario();
      final _Aceptado acepto = _acepto(20000, 15000);

      await e.rechaza(e.corregir(BorradorDeFactura(), confirmacion: acepto),
          isA<DocumentoSinLineas>());
      await e.rechaza(e.corregir(_borrador(total: 15000, pagado: 14000), confirmacion: acepto),
          isA<FacturaSinCobrar>());
      await e.rechaza(e.corregir(_borrador(total: 15000, pagado: 16000), confirmacion: acepto),
          isA<FacturaSinCobrar>());
      await e.rechaza(
          e.corregir(_borrador(total: 15000, pagado: 0, fiada: true), confirmacion: acepto),
          isA<FiadoSinCliente>());
    });

    test('un descuento de más del 40 % se confirma igual que al emitir', () async {
      final _Escenario e = _Escenario();
      BorradorDeFactura rebajado() => BorradorDeFactura()
        ..agregar(_producto(20000, descuento: DescuentoPorcentaje(50)))
        ..agregarPago(_efectivo(10000));

      await e.rechaza(
        e.corregir(rebajado(), confirmacion: _acepto(20000, 10000)),
        isA<DescuentosSinConfirmar>(),
      );
      await e.corregir(
        rebajado(),
        confirmacion: _acepto(20000, 10000),
        descuentos: ConfirmacionDeDescuentos(rebajado().descuentosExcesivos),
      );
      expect(e.correcciones.corregida!.total, Colones.de(10000));
    });

    test('un cliente que este equipo no tiene no se escribe sin su código', () async {
      final _Escenario e = _Escenario();
      await e.rechaza(
        e.corregir(
          _borrador(total: 20000, pagado: 20000, clienteId: 'c-9'),
          confirmacion: _acepto(20000, 20000),
        ),
        isA<ClienteAusente>(),
      );
    });
  });

  group('cambió con el editor abierto', () {
    final DateTime antes = DateTime.utc(2026, 12, 1);

    test('otra corrección con el mismo total: no se guarda', () async {
      for (final (DateTime? vista, DateTime? hoy) in <(DateTime?, DateTime?)>[
        (null, antes),
        (antes, antes.add(const Duration(milliseconds: 1))),
      ]) {
        final _Escenario e = _Escenario(factura: _factura(corregidaEn: hoy));
        await e.rechaza(
          e.corregir(
            _borrador(total: 15000, pagado: 15000),
            aLaVista: VersionDeFactura.de(_factura(corregidaEn: vista), null),
            confirmacion: _acepto(20000, 15000),
          ),
          isA<FacturaQueCambio>(),
        );
      }
    });

    test('un abono, aunque sea el que la salda: cambió la deuda', () async {
      for (final int abonado in <int>[8000, 20000]) {
        final _Escenario e = _Escenario(
          factura: _factura(
            pagado: 0,
            clienteId: 'c-1',
            estado: abonado == 20000 ? EstadoDeFactura.pagada : EstadoDeFactura.fiada,
          ),
          cuenta: _cuenta(fiado: 20000, abonado: abonado),
        );
        await e.rechaza(
          e.corregir(
            _borrador(total: 25000, pagado: 0, fiada: true, clienteId: 'c-1'),
            aLaVista: VersionDeFactura.de(
              _factura(pagado: 0, clienteId: 'c-1'),
              _cuenta(fiado: 20000),
            ),
            confirmacion: _acepto(20000, 25000),
          ),
          isA<CuentaQueCambio>(),
        );
      }
    });

    test('una anulación: lo dice como anulada, no como cambiada', () async {
      final _Escenario e = _Escenario(factura: _factura(estado: EstadoDeFactura.anulada));
      await e.rechaza(
        e.corregir(
          _borrador(total: 15000, pagado: 15000),
          aLaVista: VersionDeFactura.de(_factura(), null),
          confirmacion: _acepto(20000, 15000),
        ),
        isA<FacturaYaAnulada>(),
      );
    });

    test('una cuenta que aparece o desaparece también es un cambio', () async {
      for (final (CuentaPorCobrar? vista, CuentaPorCobrar? hoy)
          in <(CuentaPorCobrar?, CuentaPorCobrar?)>[
        (null, _cuenta(fiado: 0)),
        (_cuenta(fiado: 0), null),
      ]) {
        final _Escenario e = _Escenario(cuenta: hoy);
        await e.rechaza(
          e.corregir(
            _borrador(total: 15000, pagado: 15000),
            aLaVista: VersionDeFactura.de(_factura(), vista),
            confirmacion: _acepto(20000, 15000),
          ),
          isA<FacturaQueCambio>(),
        );
      }
    });

    test('un cambio de estado solo, o la versión de otra factura, tampoco pasan', () async {
      final _Escenario e = _Escenario();
      final Factura otra = Factura(
        id: 'f-2',
        numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8002),
        fechaHora: _ahora,
        diaContable: DiaContable.deTexto('2026-09-06'),
        clienteId: null,
        usuarioId: 'id-gab',
        dispositivoId: 'eq-1',
        lineas: <LineaDocumento>[_producto(20000)],
        descuentoTotal: const SinDescuento(),
        estado: EstadoDeFactura.pagada,
        pagos: <Pago>[_efectivo(20000)],
      );
      for (final Factura vista in <Factura>[_factura(estado: EstadoDeFactura.emitida), otra]) {
        await e.rechaza(
          e.corregir(
            _borrador(total: 15000, pagado: 15000),
            aLaVista: VersionDeFactura.de(vista, null),
            confirmacion: _acepto(20000, 15000),
          ),
          isA<FacturaQueCambio>(),
        );
      }
    });

    test('si nada cambió, guarda: con abonos y ya corregida una vez', () async {
      Factura factura() => _factura(pagado: 0, clienteId: 'c-1', corregidaEn: antes);
      final _Escenario e = _Escenario(
        factura: factura(),
        cuenta: _cuenta(fiado: 20000, abonado: 8000),
        saldos: <String, int>{'c-1': 12000},
      );

      await e.corregir(
        _borrador(total: 25000, pagado: 0, fiada: true, clienteId: 'c-1'),
        aLaVista: VersionDeFactura.de(factura(), _cuenta(fiado: 20000, abonado: 8000)),
        confirmacion: _acepto(20000, 25000),
      );
      expect(e.correcciones.corregida, isNotNull);
    });
  });

  group('la deuda previa', () {
    /// Fiada por 20 000 a `c-1`, que además debe 6 000 de otra venta.
    _Escenario conOtraDeuda({int abonado = 0}) => _Escenario(
          factura: _factura(pagado: 0, clienteId: 'c-1'),
          cuenta: _cuenta(fiado: 20000, abonado: abonado),
          saldos: <String, int>{'c-1': 26000 - abonado, 'c-2': 9000},
        );
    BorradorDeFactura fiada(int total, {String clienteId = 'c-1'}) =>
        _borrador(total: total, pagado: 0, fiada: true, clienteId: clienteId);

    test('si la deuda sube, avisa lo que debe sin contar esta factura', () async {
      for (final int abonado in <int>[0, 8000]) {
        final _Escenario e = conOtraDeuda(abonado: abonado);
        await e.rechaza(
          e.corregir(fiada(25000), confirmacion: _acepto(20000, 25000)),
          isA<FiadoConDeudaPrevia>()
              .having((FiadoConDeudaPrevia f) => f.saldoPrevio, 'lo de la otra', Colones.de(6000)),
        );
        await e.corregir(
          fiada(25000),
          confirmacion: _acepto(20000, 25000),
          fiado: ConfirmacionDeFiado(Colones.de(6000)),
        );
        expect(e.correcciones.corregida, isNotNull);
      }
    });

    test('si solo debía esta factura, subirla no avisa nada', () async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000),
        saldos: <String, int>{'c-1': 20000},
      );
      await e.corregir(fiada(25000), confirmacion: _acepto(20000, 25000));
      expect(e.correcciones.corregida, isNotNull);
    });

    test('si la deuda baja o queda igual, no avisa aunque deba otra', () async {
      for (final (int total, int pagado) in <(int, int)>[(15000, 0), (25000, 5000)]) {
        final _Escenario e = conOtraDeuda();
        await e.corregir(
          _borrador(total: total, pagado: pagado, fiada: true, clienteId: 'c-1'),
          confirmacion: _acepto(20000, total),
        );
        expect(e.correcciones.corregida, isNotNull);
        expect(_Escenario.diario, isNot(contains('leer la deuda previa')));
      }
    });

    test('al pasarla a otro cliente avisa todo lo que ése debe, aunque la deuda baje', () async {
      final _Escenario e = conOtraDeuda();
      await e.rechaza(
        e.corregir(fiada(15000, clienteId: 'c-2'), confirmacion: _acepto(20000, 15000)),
        isA<FiadoConDeudaPrevia>()
            .having((FiadoConDeudaPrevia f) => f.saldoPrevio, 'lo de c-2', Colones.de(9000)),
      );
    });

    test('al volver a fiar una que se había dejado de contado, también avisa', () async {
      final _Escenario e = _Escenario(
        factura: _factura(clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 0),
        saldos: <String, int>{'c-1': 6000},
      );
      await e.rechaza(
        e.corregir(fiada(20000), confirmacion: _acepto(20000, 20000)),
        isA<FiadoConDeudaPrevia>()
            .having((FiadoConDeudaPrevia f) => f.saldoPrevio, 'lo de la otra', Colones.de(6000)),
      );
    });

    test('si entró un abono entre las dos lecturas, no se calcula sobre eso', () async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000),
        saldos: <String, int>{'c-1': 12000},
      );
      await e.rechaza(
        e.corregir(fiada(25000), confirmacion: _acepto(20000, 25000)),
        isA<CuentaQueCambio>(),
      );
    });
  });
}
