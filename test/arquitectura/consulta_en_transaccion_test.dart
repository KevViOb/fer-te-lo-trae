import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/confirmacion_de_fiado.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/documento_emitido.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/emisor_comprobante.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 8, 24, 15, 0);

/// Lleva la cuenta de si hay una transacción abierta, que es lo que la conexión real sabe.
class _Conexion {
  bool transaccionAbierta = false;
}

/// Abre y cierra la transacción, marcándolo en la conexión compartida.
class _MotorQueSerializa implements MotorTransaccional {
  _MotorQueSerializa(this._conexion);

  final _Conexion _conexion;

  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) async {
    _conexion.transaccionAbierta = true;
    try {
      return await trabajo('contexto-de-prueba');
    } finally {
      _conexion.transaccionAbierta = false;
    }
  }
}

/// El doble que reproduce la trampa.
class _SecuenciaQueSeCuelga implements SecuenciaDeDocumentos {
  _SecuenciaQueSeCuelga(this._conexion);

  final _Conexion _conexion;

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {}

  @override
  Future<EstadoDeTramo> estado(SerieDeNumeracion serie, {UnidadDeTrabajo? uow}) {
    if (_conexion.transaccionAbierta && uow == null) {
      return Completer<EstadoDeTramo>().future;
    }
    return Future<EstadoDeTramo>.value(const PorAgotarse(87));
  }

  @override
  Future<ResultadoDeNumeracion> siguiente(
    SerieDeNumeracion serie,
    UnidadDeTrabajo uow,
  ) async =>
      const NumeroAsignado(
        numero: NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
        estado: PorAgotarse(87),
      );

  @override
  Future<void> adelantarHasta(SerieDeNumeracion serie, int numero, UnidadDeTrabajo uow) async {}
}

class _RepositorioEnMemoria implements RepositorioDocumentos {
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

  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca facturas como pagadas');

  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula facturas');

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista facturas');

  final List<Factura> guardadas = <Factura>[];

  @override
  Future<void> guardar(Documento factura, UnidadDeTrabajo uow) async =>
      guardadas.add(factura as Factura);

  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');

  @override
  Future<Cotizacion?> cotizacionPorId(String id) =>
      throw UnimplementedError('este doble no lee cotizaciones');

  @override
  Future<Factura?> porId(String id) async => null;

  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) =>
      throw UnimplementedError('este doble no busca la factura de una cotizacion');

  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) =>
      throw UnimplementedError('este doble no cuenta conversiones');

  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca cotizaciones convertidas');
}

/// Los clientes de este equipo, para que el papel resuelva el suyo.
class _Clientes implements RepositorioClientes {
  _Clientes([Iterable<Cliente> conocidos = const <Cliente>[], this._conexion])
      : _porId = <String, Cliente>{
          for (final Cliente cliente in conocidos) cliente.id: cliente,
        };

  final Map<String, Cliente> _porId;
  final _Conexion? _conexion;

  @override
  Future<Cliente?> porId(String id) {
    if (_conexion?.transaccionAbierta ?? false) {
      return Completer<Cliente?>().future;
    }
    return Future<Cliente?>.value(_porId[id]);
  }

  @override
  Future<void> guardar(Cliente cliente, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no da de alta clientes');

  @override
  Future<void> actualizarDatos(Cliente cliente,
          {required Cliente leido, required UnidadDeTrabajo uow}) =>
      throw UnimplementedError('este doble no edita clientes');

  @override
  Future<List<Cliente>> buscar(String texto) =>
      throw UnimplementedError('este doble no busca clientes');
}

class _PdfNulo implements GeneradorPDF {
  @override
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) async => Uint8List(0);
}

class _EmisorNulo implements EmisorComprobante {
  @override
  Future<void> darPorEmitida(Factura factura) async {}
}

Future<PermisoSimple> _permiso() async {
  final ControlDeAcceso control = ControlDeAcceso(
    repositorioUsuarios: RepositorioUsuariosEnMemoria(),
    segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
    bitacora: BitacoraEnMemoria(),
    reloj: RelojFijo(_ahora),
    identificadores: GeneradorEnSecuencia(),
    autenticacion: Autenticacion(DerivadorFalso()),
  );
  final Permiso permiso = await control.autorizar(
    const Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario),
    Accion.emitirFacturaYCotizacion,
  );
  return permiso as PermisoSimple;
}

