import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/adaptadores/entrada/tarjeta_de_fila.dart';
import 'package:fertelotrae/adaptadores/entrada/fila_de_factura.dart';
import 'package:fertelotrae/adaptadores/entrada/dialogo_de_motivo.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_facturas.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/anular_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_abono.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_facturas.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/compartidor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/adaptadores/salida/comprobante/emisor_interno.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/dobles_de_respaldos.dart' show GuardadorFalso;
import 'aplicacion_armada.dart' show letrasDeVerdad, ventanaChica;
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';

/// Jueves 13 de agosto de 2026.
final DateTime _ahora = DateTime.utc(2026, 8, 13, 10, 0);

const Size _telefono = Size(390, 844);
const Size _escritorio = Size(1280, 800);

/// Alta a propósito, para que el detalle de una fiada se construya entero.
const Size _alta = Size(800, 2000);

const Sesion _rafael =
    Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);
const Sesion _soporte =
    Sesion(idUsuario: 'id-soporte', nombre: 'soporte', rol: Rol.soporte);

DiaContable _dia(String texto) => DiaContable.deTexto(texto);

ResumenDeFactura _resumen(
  int numero,
  String dia, {
  String? cliente,
  int total = 30000,
  EstadoDeFactura estado = EstadoDeFactura.pagada,
}) =>
    ResumenDeFactura(
      id: 'f$numero',
      numero: NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: numero),
      fechaHora: _ahora,
      diaContable: _dia(dia),
      cliente: cliente,
      estado: estado,
      total: Colones.de(total),
    );

/// La misma factura, pero fiada.
Factura _facturaFiada({String clienteId = 'c-ana'}) => Factura(
      id: 'f1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
      fechaHora: _ahora,
      diaContable: _dia('2026-09-04'),
      clienteId: clienteId,
      usuarioId: 'id-rafael',
      dispositivoId: 'd-computadora',
      lineas: _factura().lineas,
      descuentoTotal: const SinDescuento(),
      estado: EstadoDeFactura.fiada,
      pagos: const <Pago>[],
    );

Factura _factura({bool conPagos = false, bool conDescuentos = false, String? clienteId}) =>
    Factura(
      id: 'f1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
      fechaHora: _ahora,
      clienteId: clienteId,
      usuarioId: 'id-rafael',
      dispositivoId: 'd-1',
      lineas: <LineaDocumento>[
        LineaProducto(
          id: 'l-1',
          orden: 1,
          descripcion: 'Tenis rojos',
          cantidad: 1,
          precioUnitario: Colones.de(30000),
          descuento: conDescuentos ? DescuentoPorcentaje(10) : const SinDescuento(),
        ),
      ],
      descuentoTotal:
          conDescuentos ? DescuentoMonto(2000) : const SinDescuento(),
      diaContable: _dia('2026-08-13'),
      estado: EstadoDeFactura.pagada,
      pagos: conPagos
          ? <Pago>[
              PagoEfectivo(
                id: 'p-1',
                monto: Colones.de(30000),
                fechaHora: _ahora,
                efectivoEntregado: Colones.de(35000),
              ),
            ]
          : const <Pago>[],
    );

/// La misma factura con su anulación.
Factura _comoAnulada(Factura f, Anulacion anulacion) => Factura(
      id: f.id,
      numero: f.numero,
      fechaHora: f.fechaHora,
      diaContable: f.diaContable,
      clienteId: f.clienteId,
      usuarioId: f.usuarioId,
      dispositivoId: f.dispositivoId,
      lineas: f.lineas,
      descuentoTotal: f.descuentoTotal,
      estado: EstadoDeFactura.anulada,
      pagos: f.pagos,
      cotizacionOrigenId: f.cotizacionOrigenId,
      anulacion: anulacion,
    );