/// Cobra el total exacto.
BorradorDeFactura _cobrado(BorradorDeFactura borrador) => borrador
  ..agregarPago(
    PagoElectronico(
      id: 'p-1',
      monto: borrador.total,
      fechaHora: DateTime.utc(2026, 8, 31, 15, 30),
      canal: CanalElectronico.sinpe,
    ),
  );

BorradorDeFactura _borrador() => BorradorDeFactura()
  ..agregar(
    LineaProducto(
      id: 'l-1',
      orden: 0,
      descripcion: 'Tenis',
      cantidad: 1,
      precioUnitario: Colones.de(30000),
      descuento: const SinDescuento(),
    ),
  );

void main() {
  group('emitir no consulta el estado del tramo adentro de su transacción', () {
    test(
      'la emisión termina: no hay ninguna lectura que espere a su propia transacción',
      () async {
        final _Conexion conexion = _Conexion();
        final EmitirFactura caso = EmitirFactura(
          documentos: _RepositorioEnMemoria(),
          cuentas: _CuentasEnMemoria(),
          secuencias: _SecuenciaQueSeCuelga(conexion),
          ejecutor: EjecutorDeTransacciones(_MotorQueSerializa(conexion)),
          pdf: _PdfNulo(),
          clientes: _Clientes(),
          emisor: _EmisorNulo(),
          reloj: RelojFijo(_ahora),
          identificadores: GeneradorEnSecuencia(),
        );

        final DocumentoEmitido emitida = await caso.ejecutar(
          permiso: await _permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'd-computadora',
          borrador: _cobrado(_borrador()),
        );

        expect(emitida.documento.numero.presentado, 'F-8001');

        expect(emitida.convieneAvisar, isTrue);
      },

      timeout: const Timeout(Duration(seconds: 10)),
    );

    test(
      'el doble sí se cuelga si se lo consulta adentro sin unidad de trabajo',
      () async {
        final _Conexion conexion = _Conexion();
        final _SecuenciaQueSeCuelga secuencia = _SecuenciaQueSeCuelga(conexion);
        final EjecutorDeTransacciones ejecutor =
            EjecutorDeTransacciones(_MotorQueSerializa(conexion));

        bool completo = false;

        await ejecutor.en((UnidadDeTrabajo uow) async {
          unawaited(
            secuencia.estado(SerieDeNumeracion.facturas).then((_) => completo = true),
          );
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });

        expect(
          completo,
          isFalse,
          reason: 'El doble tiene que reproducir la trampa. Si esta consulta se completa, la '
              'prueba de arriba deja de custodiar nada: pasaría aunque alguien agregara una '
              'consulta adentro de la transacción.',
        );
      },
      timeout: const Timeout(Duration(seconds: 10)),
    );

    test('con unidad de trabajo la lectura sí responde adentro', () async {
      final _Conexion conexion = _Conexion();
      final _SecuenciaQueSeCuelga secuencia = _SecuenciaQueSeCuelga(conexion);
      final EjecutorDeTransacciones ejecutor =
          EjecutorDeTransacciones(_MotorQueSerializa(conexion));

      final EstadoDeTramo estado = await ejecutor.en(
        (UnidadDeTrabajo uow) => secuencia.estado(SerieDeNumeracion.facturas, uow: uow),
      );

      expect(estado, isA<PorAgotarse>());
    });

    test('fuera de transacción la consulta responde sin unidad de trabajo', () async {
      final _Conexion conexion = _Conexion();
      final _SecuenciaQueSeCuelga secuencia = _SecuenciaQueSeCuelga(conexion);

      expect(
        await secuencia.estado(SerieDeNumeracion.facturas),
        isA<PorAgotarse>(),
      );
    });
  });

  group('fiar no consulta el saldo adentro de su transacción', () {
    test(
      'la emisión de una venta fiada termina, con el doble tendiendo la trampa',
      () async {
        final _Conexion conexion = _Conexion();
        final _CuentasEnMemoria cuentas = _CuentasEnMemoria(conexion);
        final EmitirFactura caso = EmitirFactura(
          documentos: _RepositorioEnMemoria(),
          cuentas: cuentas,
          secuencias: _SecuenciaQueSeCuelga(conexion),
          ejecutor: EjecutorDeTransacciones(_MotorQueSerializa(conexion)),
          pdf: _PdfNulo(),

          clientes: _Clientes(
            <Cliente>[
              Cliente(
                id: 'id-cliente',
                codigo: const CodigoCliente(1),
                nombre: 'Ana Pérez',
                creadoEn: _ahora,
              ),
            ],
            conexion,
          ),
          emisor: _EmisorNulo(),
          reloj: RelojFijo(_ahora),
          identificadores: GeneradorEnSecuencia(),
        );

        final BorradorDeFactura borrador = _borrador()
          ..clienteId = 'id-cliente'
          ..marcarFiada(fiada: true);

        final DocumentoEmitido emitida = await caso.ejecutar(
          permiso: await _permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'd-computadora',
          borrador: borrador,
          permisoDeFiado: await _permisoDeFiado(),

          confirmacionDeFiado: ConfirmacionDeFiado(Colones.de(45000)),
        );

        expect(emitida.documento.numero.presentado, 'F-8001');
        expect(cuentas.abiertas, hasLength(1));
      },
      timeout: const Timeout(Duration(seconds: 10)),
    );

    test(
      'el doble sí se cuelga si le piden el saldo adentro de la transacción',
      () async {
        final _Conexion conexion = _Conexion();
        final _CuentasEnMemoria cuentas = _CuentasEnMemoria(conexion);
        final EjecutorDeTransacciones ejecutor =
            EjecutorDeTransacciones(_MotorQueSerializa(conexion));

        bool completo = false;

        await ejecutor.en((UnidadDeTrabajo uow) async {
          unawaited(cuentas.saldoDe('id-cliente').then((_) => completo = true));
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });

        expect(
          completo,
          isFalse,
          reason: 'El doble tiene que reproducir la trampa que SQLite tiende de verdad. Si esta '
              'consulta se completa, la prueba de arriba pasaría aunque alguien moviera la R4 '
              'adentro de la transacción.',
        );
      },
      timeout: const Timeout(Duration(seconds: 10)),
    );

    test(
      'el doble sí se cuelga si le piden el cliente adentro de la transacción',
      () async {
        final _Conexion conexion = _Conexion();
        final _Clientes clientes = _Clientes(const <Cliente>[], conexion);
        final EjecutorDeTransacciones ejecutor =
            EjecutorDeTransacciones(_MotorQueSerializa(conexion));

        bool completo = false;

        await ejecutor.en((UnidadDeTrabajo uow) async {
          unawaited(clientes.porId('id-cliente').then((_) => completo = true));
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });

        expect(
          completo,
          isFalse,
          reason: 'El doble tiene que reproducir la trampa que SQLite tiende de verdad. Si esta '
              'lectura se completa, la prueba de la venta fiada pasaría aunque alguien moviera el '
              'papel adentro de la transacción.',
        );
      },
      timeout: const Timeout(Duration(seconds: 10)),
    );
  });
}

Future<PermisoSimple> _permisoDeFiado() async {
  final ControlDeAcceso control = ControlDeAcceso(
    repositorioUsuarios: RepositorioUsuariosEnMemoria(),
    segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
    bitacora: BitacoraEnMemoria(),
    reloj: RelojFijo(_ahora),
    identificadores: GeneradorEnSecuencia(),
    autenticacion: Autenticacion(DerivadorFalso()),
  );
  final Permiso permiso = await control.autorizar(
    const Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario),
    Accion.registrarVentaFiada,
  );
  return permiso as PermisoSimple;
}

/// El doble de las cuentas por cobrar.
class _CuentasEnMemoria implements RepositorioCuentasPorCobrar {
  @override
  Future<List<Abono>> abonosDe(String documentoId) async =>
      const <Abono>[];

  @override
  Future<List<CuentaDeLaDeuda>> deudaDe(String clienteId) =>
      throw UnimplementedError('este doble no detalla la deuda de un cliente');

  @override
  Future<List<DeudaDeCliente>> quienesDeben() =>
      throw UnimplementedError('este doble no lista deudores');

  @override
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId) =>
      throw UnimplementedError('este doble no busca cuentas por factura');

  @override
  Future<void> registrarAbono(Abono abono, CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no registra abonos');
  _CuentasEnMemoria([this._conexion]);

  final _Conexion? _conexion;
  final List<CuentaPorCobrar> abiertas = <CuentaPorCobrar>[];

  @override
  Future<void> anular(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula cuentas');

  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async {
    abiertas.add(cuenta);
  }

  @override
  Future<Colones> saldoDe(String clienteId) {
    if (_conexion?.transaccionAbierta ?? false) {
      return Completer<Colones>().future;
    }
    return Future<Colones>.value(Colones.de(45000));
  }
}