/// La factura de [_factura], ya anulada.
Factura _facturaAnulada() => _comoAnulada(
      _factura(),
      Anulacion(
        id: 'an-1',
        facturaId: 'f1',
        usuarioId: 'id-rafael',
        motivo: MotivoDeAnulacion('Se registró dos veces'),
        fechaHora: _ahora,
        montoPorDevolver: null,
      ),
    );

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

  /// Este doble SÍ marca, y por eso está escrito acá y no en el ayudante genérico.
  final List<String> marcadasPagadas = <String>[];

  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) async {
    marcadasPagadas.add(facturaId);
  }

  /// Este doble SÍ anula, y deja la base como quedaría.
  final List<Anulacion> anuladas = <Anulacion>[];

  bool fallaAlAnular = false;

  /// Retiene la anulación hasta completarlo, para ver la pantalla mientras anula.
  Completer<void>? pausaAlAnular;

  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) async {
    await pausaAlAnular?.future;
    if (fallaAlAnular) {
      throw StateError('la base no respondió');
    }
    anuladas.add(anulacion);
    final Factura? actual = detalle;
    if (actual == null) {
      return;
    }
    detalle = _comoAnulada(actual, anulacion);
    filas = <ResumenDeFactura>[
      for (final ResumenDeFactura r in filas)
        r.numero == actual.numero
            ? ResumenDeFactura(
                id: r.id,
                numero: r.numero,
                fechaHora: r.fechaHora,
                diaContable: r.diaContable,
                cliente: r.cliente,
                estado: EstadoDeFactura.anulada,
                total: r.total,
              )
            : r,
    ];
  }

  _Documentos(this.filas, {this.falla = false});

  List<ResumenDeFactura> filas;
  final bool falla;

  Periodo? pedido;
  Factura? detalle = _factura();

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) async {
    pedido = periodo;
    if (falla) {
      throw StateError('la base no respondió');
    }
    return filas;
  }

  /// Para el caso en que el detalle falle y no el listado.
  bool fallaElDetalle = false;

  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');

  @override
  Future<Cotizacion?> cotizacionPorId(String id) =>
      throw UnimplementedError('este doble no lee cotizaciones');

  /// Para una relectura que no encuentra la factura.
  bool sinDetalle = false;

  /// Cuántas lecturas del detalle contestan antes de empezar a fallar.
  int? lecturasQueContestan;

  @override
  Future<Factura?> porId(String id) async {
    final int? quedan = lecturasQueContestan;
    if (quedan != null) {
      lecturasQueContestan = quedan - 1;
    }
    if (fallaElDetalle || (quedan != null && quedan <= 0)) {
      throw StateError('la base no respondió');
    }
    return sinDetalle ? null : detalle;
  }

  @override
  Future<void> guardar(Documento factura, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no guarda');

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

/// El doble de las cuentas por cobrar.
class _Cuentas implements RepositorioCuentasPorCobrar {
  @override
  Future<List<Abono>> abonosDe(String documentoId) async => abonos;

  @override
  Future<List<CuentaDeLaDeuda>> deudaDe(String clienteId) =>
      throw UnimplementedError('este doble no detalla la deuda de un cliente');

  @override
  Future<List<DeudaDeCliente>> quienesDeben() =>
      throw UnimplementedError('este doble no lista deudores');
  final Map<String, CuentaPorCobrar> porFactura = <String, CuentaPorCobrar>{};
  final List<Abono> abonos = <Abono>[];

  /// Cuántas veces se leyó la cuenta de una factura.
  int lecturas = 0;

  bool fallaAlLeer = false;

  void deber({
    required String facturaId,
    required int monto,
    int abonado = 0,
    String clienteId = 'c-ana',
  }) {
    final CuentaPorCobrar abierta = CuentaPorCobrar(
      id: 'cxc-$facturaId',
      documentoId: facturaId,
      clienteId: clienteId,
      montoOriginal: Colones.de(monto),
    );

    porFactura[facturaId] = abonado == 0
        ? abierta
        : CuentaPorCobrar.rehidratada(
            id: abierta.id,
            documentoId: facturaId,
            clienteId: clienteId,
            montoOriginal: Colones.de(monto),
            saldo: Colones.de(monto - abonado),

            estado: abonado == monto ? EstadoDeCuenta.saldada : EstadoDeCuenta.abierta,
          );
  }

  @override
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId) async {
    lecturas++;
    if (fallaAlLeer) {
      throw StateError('la base no respondió');
    }
    return porFactura[documentoId];
  }

  /// Retiene el abono hasta completarlo, para ver la pantalla mientras abona.
  Completer<void>? pausaAlAbonar;

  @override
  Future<void> registrarAbono(Abono abono, CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async {
    await pausaAlAbonar?.future;
    final CuentaPorCobrar? guardada = porFactura[cuenta.documentoId];
    if (guardada == null ||
        guardada.estado != EstadoDeCuenta.abierta ||
        guardada.clienteId != cuenta.clienteId ||
        guardada.saldo != cuenta.saldo + abono.monto) {
      throw CuentaQueCambio(cuenta.id);
    }
    abonos.add(abono);
    porFactura[cuenta.documentoId] = cuenta;
  }

  @override
  Future<void> anular(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async {
    final CuentaPorCobrar? guardada = porFactura[cuenta.documentoId];
    if (guardada == null ||
        guardada.id != cuenta.id ||
        guardada.saldo != cuenta.saldo ||
        guardada.estado == EstadoDeCuenta.anulada) {
      throw CuentaQueCambio(cuenta.id);
    }
    porFactura[cuenta.documentoId] = guardada.anular();
  }

  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no abre cuentas');

  @override
  Future<Colones> saldoDe(String clienteId) =>
      throw UnimplementedError('este doble no consolida por cliente');
}

/// Ejecuta el trabajo sin base.
class _MotorDirecto implements MotorTransaccional {
  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) => trabajo('sin base');
}

/// Los clientes de este equipo, para que el papel resuelva el suyo.
class _Clientes implements RepositorioClientes {
  _Clientes([Iterable<Cliente> conocidos = const <Cliente>[]])
      : _porId = <String, Cliente>{
          for (final Cliente cliente in conocidos) cliente.id: cliente,
        };

  final Map<String, Cliente> _porId;

  @override
  Future<Cliente?> porId(String id) async => _porId[id];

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

class _PdfFalso implements GeneradorPDF {
  _PdfFalso({this.falla = false});

  final bool falla;
  int veces = 0;

  /// Con qué documento se pidió el papel.
  Documento? ultimo;

  @override
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) async {
    veces++;
    ultimo = documento;
    if (falla) {
      throw StateError('la tipografía no cargó');
    }
    return Uint8List.fromList(<int>[37, 80, 68, 70]);
  }
}

class _CompartidorFalso implements CompartidorDeArchivo {
  _CompartidorFalso({this.falla = false});

  final bool falla;
  String? nombre;

  @override
  Future<bool> compartirPdf(Uint8List bytes, String nombreArchivo) async {
    if (falla) {
      throw StateError('el selector del sistema no abrió');
    }
    nombre = nombreArchivo;
    return true;
  }
}

/// Fija la superficie con `view.physicalSize` y no con `binding.setSurfaceSize`.
Future<void> _conTamano(WidgetTester t, Size tamano) async {
  t.view.physicalSize = tamano;
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

const String _contrasena = 'la-del-propietario';

/// El propietario con su credencial, para el camino por contraseña.
Future<Usuario> _propietario() async {
  const List<int> sal = <int>[7, 7, 7, 7];
  final List<int> hash = await DerivadorFalso().derivar(
    contrasena: _contrasena,
    sal: sal,
    parametros: PoliticaContrasena.vigentes,
  );
  return Usuario(
    id: 'id-rafael',
    nombre: 'rafael',
    rol: Rol.propietario,
    credencial: Credencial(
      parametros: PoliticaContrasena.vigentes,
      sal: sal,
      hash: hash,
    ),
  );
}

Widget _pantalla({
  required Sesion sesion,
  required _Documentos documentos,
  GeneradorPDF? pdf,
  CompartidorDeArchivo? compartidor,
  GuardadorFalso? guardador,
  Iterable<Cliente> clientes = const <Cliente>[],
  DateTime? ahora,
  _Cuentas? cuentas,
  SegundoFactorFalso? segundoFactor,
  List<Usuario> usuarios = const <Usuario>[],
  BitacoraEnMemoria? bitacora,
}) {
  final _Cuentas lasCuentas = cuentas ?? _Cuentas();
  return MaterialApp(
    home: PantallaDeFacturas(
      sesion: sesion,
      controlDeAcceso: ControlDeAcceso(
        repositorioUsuarios: RepositorioUsuariosEnMemoria(usuarios),
        segundoFactor: segundoFactor ?? SegundoFactorFalso(ResultadoSegundoFactor.concedido),
        bitacora: bitacora ?? BitacoraEnMemoria(),
        reloj: RelojFijo(ahora ?? _ahora),
        identificadores: GeneradorEnSecuencia(),
        autenticacion: Autenticacion(DerivadorFalso()),
      ),
      consultar: ConsultarFacturas(
        repositorio: documentos,
        pdf: pdf ?? _PdfFalso(),
        clientes: _Clientes(clientes),
        cuentas: lasCuentas,
        reloj: RelojFijo(ahora ?? _ahora),
        compartidor: compartidor ?? _CompartidorFalso(),
        guardador: guardador ?? GuardadorFalso(<String>[]),
      ),
      reloj: RelojFijo(ahora ?? _ahora),
      registrarAbono: RegistrarAbono(
        cuentas: lasCuentas,
        documentos: documentos,
        ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
        reloj: RelojFijo(ahora ?? _ahora),
      ),
      anularFactura: AnularFactura(
        documentos: documentos,
        cuentas: lasCuentas,
        bitacora: BitacoraEnMemoria(),
        ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
        reloj: RelojFijo(ahora ?? _ahora),
        identificadores: GeneradorEnSecuencia(),
      ),

      corregir: (_) async => null,
      cuentas: lasCuentas,
      identificadores: GeneradorEnSecuencia(),
    ),
  );
}

/// Guarda lo que se emite y lo lista por su día contable, como la base.
class _Guardados extends _Documentos {
  _Guardados() : super(<ResumenDeFactura>[]);

  final List<Factura> guardadas = <Factura>[];

  @override
  Future<void> guardar(Documento factura, UnidadDeTrabajo uow) async =>
      guardadas.add(factura as Factura);

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) async => <ResumenDeFactura>[
        for (final Factura f in guardadas)
          if (f.diaContable.texto.compareTo(periodo.desde.texto) >= 0 &&
              f.diaContable.texto.compareTo(periodo.hasta.texto) <= 0)
            ResumenDeFactura(
              id: f.id,
              numero: f.numero,
              fechaHora: f.fechaHora,
              diaContable: f.diaContable,
              cliente: null,
              estado: f.estado,
              total: f.total,
            ),
      ];
}

class _Secuencia implements SecuenciaDeDocumentos {
  @override
  Future<ResultadoDeNumeracion> siguiente(SerieDeNumeracion serie, UnidadDeTrabajo uow) async =>
      NumeroAsignado(
        numero: NumeroDeDocumento(serie: serie, valor: 8001),
        estado: const Holgado(4998),
      );

  @override
  Object? noSuchMethod(Invocation llamada) =>
      throw UnimplementedError('este doble no hace ${llamada.memberName}');

  @override
  Future<void> adelantarHasta(SerieDeNumeracion serie, int numero, UnidadDeTrabajo uow) async {}
}

/// Una venta de contado por el caso de uso real, que es quien le pone el día contable.
Future<void> _emitir(_Guardados documentos, DateTime momento) async {
  final PermisoSimple permiso = await ControlDeAcceso(
    repositorioUsuarios: RepositorioUsuariosEnMemoria(),
    segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
    bitacora: BitacoraEnMemoria(),
    reloj: RelojFijo(momento),
    identificadores: GeneradorEnSecuencia(),
    autenticacion: Autenticacion(DerivadorFalso()),
  ).autorizar(_rafael, Accion.emitirFacturaYCotizacion) as PermisoSimple;

  await EmitirFactura(
    documentos: documentos,
    cuentas: _Cuentas(),
    secuencias: _Secuencia(),
    ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
    pdf: _PdfFalso(),
    clientes: _Clientes(),
    emisor: const EmisorInterno(),
    reloj: RelojFijo(momento),
    identificadores: GeneradorEnSecuencia(),
  ).ejecutar(
    permiso: permiso,
    idUsuario: _rafael.idUsuario,
    dispositivoId: 'eq-1',
    borrador: BorradorDeFactura()
      ..agregar(LineaProducto(
        id: 'l-1',
        orden: 1,
        descripcion: 'Tenis',
        cantidad: 1,
        precioUnitario: Colones.de(20000),
        descuento: const SinDescuento(),
      ))
      ..agregarPago(PagoEfectivo(
        id: 'p-1',
        monto: Colones.de(20000),
        fechaHora: momento,
        efectivoEntregado: Colones.de(20000),
      )),
  );
}

void main() {
  group('el listado', () {
    testWidgets('abre consultando el día de hoy, sin que nadie toque nada',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(1, '2026-08-13')]);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      expect(documentos.pedido, Periodo.dia(_dia('2026-08-13')));
      expect(find.text('F-0001'), findsOneWidget);
      expect(find.byType(TarjetaDeFila), findsOneWidget);
    });

    testWidgets('cada fila muestra número, día, cliente y total', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-08-13', cliente: 'Ana P.', total: 54000),
      ]);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      expect(find.text('F-8001'), findsOneWidget);
      expect(find.textContaining('13/08/2026'), findsWidgets);
      expect(find.textContaining('Ana P.'), findsOneWidget);
      expect(find.text('₡54 000'), findsOneWidget);
    });

    testWidgets('una venta sin cliente lo dice en vez de dejar el hueco',
        (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: _Documentos(<ResumenDeFactura>[_resumen(1, '2026-08-13')])));
      await t.pumpAndSettle();

      expect(find.textContaining('Sin cliente'), findsOneWidget);
    });
  });

  group('el filtro', () {
    testWidgets('se despliega desde un botón y no está abierto de entrada',
        (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
          sesion: _rafael, documentos: _Documentos(<ResumenDeFactura>[])));
      await t.pumpAndSettle();

      expect(find.text('Buscar'), findsNothing, reason: 'el panel no ocupa la pantalla');

      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();

      expect(find.text('Buscar'), findsOneWidget);
    });

    testWidgets('elegir «Semana» y buscar pide el período de la semana',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[]);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();
      await t.tap(find.text('Semana'));
      await t.pumpAndSettle();
      await t.tap(find.text('Buscar'));
      await t.pumpAndSettle();

      expect(documentos.pedido, Periodo.semana(_dia('2026-08-13')));
      expect(documentos.pedido!.desde, _dia('2026-08-10'));
      expect(documentos.pedido!.hasta, _dia('2026-08-16'));
    });

    testWidgets('las cuatro granularidades llegan al repositorio', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[]);
      await _conTamano(t, _escritorio);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      for (final (String etiqueta, Granularidad esperada) in <(String, Granularidad)>[
        ('Semana', Granularidad.semana),
        ('Mes', Granularidad.mes),
        ('Año', Granularidad.anio),
        ('Día', Granularidad.dia),
      ]) {
        await t.tap(find.text('Filtro'));
        await t.pumpAndSettle();
        await t.tap(find.text(etiqueta));
        await t.pumpAndSettle();
        await t.tap(find.text('Buscar'));
        await t.pumpAndSettle();

        expect(documentos.pedido!.granularidad, esperada);
      }
    });

    testWidgets('cerrar el filtro no vuelve a consultar', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[]);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();
      await t.tap(find.text('Semana'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cerrar'));
      await t.pumpAndSettle();

      expect(documentos.pedido!.granularidad, Granularidad.dia,
          reason: 'cerrar sin buscar deja lo que se estaba viendo');
    });
  });

  group('el período vacío', () {
    testWidgets('el mensaje nombra el período consultado', (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
          sesion: _rafael, documentos: _Documentos(<ResumenDeFactura>[])));
      await t.pumpAndSettle();

      expect(find.textContaining('No hubo ventas'), findsOneWidget);
      expect(find.textContaining('13/08/2026'), findsOneWidget);
    });

    testWidgets('el mensaje de una semana nombra sus dos extremos', (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
          sesion: _rafael, documentos: _Documentos(<ResumenDeFactura>[])));
      await t.pumpAndSettle();

      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();
      await t.tap(find.text('Semana'));
      await t.pumpAndSettle();
      await t.tap(find.text('Buscar'));
      await t.pumpAndSettle();

      expect(find.textContaining('10/08/2026'), findsOneWidget);
      expect(find.textContaining('16/08/2026'), findsOneWidget);
    });
  });

  group('quién puede', () {
    testWidgets('la colaboradora ve el listado', (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
          sesion: _gabriela,
          documentos: _Documentos(<ResumenDeFactura>[_resumen(1, '2026-08-13')])));
      await t.pumpAndSettle();

      expect(find.text('F-0001'), findsOneWidget);
    });

    testWidgets('soporte recibe el rechazo del núcleo, no un botón escondido',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(1, '2026-08-13')]);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _soporte, documentos: documentos));
      await t.pumpAndSettle();

      expect(find.text('F-0001'), findsNothing);
      expect(find.textContaining('rol'), findsOneWidget);
      expect(documentos.pedido, isNull,
          reason: 'El rechazo llega antes de tocar el repositorio: el efecto que se impide '
              'es leer los datos del negocio.');
    });
  });

  group('cuando la consulta falla', () {
    testWidgets('lo dice, en vez de dejar el botón sin respuesta', (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: _Documentos(<ResumenDeFactura>[], falla: true)));
      await t.pumpAndSettle();

      expect(find.textContaining('No se pudieron consultar'), findsOneWidget);
    });
  });

  group('el detalle y el documento', () {
    testWidgets('tocar una fila abre el detalle con sus líneas y su total',
        (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])));
      await t.pumpAndSettle();

      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();

      expect(find.text('Tenis rojos'), findsOneWidget);
      expect(find.text('Total'), findsOneWidget);
      expect(find.text('Compartir el documento'), findsOneWidget);
    });

    testWidgets('pedir el documento lo produce de lo guardado y lo comparte',
        (WidgetTester t) async {
      final _PdfFalso pdf = _PdfFalso();
      final _CompartidorFalso compartidor = _CompartidorFalso();
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
        sesion: _rafael,
        documentos: _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]),
        pdf: pdf,
        compartidor: compartidor,
      ));
      await t.pumpAndSettle();

      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();
      await t.tap(find.text('Compartir el documento'));
      await t.pumpAndSettle();

      expect(pdf.veces, 1, reason: 'no hay archivo que abrir: el papel se produce cada vez');
      expect(compartidor.nombre, 'F-8001.pdf');
    });

    testWidgets('si el papel falla, no dice que la factura no exista', (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
        sesion: _rafael,
        documentos: _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]),
        pdf: _PdfFalso(falla: true),
      ));
      await t.pumpAndSettle();

      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();
      await t.tap(find.text('Compartir el documento'));
      await t.pumpAndSettle();

      expect(find.textContaining('La factura está guardada'), findsOneWidget);
      expect(find.textContaining('no existe'), findsNothing);

      expect(find.textContaining('no está en este equipo'), findsNothing);
    });
  });

  group('el reloj entra por el puerto', () {
    testWidgets('el período por omisión sigue al reloj inyectado', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[]);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
        sesion: _rafael,
        documentos: documentos,
        ahora: DateTime.utc(2026, 3, 4, 8, 0),
      ));
      await t.pumpAndSettle();

      expect(documentos.pedido, Periodo.dia(_dia('2026-03-04')));
    });

    testWidgets('a las 22:30 el listado propone el día siguiente, como el cierre',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[]);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
        sesion: _rafael,
        documentos: documentos,
        ahora: DateTime.utc(2026, 8, 10, 22, 30),
      ));
      await t.pumpAndSettle();

      expect(documentos.pedido, Periodo.dia(_dia('2026-08-11')));
    });

    testWidgets('a las 21:59 todavía abre en hoy', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[]);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
        sesion: _rafael,
        documentos: documentos,
        ahora: DateTime.utc(2026, 8, 10, 21, 59),
      ));
      await t.pumpAndSettle();

      expect(documentos.pedido, Periodo.dia(_dia('2026-08-10')));
    });

    testWidgets('lo emitido a las 22:30 se ve al abrir el listado, sin tocar el filtro',
        (WidgetTester t) async {
      final DateTime noche = DateTime.utc(2026, 8, 10, 22, 30);
      final _Guardados documentos = _Guardados();
      await _emitir(documentos, noche);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, ahora: noche));
      await t.pumpAndSettle();

      expect(find.text('F-8001'), findsOneWidget);
    });
  });

  group('la disposición', () {
    testWidgets('en el teléfono la acción principal queda al alcance del pulgar',
        (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: _Documentos(<ResumenDeFactura>[_resumen(1, '2026-08-13')])));
      await t.pumpAndSettle();

      final double filtro = t.getCenter(find.text('Filtro')).dy;
      expect(filtro, greaterThan(_telefono.height * 0.75),
          reason: 'El requisito no funcional pide usar la aplicación cómodamente con una mano. En un '
              'listado la acción principal es abrir el filtro, y arriba obliga a estirar '
              'el pulgar o a usar la otra mano.');
    });

    testWidgets('el filtro abierto no empuja al listado fuera de la vista',
        (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: _Documentos(<ResumenDeFactura>[_resumen(1, '2026-08-13')])));
      await t.pumpAndSettle();

      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();

      expect(find.text('F-0001'), findsOneWidget);
      expect(t.getTopLeft(find.text('F-0001')).dy, lessThan(_telefono.height),
          reason: 'Es por esto que la decisión manda desplegar el filtro desde un botón en vez '
              'de dejarlo fijo arriba.');
    });

    testWidgets('en escritorio es el mismo widget, no una implementación aparte',
        (WidgetTester t) async {
      await _conTamano(t, _escritorio);
      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: _Documentos(<ResumenDeFactura>[_resumen(1, '2026-08-13')])));
      await t.pumpAndSettle();

      expect(find.byType(PantallaDeFacturas), findsOneWidget);
      expect(find.text('F-0001'), findsOneWidget);
    });
  });

  group('lo que la cobertura destapó', () {
    testWidgets('elegir otra fecha en el calendario cambia el período consultado',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[]);
      await _conTamano(t, _escritorio);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();

      await t.tap(find.text('13/08/2026'));
      await t.pumpAndSettle();

      await t.tap(find.text('20'));
      await t.pumpAndSettle();
      await t.tap(find.text('Aceptar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Buscar'));
      await t.pumpAndSettle();

      expect(documentos.pedido, Periodo.dia(_dia('2026-08-20')),
          reason: 'Sin esta prueba, elegir una fecha era el único camino de la pantalla que '
              'nadie recorría — y es el que Rafael usa para mirar hacia atrás.');
    });

    testWidgets('una factura que ya no está lo dice en vez de abrir un detalle vacío',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])..detalle = null;
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();

      expect(find.textContaining('ya no está disponible'), findsOneWidget);
    });

    testWidgets('el detalle muestra los pagos y el vuelto cuando los hay',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])
            ..detalle = _factura(conPagos: true);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();

      expect(find.text('Efectivo'), findsOneWidget);
      expect(find.text('Vuelto'), findsOneWidget);

      expect(find.text('₡5 000'), findsOneWidget);
    });
  });

  group('el detalle cuadra a la vista', () {
    testWidgets('una línea con descuento muestra la rebaja entre el precio y el importe',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])
            ..detalle = _factura(conDescuentos: true);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();

      expect(find.textContaining('₡30 000'), findsWidgets, reason: 'el precio unitario');
      expect(find.textContaining('₡3 000'), findsWidgets, reason: 'la rebaja de la línea');
      expect(find.textContaining('₡27 000'), findsWidgets, reason: 'el importe neto');
    });

    testWidgets('el descuento sobre el total aparece con su signo', (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])
            ..detalle = _factura(conDescuentos: true);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();

      expect(find.textContaining('−₡2 000'), findsOneWidget);
      expect(find.textContaining('₡25 000'), findsWidgets, reason: '27 000 − 2 000');
    });

    testWidgets('los montos se leen y el total es el más grande', (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])
            ..detalle = _factura(conDescuentos: true);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();
      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();

      double letra(Finder f) => t
          .widget<RichText>(find.descendant(of: f, matching: find.byType(RichText)))
          .text
          .style!
          .fontSize!;
      final double linea = letra(find.text('₡27 000').first);
      expect(linea, greaterThanOrEqualTo(16));
      expect(letra(find.byKey(const Key('total-de-la-factura'))), greaterThan(linea + 4));
    });

    testWidgets('una factura sin descuentos no muestra una columna vacía',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();

      expect(find.textContaining('Descuento'), findsNothing,
          reason: 'La columna existe porque alguna línea la necesita; sin ninguna, no '
              'tiene por qué ensuciar el detalle. Es la misma decisión del papel.');
    });
  });

  group('la fila muestra las dos fechas', () {
    testWidgets('la hora de emisión y el día contable, los dos', (WidgetTester t) async {
      final DateTime emision = DateTime(2026, 8, 10, 22, 30);
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        ResumenDeFactura(
          id: 'f1',
          numero:
              const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
          fechaHora: emision.toUtc(),
          diaContable: _dia('2026-08-11'),
          cliente: null,
          estado: EstadoDeFactura.pagada,
          total: Colones.de(30000),
        ),
      ]);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      expect(find.textContaining('10/08/2026'), findsOneWidget,
          reason: 'la fecha de emisión, en hora local como el papel');
      expect(find.textContaining('22:30'), findsOneWidget);
      expect(find.textContaining('11/08/2026'), findsOneWidget,
          reason: 'el día contable, que es por el que se filtró');
    });
  });

  group('cuando algo falla después de tocar', () {
    testWidgets('si el detalle no se puede leer, lo dice', (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])
            ..fallaElDetalle = true;
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();

      expect(find.textContaining('No se pudo abrir la factura'), findsOneWidget,
          reason: 'Sin esta rama, tocar la fila no hacía nada.');
    });

    testWidgets('en la computadora, si el visor no abre, no habla de compartir',
        (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
        sesion: _rafael,
        documentos: _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]),
        compartidor: _CompartidorFalso(falla: true),
      ));
      await t.pumpAndSettle();
      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();
      await t.tap(find.text('Ver el documento'));
      await t.pumpAndSettle();

      expect(find.text('El documento se produjo, pero no se pudo abrir.'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('si el documento se produce y no se puede compartir, lo distingue',
        (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
        sesion: _rafael,
        documentos: _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]),
        compartidor: _CompartidorFalso(falla: true),
      ));
      await t.pumpAndSettle();

      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();
      await t.tap(find.text('Compartir el documento'));
      await t.pumpAndSettle();

      expect(find.textContaining('se produjo, pero no se pudo compartir'), findsOneWidget);
      expect(find.textContaining('La factura está guardada'), findsNothing);
    });

    testWidgets('si el cliente de la factura no está en este equipo, dice que se sincronice',
        (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
        sesion: _rafael,
        documentos: _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])
          ..detalle = _factura(clienteId: 'c-que-no-esta'),
      ));
      await t.pumpAndSettle();

      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();
      await t.tap(find.text('Compartir el documento'));
      await t.pumpAndSettle();

      expect(find.textContaining('no está en este equipo'), findsOneWidget);
      expect(find.textContaining('Sincronice con el equipo donde se registró'), findsOneWidget);
      expect(
        find.textContaining('puede intentarlo de nuevo'),
        findsNothing,
        reason: 'Reintentar vuelve a fallar hasta que el cliente llegue a este equipo.',
      );
    });
  });

  group('el abono sobre una factura fiada', () {
    /// Abre el detalle tocando la fila del listado.
    Future<void> abrirDetalle(WidgetTester t) async {
      await _conTamano(t, _alta);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('factura-f8001')));
      await t.pumpAndSettle();
    }

    /// Cierra la pantalla del abono registrado, y vuelve al detalle.
    Future<void> terminar(WidgetTester t) async {
      await t.tap(find.byKey(const Key('terminar-abono')));
      await t.pumpAndSettle();
    }

    testWidgets('el listado marca las fiadas, y solo ésas', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
        _resumen(8002, '2026-09-04'),
      ]);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('fiada-f8001')), findsOneWidget);
      expect(
        find.byKey(const Key('fiada-f8002')),
        findsNothing,
        reason: 'Una factura cobrada no lleva marca. Afirmar la ausencia es lo que hace que la '
            'prueba diga algo: sin este renglón, marcarlas todas también pasaría.',
      );
    });

    testWidgets('el detalle de una fiada muestra el saldo', (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
      ])..detalle = _facturaFiada();

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);

      expect(find.byKey(const Key('saldo-de-la-factura')), findsOneWidget);
      expect(find.textContaining('45 000'), findsWidgets);
      expect(find.byKey(const Key('registrar-abono')), findsOneWidget);
    });

    testWidgets('una factura pagada NO ofrece abonar', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04'),
      ]);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();
      await abrirDetalle(t);

      expect(find.byKey(const Key('saldo-de-la-factura')), findsNothing);
      expect(find.byKey(const Key('registrar-abono')), findsNothing);
    });

    testWidgets('registrar un abono baja el saldo en pantalla', (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
      ])..detalle = _facturaFiada();

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);

      await t.enterText(find.byKey(const Key('monto-del-abono')), '15000');
      await t.ensureVisible(find.byKey(const Key('registrar-abono')));
      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pumpAndSettle();

      expect(cuentas.abonos.single.monto, Colones.de(15000));
      await terminar(t);
      expect(find.textContaining('30 000'), findsWidgets);
    });

    testWidgets('tras abonar sale el papel de ese abono, y desde la factura el del último',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
      ])..detalle = _facturaFiada();
      final _PdfFalso pdf = _PdfFalso();
      final _CompartidorFalso compartidor = _CompartidorFalso();
      await t.pumpWidget(_pantalla(
        sesion: _rafael,
        documentos: documentos,
        cuentas: cuentas,
        pdf: pdf,
        compartidor: compartidor,
        clientes: <Cliente>[
          Cliente(id: 'c-ana', codigo: const CodigoCliente(1), nombre: 'Ana', creadoEn: _ahora),
        ],
      ));
      await t.pumpAndSettle();
      await abrirDetalle(t);

      for (final (int cual, String monto) in <(int, String)>[(1, '15000'), (2, '7000')]) {
        await t.enterText(find.byKey(const Key('monto-del-abono')), monto);
        await t.tap(find.byKey(const Key('registrar-abono')));
        await t.pumpAndSettle();
        expect(find.byKey(const Key('abono-registrado')), findsOneWidget);
        expect(compartidor.nombre, isNot('F-8001 abono $cual.pdf'), reason: 'no se abre solo');
        await t.tap(find.byKey(const Key('ver-papel-del-abono')));
        await t.pumpAndSettle();
        expect(compartidor.nombre, 'F-8001 abono $cual.pdf');
        await terminar(t);

        expect(
          t.widget<TextField>(find.byKey(const Key('monto-del-abono'))).controller!.text,
          isEmpty,
        );
      }

      compartidor.nombre = null;
      await t.tap(find.byKey(const Key('ver-documento')));
      await t.pumpAndSettle();
      expect(compartidor.nombre, 'F-8001 abono 2.pdf', reason: 'criterio de aceptación');
    });

    for (final bool conElBoton in <bool>[false, true]) {
      testWidgets(
          'un abono a medio escribir pregunta antes de salir '
          '(${conElBoton ? 'botón de inicio' : '«volver»'}, historia)', (WidgetTester t) async {
        final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
        final _Documentos documentos = _Documentos(<ResumenDeFactura>[
          _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
        ])..detalle = _facturaFiada();
        await t.pumpWidget(
          _pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas),
        );
        await t.pumpAndSettle();
        await abrirDetalle(t);
        final Finder monto = find.byKey(const Key('monto-del-abono'));
        await t.enterText(monto, '15000');
        Future<void> salir() async {
          if (conElBoton) {
            await t.tap(find.byTooltip('Ir al inicio'));
          } else {
            await t.binding.handlePopRoute();
          }
          await t.pumpAndSettle();
        }

        await salir();
        expect(find.text('¿Salir sin guardar?'), findsOneWidget);
        await t.tap(find.text('Seguir aquí'));
        await t.pumpAndSettle();
        expect(t.widget<TextField>(monto).controller!.text, '15000');

        await salir();
        await t.tap(find.text('Salir'));
        await t.pumpAndSettle();
        expect(monto, findsNothing);
        expect(cuentas.abonos, isEmpty);
      });
    }

    testWidgets('el abono que salda deja de ofrecer abonar', (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
      ])..detalle = _facturaFiada();

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);

      await t.enterText(find.byKey(const Key('monto-del-abono')), '45000');
      await t.ensureVisible(find.byKey(const Key('registrar-abono')));
      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pumpAndSettle();
      await terminar(t);

      expect(find.byKey(const Key('saldo-de-la-factura')), findsOneWidget);
      expect(
        find.byKey(const Key('registrar-abono')),
        findsNothing,
        reason: 'Con saldo cero no hay nada que abonar. El núcleo lo rechazaría igual, pero '
            'ofrecer un botón que va a fallar es prometer y después negar.',
      );
    });

    testWidgets('abonar de más se explica y el formulario sigue abierto',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
      ])..detalle = _facturaFiada();

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);

      await t.enterText(find.byKey(const Key('monto-del-abono')), '50000');
      await t.ensureVisible(find.byKey(const Key('registrar-abono')));
      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pumpAndSettle();

      expect(find.textContaining('No se puede abonar'), findsOneWidget);
      expect(find.byKey(const Key('monto-del-abono')), findsOneWidget);
      expect(cuentas.abonos, isEmpty);

      await t.enterText(find.byKey(const Key('monto-del-abono')), '99999999999999999999');
      await t.ensureVisible(find.byKey(const Key('registrar-abono')));
      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pumpAndSettle();

      expect(find.textContaining('Escriba cuánto'), findsNothing);
      expect(find.textContaining('₡999 999 999 999'), findsOneWidget);
      expect(cuentas.abonos, isEmpty);
    });

    testWidgets('un monto vacío o cero se explica en vez de no hacer nada',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
      ])..detalle = _facturaFiada();

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);

      await t.ensureVisible(find.byKey(const Key('registrar-abono')));
      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pumpAndSettle();

      expect(find.textContaining('Escriba cuánto abona'), findsOneWidget);
      expect(cuentas.abonos, isEmpty);
    });

    testWidgets('si leer el saldo falla, se dice y el detalle sigue en pie',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000)
        ..fallaAlLeer = true;
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
      ])..detalle = _facturaFiada();

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);

      expect(find.textContaining('No se pudo leer el saldo'), findsOneWidget);
      expect(
        find.text('Compartir el documento'),
        findsOneWidget,
        reason: 'El fallo es de la consulta del saldo, no del detalle: lo demás sigue sirviendo '
            '— es el B-01 del `code-review` de la historia comprobado acá.',
      );
    });

    testWidgets('la colaboradora no puede abonar, y se le dice por qué',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
      ])..detalle = _facturaFiada();

      await t.pumpWidget(
        _pantalla(sesion: _gabriela, documentos: documentos, cuentas: cuentas),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);

      await t.enterText(find.byKey(const Key('monto-del-abono')), '15000');
      await t.ensureVisible(find.byKey(const Key('registrar-abono')));
      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pumpAndSettle();

      expect(cuentas.abonos, isEmpty);
      expect(find.byKey(const Key('registrar-abono')), findsOneWidget);
    });

    testWidgets('elegir otra forma de pago llega hasta el abono guardado',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
      ])..detalle = _facturaFiada();

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);

      await t.ensureVisible(find.byKey(const Key('forma-abono-SINPE')));
      await t.tap(find.byKey(const Key('forma-abono-SINPE')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('monto-del-abono')), '15000');
      await t.ensureVisible(find.byKey(const Key('registrar-abono')));
      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pumpAndSettle();

      expect(cuentas.abonos.single.forma, FormaDePago.sinpe);
    });

    testWidgets('si la cuenta desapareció entre abrir y abonar, se dice',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
      ])..detalle = _facturaFiada();

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);

      cuentas.porFactura.remove('f1');

      await t.enterText(find.byKey(const Key('monto-del-abono')), '15000');
      await t.ensureVisible(find.byKey(const Key('registrar-abono')));
      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pumpAndSettle();

      expect(find.textContaining('ya no tiene ninguna deuda abierta'), findsOneWidget);
    });

    testWidgets('al volver del detalle, el listado deja de marcarla fiada',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
      ])..detalle = _facturaFiada();

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const Key('fiada-f8001')), findsOneWidget);

      await abrirDetalle(t);
      await t.enterText(find.byKey(const Key('monto-del-abono')), '45000');
      await t.ensureVisible(find.byKey(const Key('registrar-abono')));
      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pumpAndSettle();

      await terminar(t);

      documentos.filas = <ResumenDeFactura>[_resumen(8001, '2026-09-04')];

      await t.pageBack();
      await t.pumpAndSettle();

      expect(
        find.byKey(const Key('fiada-f8001')),
        findsNothing,
        reason: 'Volver del detalle tiene que releer el listado cuando el detalle cambió algo. '
            'Sin eso, la marca sobrevive al hecho que la justificaba.',
      );
    });

    testWidgets('el formulario entra en la franja angosta', (WidgetTester t) async {
      await _conTamano(t, const Size(390, 844));

      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
      ])..detalle = _facturaFiada();

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await t.ensureVisible(find.byKey(const Key('registrar-abono')));

      final double ancho = t.view.physicalSize.width / t.view.devicePixelRatio;

      expect(
        t.getRect(find.byKey(const Key('registrar-abono'))).right,
        lessThanOrEqualTo(ancho),
      );
      expect(t.getRect(find.byKey(const Key('monto-del-abono'))).right, lessThanOrEqualTo(ancho));
    });
  });

  group('la anulación desde el detalle', () {
    Future<void> abrirDetalle(WidgetTester t) async {
      await t.tap(find.byKey(const Key('factura-f8001')));
      await t.pumpAndSettle();
    }

    Future<void> pedirAnular(WidgetTester t) async {
      await t.scrollUntilVisible(
        find.byKey(const Key('anular-factura')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.tap(find.byKey(const Key('anular-factura')));
      await t.pumpAndSettle();
    }

    Future<void> anularCon(WidgetTester t, String motivo) async {
      await pedirAnular(t);
      await t.enterText(find.byKey(const Key('motivo-de-anulacion')), motivo);
      await t.tap(find.byKey(const Key('confirmar-anulacion')));
      await t.pumpAndSettle();
    }

    String textoDe(WidgetTester t, String clave) => t.widget<Text>(find.byKey(Key(clave))).data!;

    /// Confirma el aviso de devolución, comprobando antes que esté.
    Future<void> confirmarLaDevolucion(WidgetTester t) async {
      expect(find.byKey(const Key('aviso-de-devolucion')), findsOneWidget);
      await t.tap(find.byKey(const Key('confirmar-devolucion')));
      await t.pumpAndSettle();
    }

    /// La base con una fiada en el listado y en el detalle.
    _Documentos fiada() => _Documentos(<ResumenDeFactura>[
          _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
        ])
          ..detalle = _facturaFiada();

    bool apagado(WidgetTester t, String clave) =>
        t.widget<ButtonStyleButton>(find.byKey(Key(clave))).onPressed == null;

    testWidgets('el listado marca las anuladas, y solo ésas', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-08-13', estado: EstadoDeFactura.anulada),
        _resumen(8002, '2026-08-13'),
      ]);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('anulada-f8001')), findsOneWidget);
      expect(
        find.byKey(const Key('anulada-f8002')),
        findsNothing,
        reason: 'Afirmar la ausencia es lo que hace que la prueba diga algo.',
      );
    });

    testWidgets('una anulada muestra su motivo y su hora, y no ofrece anular',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-08-13', estado: EstadoDeFactura.anulada),
      ])..detalle = _facturaAnulada();

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();
      await abrirDetalle(t);

      expect(textoDe(t, 'motivo-de-la-anulacion'), contains('Se registró dos veces'));
      expect(find.byKey(const Key('hora-de-la-anulacion')), findsOneWidget);
      expect(find.byKey(const Key('anular-factura')), findsNothing);
    });

    testWidgets('anular pide el motivo y el segundo factor, y el detalle queda anulado',
        (WidgetTester t) async {
      final SegundoFactorFalso factor = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]);

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, segundoFactor: factor),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');

      expect(documentos.anuladas.single.motivo.texto, 'Se registró dos veces');
      expect(factor.vecesSolicitado, 1);
      expect(
        textoDe(t, 'motivo-de-la-anulacion'),
        contains('Se registró dos veces'),
        reason: 'El detalle se relee al anular: sin eso seguiría mostrando la factura vigente.',
      );
      expect(find.byKey(const Key('anular-factura')), findsNothing);
    });

    testWidgets('al volver del detalle, el listado se relee y la marca anulada',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('anulada-f8001')), findsNothing);

      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');
      await t.pageBack();
      await t.pumpAndSettle();

      expect(find.byKey(const Key('anulada-f8001')), findsOneWidget);
    });

    testWidgets('cancelar el diálogo no anula ni pide el segundo factor', (WidgetTester t) async {
      final SegundoFactorFalso factor = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]);

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, segundoFactor: factor),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await pedirAnular(t);
      await t.tap(find.byKey(const Key('cancelar-anulacion')));
      await t.pumpAndSettle();

      expect(documentos.anuladas, isEmpty);
      expect(factor.vecesSolicitado, 0);
      expect(find.byKey(const Key('anular-factura')), findsOneWidget);
    });

    testWidgets('un motivo en blanco no cierra el diálogo ni pide el segundo factor',
        (WidgetTester t) async {
      final SegundoFactorFalso factor = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]);

      await t.pumpWidget(
        _pantalla(sesion: _rafael, documentos: documentos, segundoFactor: factor),
      );
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, '   ');

      expect(find.byKey(const Key('motivo-de-anulacion')), findsOneWidget,
          reason: 'El diálogo sigue abierto para escribir el motivo.');
      expect(
        t.widget<TextField>(find.byKey(const Key('motivo-de-anulacion'))).decoration!.errorText,
        isNotNull,
      );
      expect(factor.vecesSolicitado, 0);
      expect(documentos.anuladas, isEmpty);
    });

    testWidgets('la colaboradora recibe el rechazo, sin llegar al caso de uso',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]);

      await t.pumpWidget(_pantalla(sesion: _gabriela, documentos: documentos));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');

      expect(documentos.anuladas, isEmpty);
      expect(find.byKey(const Key('error-del-detalle')), findsOneWidget);
      expect(find.byKey(const Key('anular-factura')), findsOneWidget);
    });

    testWidgets('una fiada con abonos se anula al confirmar la devolución',
        (WidgetTester t) async {
      final SegundoFactorFalso factor = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000, abonado: 15000);
      final _Documentos documentos = fiada();

      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(
          sesion: _rafael, documentos: documentos, cuentas: cuentas, segundoFactor: factor));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');
      await confirmarLaDevolucion(t);

      expect(documentos.anuladas, hasLength(1));
      expect(documentos.anuladas.single.montoPorDevolver, Colones.de(15000));
      expect(cuentas.porFactura['f1']!.estado, EstadoDeCuenta.anulada);
      expect(factor.vecesSolicitado, 1);
      expect(find.byKey(const Key('motivo-de-la-anulacion')), findsOneWidget);
      expect(find.byKey(const Key('anular-factura')), findsNothing);
      expect(find.byKey(const Key('registrar-abono')), findsNothing);
    });

    testWidgets('R1 · si ya la anularon entre abrir y confirmar, se dice y el detalle se relee',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();
      await abrirDetalle(t);

      documentos.detalle = _facturaAnulada();
      await anularCon(t, 'Se registró dos veces');

      expect(documentos.anuladas, isEmpty, reason: 'La R1 rechaza antes de escribir.');
      expect(textoDe(t, 'error-del-detalle'), contains('ya estaba anulada'));
      expect(
        find.byKey(const Key('motivo-de-la-anulacion')),
        findsOneWidget,
        reason: 'Se relee: sin eso, el detalle seguiría ofreciendo anular una factura anulada.',
      );
      expect(find.byKey(const Key('anular-factura')), findsNothing);
    });

    testWidgets('si anuló y no pudo releer, lo dice sin invitar a reintentar',
        (WidgetTester t) async {
      final Completer<void> pausa = Completer<void>();
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])..pausaAlAnular = pausa;

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await pedirAnular(t);
      await t.enterText(find.byKey(const Key('motivo-de-anulacion')), 'Se registró dos veces');
      await t.tap(find.byKey(const Key('confirmar-anulacion')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));

      documentos.fallaElDetalle = true;
      pausa.complete();
      await t.pumpAndSettle();

      expect(documentos.anuladas, hasLength(1));
      expect(textoDe(t, 'error-del-detalle'), contains('quedó anulada'));
      expect(
        textoDe(t, 'error-del-detalle'),
        isNot(contains('Intente de nuevo')),
        reason: 'Reintentar sobre una factura ya anulada no arregla nada: es la lección.',
      );
    });

    testWidgets('el cruce · anular y pedir el documento en el mismo detalle imprime la anulada',
        (WidgetTester t) async {
      final _PdfFalso pdf = _PdfFalso();
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, pdf: pdf));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');
      await t.ensureVisible(find.byKey(const Key('ver-documento')));
      await t.tap(find.byKey(const Key('ver-documento')));
      await t.pumpAndSettle();

      expect((pdf.ultimo! as Factura).estado, EstadoDeFactura.anulada);
    });

    testWidgets('un fallo se dice, y el botón vuelve a quedar disponible',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])..fallaAlAnular = true;

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');

      expect(find.byKey(const Key('error-del-detalle')), findsOneWidget);
      expect(
        t.widget<ButtonStyleButton>(find.byKey(const Key('anular-factura'))).onPressed,
        isNotNull,
      );
    });

    testWidgets('el botón de inicio sale del detalle y de ahí no baja más',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])));
      await t.pumpAndSettle();
      await abrirDetalle(t);

      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('anular-factura')), findsNothing);
      expect(find.byType(PantallaDeFacturas), findsOneWidget);
    });

    testWidgets('el botón se deshabilita mientras anula', (WidgetTester t) async {
      final Completer<void> pausa = Completer<void>();
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])..pausaAlAnular = pausa;

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await pedirAnular(t);
      await t.enterText(find.byKey(const Key('motivo-de-anulacion')), 'Doble toque');
      await t.tap(find.byKey(const Key('confirmar-anulacion')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));

      expect(
        t.widget<ButtonStyleButton>(find.byKey(const Key('anular-factura'))).onPressed,
        isNull,
        reason: 'Es la primera defensa del caso borde: un segundo toque no puede mandar otra anulación.',
      );

      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Se está guardando: espere a que termine.'), findsOneWidget);
      pausa.complete();
      await t.pumpAndSettle();
    });

    testWidgets('el botón de anular entra en la franja angosta', (WidgetTester t) async {
      await _conTamano(t, _telefono);
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await t.ensureVisible(find.byKey(const Key('anular-factura')));

      final double ancho = t.view.physicalSize.width / t.view.devicePixelRatio;
      expect(t.getRect(find.byKey(const Key('anular-factura'))).right, lessThanOrEqualTo(ancho));
    });

    testWidgets('sin biometría, la contraseña del propietario también anula',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]);

      await t.pumpWidget(_pantalla(
        sesion: _rafael,
        documentos: documentos,
        segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.noConfigurado),
        usuarios: <Usuario>[await _propietario()],
      ));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');

      await t.enterText(find.byType(TextField).last, _contrasena);
      await t.tap(find.text('Confirmar'));
      await t.pumpAndSettle();

      expect(documentos.anuladas.single.motivo.texto, 'Se registró dos veces');
      expect(find.byKey(const Key('motivo-de-la-anulacion')), findsOneWidget);
    });

    testWidgets('con abonos, el aviso sale antes del segundo factor y dice lo abonado',
        (WidgetTester t) async {
      final SegundoFactorFalso factor = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000, abonado: 15000);
      final _Documentos documentos = fiada();
      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(
          sesion: _rafael, documentos: documentos, cuentas: cuentas, segundoFactor: factor));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');

      expect(find.byKey(const Key('aviso-de-devolucion')), findsOneWidget);
      expect(textoDe(t, 'aviso-de-devolucion'), contains('₡15 000'));
      expect(textoDe(t, 'aviso-de-devolucion'), contains('devolver'));

      expect(textoDe(t, 'aviso-de-devolucion'), isNot(contains('El cliente')));
      expect(textoDe(t, 'aviso-de-devolucion'), isNot(contains('45 000')));
      expect(factor.vecesSolicitado, 0);
      expect(documentos.anuladas, isEmpty);
    });

    testWidgets('cancelar el aviso no anula, no pide la huella y no toca nada',
        (WidgetTester t) async {
      final SegundoFactorFalso factor = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000, abonado: 15000);
      final _Documentos documentos = fiada();
      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(
          sesion: _rafael, documentos: documentos, cuentas: cuentas, segundoFactor: factor));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');
      expect(find.byKey(const Key('aviso-de-devolucion')), findsOneWidget);
      await t.tap(find.byKey(const Key('cancelar-devolucion')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('aviso-de-devolucion')), findsNothing);
      expect(documentos.anuladas, isEmpty);
      expect(factor.vecesSolicitado, 0);
      expect(cuentas.porFactura['f1']!.estado, EstadoDeCuenta.abierta);
      expect(cuentas.porFactura['f1']!.saldo, Colones.de(30000));
      expect(find.byKey(const Key('error-del-detalle')), findsNothing);
      expect(apagado(t, 'anular-factura'), isFalse);
    });

    Future<(_Documentos, _Cuentas)> cancelandoLaHuella(WidgetTester t) async {
      final SegundoFactorFalso factor = SegundoFactorFalso(ResultadoSegundoFactor.negado);
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000, abonado: 15000);
      final _Documentos documentos = fiada();
      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: documentos,
          cuentas: cuentas,
          segundoFactor: factor,
          usuarios: <Usuario>[await _propietario()]));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');
      await confirmarLaDevolucion(t);

      expect(factor.vecesSolicitado, 1);
      expect(find.textContaining('No se confirmó con la huella'), findsOneWidget);
      expect(documentos.anuladas, isEmpty);
      return (documentos, cuentas);
    }

    testWidgets('si se cancela la huella después del aviso, se anula con la contraseña',
        (WidgetTester t) async {
      final (_Documentos documentos, _Cuentas cuentas) = await cancelandoLaHuella(t);

      await t.enterText(
          find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), _contrasena);
      await t.tap(find.text('Confirmar'));
      await t.pumpAndSettle();

      expect(documentos.anuladas, hasLength(1));
      expect(cuentas.porFactura['f1']!.estado, EstadoDeCuenta.anulada);
    });

    testWidgets('si se cancelan la huella y la contraseña, lo dice y no anula',
        (WidgetTester t) async {
      final (_Documentos documentos, _Cuentas cuentas) = await cancelandoLaHuella(t);

      await t.tap(find.text('Cancelar'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('error-del-detalle')), findsOneWidget);
      expect(textoDe(t, 'error-del-detalle'), contains('No se confirmó la identidad'));
      expect(documentos.anuladas, isEmpty);
      expect(cuentas.porFactura['f1']!.estado, EstadoDeCuenta.abierta);
      expect(apagado(t, 'anular-factura'), isFalse);
    });

    testWidgets('sin abonos no hay aviso, y el detalle dice que la cuenta quedó anulada',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = fiada();
      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');

      expect(find.byKey(const Key('aviso-de-devolucion')), findsNothing);
      expect(documentos.anuladas.single.montoPorDevolver, Colones.cero);
      expect(cuentas.porFactura['f1']!.estado, EstadoDeCuenta.anulada);
      expect(find.byKey(const Key('cuenta-anulada')), findsOneWidget);
      expect(find.byKey(const Key('pendiente-de-devolucion')), findsNothing);
    });

    testWidgets('el detalle de la anulada dice lo pendiente de devolución',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-08-13', estado: EstadoDeFactura.anulada),
      ])
        ..detalle = _comoAnulada(
          _facturaFiada(),
          Anulacion(
            id: 'an-1',
            facturaId: 'f1',
            usuarioId: 'id-rafael',
            motivo: MotivoDeAnulacion('Se registró dos veces'),
            fechaHora: _ahora,
            montoPorDevolver: Colones.de(15000),
          ),
        );
      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();
      await abrirDetalle(t);

      expect(find.byKey(const Key('cuenta-anulada')), findsOneWidget);
      expect(find.byKey(const Key('pendiente-de-devolucion')), findsOneWidget);
      expect(textoDe(t, 'pendiente-de-devolucion'), 'Pendiente de devolución: ₡15 000');
    });

    group('lo cobrado de más', () {
      Future<void> abrir(WidgetTester t, Factura detalle, {required int deMas}) async {
        final _Cuentas cuentas = _Cuentas();
        cuentas.porFactura['f1'] = CuentaPorCobrar.rehidratada(
          id: 'cxc-f1',
          documentoId: 'f1',
          clienteId: 'c-ana',
          montoOriginal: Colones.de(45000),
          saldo: Colones.cero,
          cobradoDeMas: Colones.de(deMas),
          estado: EstadoDeCuenta.saldada,
        );
        final _Documentos documentos = _Documentos(<ResumenDeFactura>[
          _resumen(8001, '2026-08-13', estado: detalle.estado),
        ])..detalle = detalle;
        await _conTamano(t, _alta);
        await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas));
        await t.pumpAndSettle();
        await abrirDetalle(t);
      }

      Factura anuladaCon(Colones? porDevolver) => _comoAnulada(
            _facturaFiada(),
            Anulacion(
              id: 'an-1',
              facturaId: 'f1',
              usuarioId: 'id-rafael',
              motivo: MotivoDeAnulacion('Se registró dos veces'),
              fechaHora: _ahora,
              montoPorDevolver: porDevolver,
            ),
          );

      for (final (String como, Factura detalle) in <(String, Factura)>[
        ('pagada', _factura(clienteId: 'c-ana')),
        ('fiada', _facturaFiada()),
        ('anulada sin nada por devolver', anuladaCon(null)),
      ]) {
        testWidgets('se ve en una $como', (WidgetTester t) async {
          await abrir(t, detalle, deMas: 5000);
          expect(textoDe(t, 'cobrado-de-mas'), 'Cobrado de más: ₡5 000');
        });
      }

      testWidgets('en una anulada ya está adentro de lo pendiente de devolución: no se repite',
          (WidgetTester t) async {
        await abrir(t, anuladaCon(Colones.de(50000)), deMas: 5000);
        expect(textoDe(t, 'pendiente-de-devolucion'), 'Pendiente de devolución: ₡50 000');
        expect(find.byKey(const Key('cobrado-de-mas')), findsNothing);
      });

      testWidgets('sin nada de más no dice nada', (WidgetTester t) async {
        await abrir(t, _factura(clienteId: 'c-ana'), deMas: 0);
        expect(find.byKey(const Key('cobrado-de-mas')), findsNothing);
      });
    });

    testWidgets('una anulada sin cuenta no dice nada de cuentas', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeFactura>[
        _resumen(8001, '2026-08-13', estado: EstadoDeFactura.anulada),
      ])..detalle = _facturaAnulada();
      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos));
      await t.pumpAndSettle();
      await abrirDetalle(t);

      expect(find.byKey(const Key('motivo-de-la-anulacion')), findsOneWidget);
      expect(find.byKey(const Key('cuenta-anulada')), findsNothing);
      expect(find.byKey(const Key('pendiente-de-devolucion')), findsNothing);
    });

    testWidgets('una fiada saldada, que es pagada, avisa con todo lo fiado',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000, abonado: 45000);

      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-09-04')]);
      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');

      expect(find.byKey(const Key('aviso-de-devolucion')), findsOneWidget);
      expect(textoDe(t, 'aviso-de-devolucion'), contains('₡45 000'));
      await confirmarLaDevolucion(t);
      expect(documentos.anuladas.single.montoPorDevolver, Colones.de(45000));
      expect(cuentas.porFactura['f1']!.estado, EstadoDeCuenta.anulada);
    });

    testWidgets('si lo abonado cambió con el aviso abierto, dice el monto nuevo y pide repetir',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000, abonado: 15000);
      final _Documentos documentos = fiada();
      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');

      cuentas.deber(facturaId: 'f1', monto: 45000, abonado: 20000);
      await confirmarLaDevolucion(t);

      expect(documentos.anuladas, isEmpty);
      expect(textoDe(t, 'error-del-detalle'), contains('₡20 000'));
      expect(textoDe(t, 'error-del-detalle'), contains('No se anuló'));
      expect(textoDe(t, 'error-del-detalle'), contains('Anular factura'));
      expect(textoDe(t, 'saldo-de-la-factura'), contains('₡25 000'));
      expect(apagado(t, 'anular-factura'), isFalse);
    });

    testWidgets('si la cuenta cambió mientras se anulaba, lo dice', (WidgetTester t) async {
      final Completer<void> pausa = Completer<void>();
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = fiada()..pausaAlAnular = pausa;
      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');

      cuentas.deber(facturaId: 'f1', monto: 45000, abonado: 5000);
      pausa.complete();
      await t.pumpAndSettle();

      expect(cuentas.porFactura['f1']!.estado, EstadoDeCuenta.abierta);
      expect(textoDe(t, 'error-del-detalle'), contains('cambió mientras se anulaba'));
      expect(textoDe(t, 'saldo-de-la-factura'), contains('₡40 000'));
      expect(apagado(t, 'anular-factura'), isFalse);
    });

    testWidgets('si no puede leer la cuenta, lo dice y no pide la huella',
        (WidgetTester t) async {
      final SegundoFactorFalso factor = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final _Cuentas cuentas = _Cuentas()..fallaAlLeer = true;
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]);
      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(
          sesion: _rafael, documentos: documentos, cuentas: cuentas, segundoFactor: factor));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');

      expect(textoDe(t, 'error-del-detalle'), contains('revisar la deuda'));
      expect(factor.vecesSolicitado, 0);
      expect(documentos.anuladas, isEmpty);
      expect(apagado(t, 'anular-factura'), isFalse);
    });

    testWidgets('«Registrar abono» se apaga mientras se anula', (WidgetTester t) async {
      final Completer<void> pausa = Completer<void>();
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = fiada()..pausaAlAnular = pausa;
      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      expect(apagado(t, 'registrar-abono'), isFalse);
      await anularCon(t, 'Se registró dos veces');

      expect(apagado(t, 'registrar-abono'), isTrue);
      expect(
        t.widget<OutlinedButton>(find.byKey(const Key('pagar-todo'))).onPressed,
        isNull,
      );

      pausa.complete();
      await t.pumpAndSettle();
    });

    testWidgets('«Anular factura» se apaga mientras se abona', (WidgetTester t) async {
      final Completer<void> pausa = Completer<void>();
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000)
        ..pausaAlAbonar = pausa;
      final _Documentos documentos = fiada();
      await _conTamano(t, _alta);

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await t.enterText(find.byKey(const Key('monto-del-abono')), '5000');
      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pump();

      expect(apagado(t, 'anular-factura'), isTrue);

      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Se está guardando: espere a que termine.'), findsOneWidget);
      pausa.complete();
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('terminar-abono')));
      await t.pumpAndSettle();
      expect(apagado(t, 'anular-factura'), isFalse);
    });

    testWidgets('el aviso de devolución entra en la franja angosta',
        (WidgetTester t) async {
      await _conTamano(t, _telefono);
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000, abonado: 15000);
      final _Documentos documentos = fiada();

      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');

      expect(find.byKey(const Key('aviso-de-devolucion')), findsOneWidget);
      final double ancho = t.view.physicalSize.width / t.view.devicePixelRatio;
      for (final String clave in <String>[
        'aviso-de-devolucion',
        'cancelar-devolucion',
        'confirmar-devolucion',
      ]) {
        final Rect caja = t.getRect(find.byKey(Key(clave)));
        expect(caja.left, greaterThanOrEqualTo(0), reason: clave);
        expect(caja.right, lessThanOrEqualTo(ancho), reason: clave);
      }
    });

    /// Abre una fiada de ₡45 000 y escribe un abono de ₡5 000, sin mandarlo todavía.
    Future<void> escribirAbono(WidgetTester t, _Cuentas cuentas) async {
      await _conTamano(t, _alta);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: fiada(), cuentas: cuentas));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await t.enterText(find.byKey(const Key('monto-del-abono')), '5000');
    }

    testWidgets('«Pagar todo» pregunta, y al confirmar cobra el saldo completo',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000, abonado: 15000);
      await escribirAbono(t, cuentas);
      await t.tap(find.byKey(const Key('forma-abono-SINPE')));
      await t.pump();

      final VoidCallback todo =
          t.widget<OutlinedButton>(find.byKey(const Key('pagar-todo'))).onPressed!;
      todo();
      todo();
      await t.pumpAndSettle();
      expect(find.text('¿Registrar ₡30 000?'), findsOneWidget);
      expect(find.textContaining('Forma de pago: SINPE Móvil.'), findsOneWidget);
      expect(find.textContaining('La factura F-8001 queda pagada por completo'), findsOneWidget);
      await t.tap(find.byKey(const Key('cancelar-pagar-todo')));
      await t.pumpAndSettle();
      expect(cuentas.abonos, isEmpty);

      await t.tap(find.byKey(const Key('pagar-todo')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('confirmar-pagar-todo')));
      await t.pumpAndSettle();

      expect(cuentas.abonos.single.monto, Colones.de(30000));
      expect(cuentas.abonos.single.forma, FormaDePago.sinpe);
      expect(textoDe(t, 'saldo-tras-el-abono'), 'La factura quedó pagada, sin saldo pendiente');
      await t.tap(find.byKey(const Key('terminar-abono')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('registrar-abono')), findsNothing);
    });

    testWidgets('dos toques en «Registrar abono» guardan un solo abono', (WidgetTester t) async {
      final Completer<void> pausa = Completer<void>();
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000)
        ..pausaAlAbonar = pausa;
      await escribirAbono(t, cuentas);

      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.tap(find.byKey(const Key('registrar-abono')));
      pausa.complete();
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('terminar-abono')));
      await t.pumpAndSettle();

      expect(cuentas.abonos, hasLength(1));
      expect(find.byKey(const Key('error-del-detalle')), findsNothing);
      expect(textoDe(t, 'saldo-de-la-factura'), contains('₡40 000'));
    });

    testWidgets('si la deuda cambió al abonar, dice que no se registró y relee el saldo',
        (WidgetTester t) async {
      final Completer<void> pausa = Completer<void>();
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000)
        ..pausaAlAbonar = pausa;
      await escribirAbono(t, cuentas);
      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pump();

      cuentas.deber(facturaId: 'f1', monto: 45000, abonado: 10000);
      pausa.complete();
      await t.pumpAndSettle();

      expect(cuentas.abonos, isEmpty);
      expect(textoDe(t, 'error-del-detalle'), contains('no se registró'));
      expect(textoDe(t, 'error-del-detalle'), contains('Revise el saldo'));
      expect(textoDe(t, 'error-del-detalle'), isNot(contains('Intente de nuevo')));
      expect(textoDe(t, 'saldo-de-la-factura'), contains('₡35 000'));
    });

    testWidgets('si además no puede releer el saldo, no tapa el mensaje principal',
        (WidgetTester t) async {
      final Completer<void> pausa = Completer<void>();
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000)
        ..pausaAlAbonar = pausa;
      await escribirAbono(t, cuentas);
      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pump();
      cuentas
        ..deber(facturaId: 'f1', monto: 45000, abonado: 10000)
        ..fallaAlLeer = true;
      pausa.complete();
      await t.pumpAndSettle();

      expect(textoDe(t, 'error-del-detalle'), contains('no se registró'));
      expect(textoDe(t, 'error-del-detalle'), contains('puede no ser el vigente'));
    });

    for (final bool conElAbonoEnCamino in <bool>[false, true]) {
      testWidgets(
          'si la factura pasó a otro cliente ${conElAbonoEnCamino ? 'mientras abonaba' : 'con el '
              'detalle abierto'}, no abona, lo dice y relee', (WidgetTester t) async {
        final Completer<void> pausa = Completer<void>();
        final _Cuentas cuentas = _Cuentas()
          ..deber(facturaId: 'f1', monto: 45000)
          ..pausaAlAbonar = pausa;
        final _Documentos documentos = fiada();
        void cambiarElCliente() {
          cuentas.deber(facturaId: 'f1', monto: 30000, clienteId: 'c-otro');
          documentos.detalle = _facturaFiada(clienteId: 'c-otro');
        }

        await _conTamano(t, _alta);
        await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas));
        await t.pumpAndSettle();
        await abrirDetalle(t);
        await t.enterText(find.byKey(const Key('monto-del-abono')), '5000');
        if (!conElAbonoEnCamino) {
          cambiarElCliente();
        }
        await t.tap(find.byKey(const Key('registrar-abono')));
        await t.pump();
        if (conElAbonoEnCamino) {
          cambiarElCliente();
        }
        pausa.complete();
        await t.pumpAndSettle();

        expect(cuentas.abonos, isEmpty);
        expect(textoDe(t, 'error-del-detalle'), contains('otro cliente'));
        expect(textoDe(t, 'error-del-detalle'), contains('no se registró'));
        expect(textoDe(t, 'saldo-de-la-factura'), contains('₡30 000'));
        expect(
          t.widget<TextField>(find.byKey(const Key('monto-del-abono'))).controller!.text,
          isEmpty,
          reason: 'Un segundo toque no puede cobrarle al otro lo que se escribió para éste.',
        );
      });
    }

    testWidgets('si no puede releer la factura al fallar el abono, también lo dice',
        (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = fiada();
      await _conTamano(t, _alta);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await t.enterText(find.byKey(const Key('monto-del-abono')), '5000');
      cuentas.deber(facturaId: 'f1', monto: 45000, clienteId: 'c-otro');
      documentos.fallaElDetalle = true;

      await t.tap(find.byKey(const Key('registrar-abono')));
      await t.pumpAndSettle();

      expect(cuentas.abonos, isEmpty);
      expect(textoDe(t, 'error-del-detalle'), contains('no se registró'));
      expect(textoDe(t, 'error-del-detalle'), contains('Tampoco se pudo volver a leer la factura'));
    });

    /// Anula una fiada sin abonos y deja que la relectura salga como diga [romper].
    Future<_Documentos> anularSinPoderReleer(
      WidgetTester t,
      void Function(_Documentos) romper,
    ) async {
      final Completer<void> pausa = Completer<void>();
      final _Cuentas cuentas = _Cuentas()..deber(facturaId: 'f1', monto: 45000);
      final _Documentos documentos = fiada()..pausaAlAnular = pausa;

      await _conTamano(t, _alta);
      await t.pumpWidget(_pantalla(sesion: _rafael, documentos: documentos, cuentas: cuentas));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      await anularCon(t, 'Se registró dos veces');

      romper(documentos);
      pausa.complete();
      await t.pumpAndSettle();
      return documentos;
    }

    void nadaQueHacerSobreUnaAnulada(WidgetTester t) {
      expect(textoDe(t, 'error-del-detalle'), contains('quedó anulada'));
      expect(find.byKey(const Key('registrar-abono')), findsNothing);
      expect(find.byKey(const Key('saldo-de-la-factura')), findsNothing);
      expect(find.byKey(const Key('anular-factura')), findsNothing);
      expect(apagado(t, 'ver-documento'), isTrue);
    }

    testWidgets('si anuló y no pudo releer, no ofrece abonar, anular ni el papel viejo',
        (WidgetTester t) async {
      await anularSinPoderReleer(t, (_Documentos d) => d.fallaElDetalle = true);

      nadaQueHacerSobreUnaAnulada(t);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('anulada-f8001')), findsOneWidget);
    });

    testWidgets('si al releer no encuentra la factura, también lo dice', (WidgetTester t) async {
      await anularSinPoderReleer(t, (_Documentos d) => d.sinDetalle = true);

      nadaQueHacerSobreUnaAnulada(t);
    });

    testWidgets('si ya estaba anulada y no puede releer, tampoco ofrece nada sobre ella',
        (WidgetTester t) async {
      final _Documentos documentos = fiada();
      await _conTamano(t, _alta);
      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: documentos,
          cuentas: _Cuentas()..deber(facturaId: 'f1', monto: 45000)));
      await t.pumpAndSettle();
      await abrirDetalle(t);

      documentos
        ..detalle = _facturaAnulada()
        ..lecturasQueContestan = 1;
      await anularCon(t, 'Se registró dos veces');

      nadaQueHacerSobreUnaAnulada(t);
    });

    testWidgets('la colaboradora es rechazada antes de ver lo abonado, con un solo asiento',
        (WidgetTester t) async {
      final SegundoFactorFalso factor = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
      final _Cuentas cuentas = _Cuentas()
        ..deber(facturaId: 'f1', monto: 45000, abonado: 15000);
      final _Documentos documentos = fiada();
      await _conTamano(t, _alta);
      await t.pumpWidget(_pantalla(
          sesion: _gabriela,
          documentos: documentos,
          cuentas: cuentas,
          segundoFactor: factor,
          bitacora: bitacora));
      await t.pumpAndSettle();
      await abrirDetalle(t);
      final int leidasAlAbrir = cuentas.lecturas;
      await anularCon(t, 'Se registró dos veces');

      expect(find.byKey(const Key('aviso-de-devolucion')), findsNothing);
      expect(textoDe(t, 'error-del-detalle'), 'Su rol no permite esta operación');
      expect(cuentas.lecturas, leidasAlAbrir);
      expect(factor.vecesSolicitado, 0);
      expect(documentos.anuladas, isEmpty);
      expect(bitacora.porTipo(AsientoDeSeguridad.accesoDenegado), hasLength(1));
      expect(apagado(t, 'anular-factura'), isFalse);
    });
  });

  group('un toque doble abre una sola vez', () {
    testWidgets('la fila de la factura', (WidgetTester t) async {
      await _conTamano(t, _escritorio);
      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])));
      await t.pumpAndSettle();
      final VoidCallback tocar = t.widget<FilaDeFactura>(find.byType(FilaDeFactura)).alTocar;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(find.text('Compartir el documento', skipOffstage: false), findsOneWidget);
    });
    testWidgets('el calendario del filtro', (WidgetTester t) async {
      await _conTamano(t, _escritorio);
      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])));
      await t.pumpAndSettle();
      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();
      final VoidCallback tocar = t.widget<ButtonStyleButton>(find.ancestor(
          of: find.text('13/08/2026'), matching: find.bySubtype<ButtonStyleButton>())).onPressed!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(find.byType(DatePickerDialog, skipOffstage: false), findsOneWidget);
    });
    testWidgets('anular', (WidgetTester t) async {
      await _conTamano(t, _escritorio);
      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')])));
      await t.pumpAndSettle();
      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();
      final VoidCallback tocar = t.widget<ButtonStyleButton>(find.byKey(const Key('anular-factura'))).onPressed!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(find.byType(DialogoDeMotivo, skipOffstage: false), findsOneWidget);
    });
    testWidgets('ver el documento lo produce una vez', (WidgetTester t) async {
      final _PdfFalso pdf = _PdfFalso();
      await _conTamano(t, _escritorio);
      await t.pumpWidget(_pantalla(
          sesion: _rafael,
          documentos: _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]),
          pdf: pdf));
      await t.pumpAndSettle();
      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();
      final VoidCallback tocar = t.widget<ButtonStyleButton>(find.ancestor(
          of: find.text('Compartir el documento'), matching: find.bySubtype<ButtonStyleButton>())).onPressed!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(pdf.veces, 1);
    });
  });

  group('guardar el PDF desde el detalle', () {
    Future<void> abrir(WidgetTester t,
        {required GuardadorFalso guardador, _PdfFalso? pdf, Factura? factura}) async {
      await _conTamano(t, _telefono);
      final _Documentos documentos =
          _Documentos(<ResumenDeFactura>[_resumen(8001, '2026-08-13')]);
      if (factura != null) {
        documentos.detalle = factura;
      }
      await t.pumpWidget(_pantalla(
          sesion: _rafael, documentos: documentos, pdf: pdf, guardador: guardador));
      await t.pumpAndSettle();
      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();
      expect(find.text('Guardar el PDF', skipOffstage: false), findsOneWidget);
    }

    Future<void> guardar(WidgetTester t) async {
      await t.ensureVisible(find.text('Guardar el PDF'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar el PDF'));
      await t.pumpAndSettle();
    }

    ButtonStyleButton boton(WidgetTester t, Finder donde) => t.widget<ButtonStyleButton>(
        find.ancestor(of: donde, matching: find.bySubtype<ButtonStyleButton>()));

    testWidgets('produce el papel de hoy, lo guarda y lo dice',
        (WidgetTester t) async {
      final _PdfFalso pdf = _PdfFalso();
      final GuardadorFalso guardador = GuardadorFalso(<String>[]);
      await abrir(t, guardador: guardador, pdf: pdf);
      await guardar(t);

      expect(pdf.veces, 1);
      expect(guardador.nombre, 'F-8001.pdf');
      expect(guardador.bytes, <int>[37, 80, 68, 70]);
      expect(find.text('El PDF quedó guardado.'), findsOneWidget);
    });

    testWidgets('cancelar no dice nada', (WidgetTester t) async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[])
        ..resultado = ResultadoDeGuardado.cancelado;
      await abrir(t, guardador: guardador);
      await guardar(t);

      expect(guardador.nombre, 'F-8001.pdf');
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byKey(const Key('error-del-detalle')), findsNothing);
    });

    testWidgets('si no se pudo escribir, la factura sigue guardada', (WidgetTester t) async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[])..fallo = StateError('en uso');
      await abrir(t, guardador: guardador);
      await guardar(t);

      expect(find.textContaining('No se pudo guardar el PDF. La factura sigue guardada'),
          findsOneWidget);
      expect(find.textContaining('no se pudo compartir'), findsNothing);
    });

    testWidgets('sin el cliente en este equipo, el aviso de la decisión y no se guarda',
        (WidgetTester t) async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[]);
      await abrir(t, guardador: guardador, factura: _factura(clienteId: 'c-que-no-esta'));
      await guardar(t);

      expect(find.textContaining('el cliente de esta factura no está en este equipo'),
          findsOneWidget);
      expect(guardador.pasos, isEmpty);
    });

    testWidgets('si el papel falla, se dice y no se abre el diálogo', (WidgetTester t) async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[]);
      await abrir(t, guardador: guardador, pdf: _PdfFalso(falla: true));
      await guardar(t);

      expect(find.textContaining('La factura está guardada'), findsOneWidget);
      expect(guardador.pasos, isEmpty);
    });

    testWidgets('dos toques abren un solo diálogo, y mientras tanto no se sale',
        (WidgetTester t) async {
      final Completer<void> dialogo = Completer<void>();
      final GuardadorFalso guardador = GuardadorFalso(<String>[])
        ..antesDeGuardar = () => dialogo.future;
      await abrir(t, guardador: guardador);
      final VoidCallback tocar = boton(t, find.text('Guardar el PDF')).onPressed!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(guardador.pasos, <String>['guardar']);
      expect(boton(t, find.text('Guardar el PDF')).onPressed, isNull);
      expect(boton(t, find.text('Compartir el documento')).onPressed, isNull);
      expect(boton(t, find.text('Corregir factura')).onPressed, isNull);
      expect(boton(t, find.text('Anular factura')).onPressed, isNull);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Guardar el PDF'), findsOneWidget);
      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Se está guardando: espere a que termine.'), findsOneWidget);

      dialogo.complete();
      await t.pumpAndSettle();
      expect(boton(t, find.text('Corregir factura')).onPressed, isNotNull);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Guardar el PDF'), findsNothing);
    });

    testWidgets('con el diálogo abierto tampoco se abona', (WidgetTester t) async {
      final Completer<void> dialogo = Completer<void>();
      final GuardadorFalso guardador = GuardadorFalso(<String>[])
        ..antesDeGuardar = () => dialogo.future;
      await _conTamano(t, _alta);
      await t.pumpWidget(_pantalla(
        sesion: _rafael,
        documentos: _Documentos(<ResumenDeFactura>[
          _resumen(8001, '2026-09-04', estado: EstadoDeFactura.fiada),
        ])..detalle = _facturaFiada(),
        cuentas: _Cuentas()..deber(facturaId: 'f1', monto: 45000),
        guardador: guardador,
        clientes: <Cliente>[
          Cliente(id: 'c-ana', codigo: const CodigoCliente(7), nombre: 'Ana Pérez', creadoEn: _ahora),
        ],
      ));
      await t.pumpAndSettle();
      await t.tap(find.text('F-8001'));
      await t.pumpAndSettle();
      await guardar(t);

      expect(guardador.pasos, <String>['guardar']);
      expect(boton(t, find.text('Registrar abono')).onPressed, isNull);
      dialogo.complete();
      await t.pumpAndSettle();
      expect(boton(t, find.text('Registrar abono')).onPressed, isNotNull);
    });

    testWidgets('en la computadora dice «Ver el documento»', (WidgetTester t) async {
      await abrir(t, guardador: GuardadorFalso(<String>[]));

      expect(find.text('Ver el documento'), findsOneWidget);
      expect(find.text('Compartir el documento'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('con la letra al doble y 320 px, los dos botones se tocan',
        (WidgetTester t) async {
      await letrasDeVerdad(t);
      final GuardadorFalso guardador = GuardadorFalso(<String>[]);
      await abrir(t, guardador: guardador);
      ventanaChica(t);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text('Guardar el PDF'), 200,
          scrollable: find.byType(Scrollable).last);
      await guardar(t);

      expect(guardador.nombre, 'F-8001.pdf');
      expect(find.text('Compartir el documento').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
