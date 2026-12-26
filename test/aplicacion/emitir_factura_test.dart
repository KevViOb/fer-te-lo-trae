import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/compartir_documento.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/documento_emitido.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/fallos_de_emision.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/producir_papel.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/compartidor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/emisor_comprobante.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/credito/confirmacion_de_fiado.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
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

import 'dobles.dart';

/// Las 15:00 y no las 22:30.
final DateTime _ahora = DateTime.utc(2026, 8, 24, 15, 0);

/// Anota el orden en que ocurre cada paso, que es lo que hay que verificar.
class _Diario {
  final List<String> pasos = <String>[];
}

/// El doble de las cuentas por cobrar.
class _CuentasFalsas implements RepositorioCuentasPorCobrar {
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
  _CuentasFalsas(this._diario, {this.fallaAlAbrir = false, this.deudaPrevia = Colones.cero});

  final _Diario _diario;
  final bool fallaAlAbrir;

  /// Lo que este cliente ya debía antes de esta venta.
  final Colones deudaPrevia;

  final List<CuentaPorCobrar> abiertas = <CuentaPorCobrar>[];

  /// Los identificadores por los que se preguntó el saldo, en orden.
  final List<String> consultados = <String>[];

  @override
  Future<void> anular(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('emitir no anula cuentas');

  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async {
    _diario.pasos.add('abrir cuenta por cobrar');
    if (fallaAlAbrir) {
      throw StateError('falla al abrir la cuenta por cobrar');
    }
    abiertas.add(cuenta);
  }

  @override
  Future<Colones> saldoDe(String clienteId) async {
    _diario.pasos.add('consultar saldo del cliente');
    consultados.add(clienteId);
    return deudaPrevia;
  }
}

class _MotorFalso implements MotorTransaccional {
  _MotorFalso(this._diario, {this.fallaAlConfirmar = false});

  final _Diario _diario;
  final bool fallaAlConfirmar;
  int transaccionesAbiertas = 0;

  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) async {
    transaccionesAbiertas++;
    _diario.pasos.add('abre transacción');
    try {
      final T resultado = await trabajo('contexto-de-prueba');
      if (fallaAlConfirmar) {
        throw StateError('la transacción falló al confirmar');
      }
      _diario.pasos.add('confirma');
      return resultado;
    } catch (_) {
      _diario.pasos.add('deshace');
      rethrow;
    }
  }
}

class _SecuenciaFalsa implements SecuenciaDeDocumentos {
  _SecuenciaFalsa(this._diario, {this.estadoDelTramo = const Holgado(4998)});

  final _Diario _diario;
  final EstadoDeTramo estadoDelTramo;

  int entregados = 0;

  /// Cuántas veces se consultó el estado.
  int consultasDeEstado = 0;

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {}

  @override
  Future<EstadoDeTramo> estado(SerieDeNumeracion serie, {UnidadDeTrabajo? uow}) async {
    consultasDeEstado++;
    _diario.pasos.add('consulta estado');
    return estadoDelTramo;
  }

  @override
  Future<ResultadoDeNumeracion> siguiente(
    SerieDeNumeracion serie,
    UnidadDeTrabajo uow,
  ) async {
    _diario.pasos.add('pide número');
    if (estadoDelTramo is Agotado) {
      return const TramoAgotadoDelTodo(
        'El tramo de números de este equipo se agotó. Contacte a quien le da soporte.',
      );
    }
    entregados++;
    return NumeroAsignado(
      numero: NumeroDeDocumento(serie: serie, valor: 8000 + entregados),
      estado: estadoDelTramo,
    );
  }

  @override
  Future<void> adelantarHasta(SerieDeNumeracion serie, int numero, UnidadDeTrabajo uow) async {}
}

class _RepositorioFalso implements RepositorioDocumentos {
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

  _RepositorioFalso(this._diario, {this.fallaAlGuardar = false});

  final _Diario _diario;
  final bool fallaAlGuardar;
  final List<Factura> guardadas = <Factura>[];

  @override
  Future<void> guardar(Documento factura, UnidadDeTrabajo uow) async {
    _diario.pasos.add('guarda documento');
    if (fallaAlGuardar) {
      throw StateError('no se pudo guardar');
    }
    guardadas.add(factura as Factura);
  }

  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');

  @override
  Future<Cotizacion?> cotizacionPorId(String id) =>
      throw UnimplementedError('este doble no lee cotizaciones');

  @override
  Future<Factura?> porId(String id) async =>
      guardadas.where((Factura f) => f.id == id).firstOrNull;

  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) =>
      throw UnimplementedError('este doble no busca la factura de una cotizacion');

  /// Qué cotizaciones se marcaron, y en qué orden respecto del guardado.
  final List<String> marcadas = <String>[];
  bool fallaAlMarcar = false;

  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) =>
      throw UnimplementedError('este doble no cuenta conversiones');

  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) async {
    _diario.pasos.add('marca convertida');
    if (fallaAlMarcar) {
      throw StateError('no se pudo marcar');
    }
    marcadas.add(cotizacionId);
  }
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
  _PdfFalso(this._diario, {this.falla = false});

  final _Diario _diario;
  final bool falla;
  final List<Documento> generados = <Documento>[];

  /// El cliente con que se pidió cada papel.
  final List<ClienteImpreso?> clientesDelPapel = <ClienteImpreso?>[];

  @override
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) async {
    _diario.pasos.add('genera PDF');
    clientesDelPapel.add(cliente);
    if (falla) {
      throw StateError('no se pudo producir el documento');
    }
    generados.add(documento);
    return Uint8List.fromList(<int>[37, 80, 68, 70]);
  }
}

/// Falla al producir el documento, después de que la venta quedó registrada.
class _EmisorQueFalla implements EmisorComprobante {
  @override
  Future<void> darPorEmitida(Factura factura) async {
    throw StateError('la autoridad rechazo el comprobante');
  }
}

class _EmisorFalso implements EmisorComprobante {
  _EmisorFalso(this._diario);

  final _Diario _diario;
  final List<Factura> emitidas = <Factura>[];

  @override
  Future<void> darPorEmitida(Factura factura) async {
    _diario.pasos.add('da por emitida');
    emitidas.add(factura);
  }
}

class _EmisorDeOtraAutoridad implements EmisorComprobante {
  final List<String> numerosDeclarados = <String>[];

  @override
  Future<void> darPorEmitida(Factura factura) async {
    numerosDeclarados.add(factura.numero.presentado);
  }
}

class _CompartidorFalso implements CompartidorDeArchivo {
  final List<String> compartidos = <String>[];
  bool respuesta = true;

  @override
  Future<bool> compartirPdf(Uint8List bytes, String nombre) async {
    compartidos.add(nombre);
    return respuesta;
  }
}

ControlDeAcceso _control() => ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    );

const Sesion _sesionDeRafael = Sesion(
  idUsuario: 'id-rafael',
  nombre: 'rafael',
  rol: Rol.propietario,
);

const Sesion _sesionDeGabriela = Sesion(
  idUsuario: 'id-gabriela',
  nombre: 'gabriela',
  rol: Rol.colaboradora,
);

const Sesion _sesionDeSoporte = Sesion(
  idUsuario: 'id-soporte',
  nombre: 'soporte',
  rol: Rol.soporte,
);

Future<Permiso> _autorizar(Sesion sesion, Accion accion) =>
    _control().autorizar(sesion, accion);

Future<PermisoSimple> _permisoDeEmision(Sesion sesion) async =>
    await _autorizar(sesion, Accion.emitirFacturaYCotizacion) as PermisoSimple;

Future<PermisoSimple> _permisoDeFiado(Sesion sesion) async =>
    await _autorizar(sesion, Accion.registrarVentaFiada) as PermisoSimple;

BorradorDeFactura _cobrado(BorradorDeFactura borrador) {
  if (borrador.total == Colones.cero) {
    return borrador;
  }
  return borrador
    ..agregarPago(
      PagoElectronico(
        id: 'p-${borrador.total.monto}',
        monto: borrador.total,
        fechaHora: DateTime.utc(2026, 8, 31, 15, 30),
        canal: CanalElectronico.sinpe,
      ),
    );
}

BorradorDeFactura _borradorConTresLineas() => BorradorDeFactura()
  ..agregar(
    LineaProducto(
      id: 'l-1',
      orden: 0,
      descripcion: 'Tenis',
      cantidad: 1,
      precioUnitario: Colones.de(30000),
      descuento: const SinDescuento(),
    ),
  )
  ..agregar(
    LineaProducto(
      id: 'l-2',
      orden: 0,
      descripcion: 'Sudadera',
      cantidad: 1,
      precioUnitario: Colones.de(23000),
      descuento: const SinDescuento(),
    ),
  )
  ..agregar(
    LineaServicio(
      id: 'l-3',
      orden: 0,
      descripcion: 'Arreglo de ruedo',
      cantidad: 1,
      precioUnitario: Colones.de(10000),
      descuento: const SinDescuento(),
    ),
  );

class _Escenario {
  _Escenario({
    EstadoDeTramo estadoDelTramo = const Holgado(4998),
    bool fallaAlConfirmar = false,
    bool fallaAlGuardar = false,
    bool pdfFalla = false,
    bool fallaAlAbrirLaCuenta = false,
    Colones deudaPrevia = Colones.cero,
    EmisorComprobante? emisor,
    Iterable<Cliente>? clientes,
  }) : diario = _Diario() {
    padron = _Clientes(
      clientes ??
          <Cliente>[
            for (final (String id, int codigo) in <(String, int)>[
              ('id-cliente', 1),
              ('id-otro-cliente', 2),
              ('c-7', 7),
            ])
              Cliente(
                id: id,
                codigo: CodigoCliente(codigo),
                nombre: 'Cliente $id',
                creadoEn: _ahora,
              ),
          ],
    );
    secuencia = _SecuenciaFalsa(diario, estadoDelTramo: estadoDelTramo);
    repositorio = _RepositorioFalso(diario, fallaAlGuardar: fallaAlGuardar);
    motor = _MotorFalso(diario, fallaAlConfirmar: fallaAlConfirmar);
    pdf = _PdfFalso(diario, falla: pdfFalla);
    emisorFalso = _EmisorFalso(diario);
    compartidor = _CompartidorFalso();
    cuentas = _CuentasFalsas(
      diario,
      fallaAlAbrir: fallaAlAbrirLaCuenta,
      deudaPrevia: deudaPrevia,
    );
    caso = EmitirFactura(
      documentos: repositorio,
      cuentas: cuentas,
      secuencias: secuencia,
      ejecutor: EjecutorDeTransacciones(motor),
      pdf: pdf,
      clientes: padron,
      emisor: emisor ?? emisorFalso,
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
    );
    compartirDocumento = CompartirDocumento(compartidor);
  }

  final _Diario diario;
  late final _SecuenciaFalsa secuencia;
  late final _RepositorioFalso repositorio;
  late final _CuentasFalsas cuentas;
  late final _MotorFalso motor;
  late final _PdfFalso pdf;
  late final _Clientes padron;
  late final _EmisorFalso emisorFalso;
  late final _CompartidorFalso compartidor;
  late final EmitirFactura caso;
  late final CompartirDocumento compartirDocumento;

  Future<DocumentoEmitido> emitir({
    PermisoSimple? permiso,
    BorradorDeFactura? borrador,
    String idUsuario = 'id-rafael',
    Cotizacion? origen,
  }) async =>
      caso.ejecutar(
        permiso: permiso ?? await _permisoDeEmision(_sesionDeRafael),
        idUsuario: idUsuario,
        dispositivoId: 'd-computadora',
        borrador: _cobrado(borrador ?? _borradorConTresLineas()),
        origen: origen,
      );

  /// Emite una venta fiada.
  Future<DocumentoEmitido> emitirFiada({
    Sesion sesion = _sesionDeRafael,
    String? clienteId = 'id-cliente',
    int? abonaAntes,
    PermisoSimple? permisoDeFiado,
    bool conPermisoDeFiado = true,
    ConfirmacionDeFiado? confirmacionDeFiado,
  }) async {
    final BorradorDeFactura borrador = _borradorConTresLineas()..clienteId = clienteId;
    if (abonaAntes != null) {
      borrador.agregarPago(
        PagoElectronico(
          id: 'p-abono',
          monto: Colones.de(abonaAntes),
          fechaHora: DateTime.utc(2026, 8, 31, 15, 30),
          canal: CanalElectronico.sinpe,
        ),
      );
    }
    borrador.marcarFiada(fiada: true);

    return caso.ejecutar(
      permiso: await _permisoDeEmision(sesion),
      idUsuario: sesion.idUsuario,
      dispositivoId: 'd-computadora',
      borrador: borrador,
      permisoDeFiado: conPermisoDeFiado
          ? (permisoDeFiado ?? await _permisoDeFiado(sesion))
          : null,
      confirmacionDeFiado: confirmacionDeFiado,
    );
  }
}

void main() {
  group('EmitirFactura — la venta fiada', () {
    test('R3 · fiar el total abre la cuenta por el total, contra esa factura', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitirFiada();

      expect(e.cuentas.abiertas, hasLength(1));
      final CuentaPorCobrar cuenta = e.cuentas.abiertas.single;
      expect(cuenta.montoOriginal, Colones.de(63000));
      expect(cuenta.documentoId, emitida.documento.id);
      expect(cuenta.clienteId, 'id-cliente');
      expect(cuenta.estado, EstadoDeCuenta.abierta);
    });

    test('R3 · fiar una parte abre la cuenta por el faltante, no por el total', () async {
      final _Escenario e = _Escenario();

      await e.emitirFiada(abonaAntes: 20000);

      expect(e.cuentas.abiertas.single.montoOriginal, Colones.de(43000));
    });

    test('la factura queda fiada y no pagada', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitirFiada();

      expect((emitida.documento as Factura).estado, EstadoDeFactura.fiada);
    });

    test('sin fiar, la factura sigue quedando pagada y no se abre ninguna cuenta', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitir();

      expect((emitida.documento as Factura).estado, EstadoDeFactura.pagada);
      expect(e.cuentas.abiertas, isEmpty);
    });

    test('marcar el fiado y después pagar todo deja la venta pagada, sin cuenta', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitirFiada(abonaAntes: 63000);

      expect((emitida.documento as Factura).estado, EstadoDeFactura.pagada);
      expect(e.cuentas.abiertas, isEmpty);
    });

    test('R2 · fiar sin cliente se rechaza, y no llega a pedir número', () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.emitirFiada(clienteId: null),
        throwsA(isA<FiadoSinCliente>().having(
          (FiadoSinCliente f) => f.motivo,
          'dice qué hacer en su lugar',
          contains('elegir a quién se le fía'),
        )),
      );
      expect(e.diario.pasos, isEmpty);
      expect(e.cuentas.abiertas, isEmpty);
    });

    test('la cuenta se abre adentro de la transacción, después de guardar', () async {
      final _Escenario e = _Escenario();

      await e.emitirFiada();

      expect(e.diario.pasos, <String>[
        'consultar saldo del cliente',
        'abre transacción',
        'pide número',
        'guarda documento',
        'abrir cuenta por cobrar',
        'confirma',
        'da por emitida',
        'genera PDF',
      ]);
    });

    test('si la cuenta no se puede abrir, la venta tampoco queda', () async {
      final _Escenario e = _Escenario(fallaAlAbrirLaCuenta: true);

      await expectLater(e.emitirFiada(), throwsA(isA<StateError>()));

      expect(e.diario.pasos, isNot(contains('confirma')));
      expect(e.cuentas.abiertas, isEmpty);
    });
  });

  group('EmitirFactura — el permiso del fiado', () {
    test('fiar sin el permiso de su fila se rechaza antes de cualquier efecto', () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.emitirFiada(conPermisoDeFiado: false),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(e.diario.pasos, isEmpty);
    });

    test('el permiso de emitir no sirve para fiar, aunque sea del mismo usuario', () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.emitirFiada(permisoDeFiado: await _permisoDeEmision(_sesionDeRafael)),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(e.diario.pasos, isEmpty);
    });

    test('la colaboradora puede fiar', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitirFiada(sesion: _sesionDeGabriela);

      expect((emitida.documento as Factura).estado, EstadoDeFactura.fiada);
      expect(e.cuentas.abiertas, hasLength(1));
    });

    test('soporte no puede fiar', () async {
      expect(
        await _autorizar(_sesionDeSoporte, Accion.registrarVentaFiada),
        isA<Denegado>(),
      );
    });

    test('la colaboradora no puede registrar abonos: la fila se abrió, no se copió', () async {
      expect(
        await _autorizar(_sesionDeGabriela, Accion.registrarAbonos),
        isA<Denegado>(),
      );
    });
  });

  group('EmitirFactura — la deuda previa', () {
    test('R4 · fiarle a quien ya debe, sin confirmar, se rechaza con el saldo adentro', () async {
      final _Escenario e = _Escenario(deudaPrevia: Colones.de(45000));

      await expectLater(
        e.emitirFiada(),
        throwsA(
          isA<FiadoConDeudaPrevia>().having(
            (FiadoConDeudaPrevia f) => f.saldoPrevio,
            'saldoPrevio',
            Colones.de(45000),
          ),
        ),
      );
    });

    test('R4 · el rechazo llega SIN haber pedido número ni abierto la transacción', () async {
      final _Escenario e = _Escenario(deudaPrevia: Colones.de(45000));

      await expectLater(e.emitirFiada(), throwsA(isA<FiadoConDeudaPrevia>()));

      expect(e.diario.pasos, <String>['consultar saldo del cliente']);
      expect(e.repositorio.guardadas, isEmpty);
      expect(e.cuentas.abiertas, isEmpty);
    });

    test('la consulta ocurre ANTES de abrir la transacción, no adentro', () async {
      final _Escenario e = _Escenario(deudaPrevia: Colones.de(20000));

      await e.emitirFiada(confirmacionDeFiado: ConfirmacionDeFiado(Colones.de(20000)));

      expect(
        e.diario.pasos.indexOf('consultar saldo del cliente'),
        lessThan(e.diario.pasos.indexOf('abre transacción')),
      );
    });

    test('con la confirmación puesta, la segunda cuenta se crea con normalidad', () async {
      final _Escenario e = _Escenario(deudaPrevia: Colones.de(45000));

      final DocumentoEmitido emitida = await e.emitirFiada(
        confirmacionDeFiado: ConfirmacionDeFiado(Colones.de(45000)),
      );

      expect((emitida.documento as Factura).estado, EstadoDeFactura.fiada);
      expect(e.cuentas.abiertas, hasLength(1));
      expect(e.cuentas.abiertas.single.clienteId, 'id-cliente');
    });

    test('sin deuda previa no se rechaza nada, y no hace falta confirmar', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitirFiada();

      expect((emitida.documento as Factura).estado, EstadoDeFactura.fiada);
      expect(e.cuentas.consultados, <String>['id-cliente']);
    });

    test('una confirmación vieja no sirve: el saldo cambió entre el aviso y la emisión', () async {
      final _Escenario e = _Escenario(deudaPrevia: Colones.de(80000));

      await expectLater(
        e.emitirFiada(confirmacionDeFiado: ConfirmacionDeFiado(Colones.de(45000))),
        throwsA(
          isA<FiadoConDeudaPrevia>().having(
            (FiadoConDeudaPrevia f) => f.saldoPrevio,
            'saldoPrevio',
            Colones.de(80000),
          ),
        ),
      );
    });

    test('se pregunta por el cliente de esta venta y una sola vez', () async {
      final _Escenario e = _Escenario(deudaPrevia: Colones.de(3000));

      await e.emitirFiada(
        clienteId: 'id-otro-cliente',
        confirmacionDeFiado: ConfirmacionDeFiado(Colones.de(3000)),
      );

      expect(e.cuentas.consultados, <String>['id-otro-cliente']);
    });

    test('sin fiar NO se consulta el saldo: no hay nada que advertir', () async {
      final _Escenario e = _Escenario(deudaPrevia: Colones.de(45000));

      await e.emitir();

      expect(e.cuentas.consultados, isEmpty);
    });

    test('con el fiado marcado pero pagado entero, tampoco se consulta', () async {
      final _Escenario e = _Escenario(deudaPrevia: Colones.de(45000));

      final DocumentoEmitido emitida = await e.emitirFiada(abonaAntes: 63000);

      expect((emitida.documento as Factura).estado, EstadoDeFactura.pagada);
      expect(e.cuentas.consultados, isEmpty);
      expect(e.cuentas.abiertas, isEmpty);
    });

    test('sin cliente gana la R2, y la consulta no llega a hacerse', () async {
      final _Escenario e = _Escenario(deudaPrevia: Colones.de(45000));

      await expectLater(
        e.emitirFiada(clienteId: null),
        throwsA(isA<FiadoSinCliente>()),
      );
      expect(e.cuentas.consultados, isEmpty);
    });
  });

  group('EmitirFactura — el camino que funciona', () {
    test('guarda la factura con su número, su total y sus líneas', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitir();

      expect(emitida.documento.numero.presentado, 'F-8001');
      expect(emitida.documento.total, Colones.de(63000));
      expect(emitida.documento.lineas, hasLength(3));
      expect(e.repositorio.guardadas, hasLength(1));
    });

    test('el día contable se resuelve al emitir y queda guardado', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitir();

      expect((emitida.documento as Factura).diaContable.texto, '2026-08-24');
      expect(emitida.documento.fechaHora, _ahora);
    });

    test('produce el PDF del documento que guardó', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitir();

      expect(emitida.pdf, isNotEmpty);
      expect(e.pdf.generados.single.id, emitida.documento.id);
    });

    test('el número y el guardado van adentro; el emisor y el PDF, afuera', () async {
      final _Escenario e = _Escenario();

      await e.emitir();

      expect(e.diario.pasos, <String>[
        'abre transacción',
        'pide número',
        'guarda documento',
        'confirma',
        'da por emitida',
        'genera PDF',
      ]);
    });

    test('abre una sola transacción', () async {
      final _Escenario e = _Escenario();

      await e.emitir();

      expect(e.motor.transaccionesAbiertas, 1);
    });
  });

  group('EmitirFactura — el permiso', () {
    test('la colaboradora también puede emitir', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitir(
        permiso: await _permisoDeEmision(_sesionDeGabriela),
        idUsuario: 'id-gabriela',
      );

      expect(emitida.documento.usuarioId, 'id-gabriela');
    });

    test('soporte no puede emitir: no obtiene permiso', () async {
      final Permiso permiso = await _autorizar(
        _sesionDeSoporte,
        Accion.emitirFacturaYCotizacion,
      );

      expect(permiso, isA<Denegado>());
    });

    test('un permiso de otra acción se rechaza', () async {
      final _Escenario e = _Escenario();
      final PermisoSimple deOtraPuerta =
          await _autorizar(_sesionDeRafael, Accion.administrarClientes) as PermisoSimple;

      await expectLater(
        e.emitir(permiso: deOtraPuerta),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('un permiso otorgado a otra persona se rechaza', () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.emitir(
          permiso: await _permisoDeEmision(_sesionDeRafael),
          idUsuario: 'id-gabriela',
        ),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('el rechazo ocurre sin abrir transacción ni tocar el consecutivo', () async {
      final _Escenario e = _Escenario();
      final PermisoSimple deOtraPuerta =
          await _autorizar(_sesionDeRafael, Accion.administrarClientes) as PermisoSimple;

      await expectLater(
        e.emitir(permiso: deOtraPuerta),
        throwsA(isA<PermisoInvalido>()),
      );

      expect(e.motor.transaccionesAbiertas, 0);
      expect(e.secuencia.entregados, 0);
      expect(e.diario.pasos, isEmpty);
    });

    test('emitir no exige segundo factor: devuelve un permiso simple', () async {
      final Permiso permiso = await _autorizar(
        _sesionDeRafael,
        Accion.emitirFacturaYCotizacion,
      );

      expect(permiso, isA<PermisoSimple>());
      expect(permiso, isNot(isA<PermisoSensible>()));
    });
  });

  group('EmitirFactura — el borrador vacío', () {
    test('no se emite y se explica', () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.emitir(borrador: BorradorDeFactura()),
        throwsA(isA<DocumentoSinLineas>()),
      );
    });

    test('el rechazo llega sin abrir transacción ni tocar el consecutivo', () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.emitir(borrador: BorradorDeFactura()),
        throwsA(isA<DocumentoSinLineas>()),
      );

      expect(e.motor.transaccionesAbiertas, 0);
      expect(e.secuencia.entregados, 0);
    });
  });

  group('EmitirFactura — el tramo', () {
    test('por agotarse: emite igual y avisa', () async {
      final _Escenario e = _Escenario(estadoDelTramo: const PorAgotarse(87));

      final DocumentoEmitido emitida = await e.emitir();

      expect(emitida.documento.numero.presentado, 'F-8001');
      expect(emitida.convieneAvisar, isTrue);
    });

    test('holgado: emite y no avisa', () async {
      final _Escenario e = _Escenario();

      expect((await e.emitir()).convieneAvisar, isFalse);
    });

    test('agotado: no emite', () async {
      final _Escenario e = _Escenario(estadoDelTramo: const Agotado());

      await expectLater(e.emitir(), throwsA(isA<SinNumerosDisponibles>()));
      expect(e.repositorio.guardadas, isEmpty);
    });

    test('agotado: el motivo es el de la historia y no promete ampliar', () async {
      final _Escenario e = _Escenario(estadoDelTramo: const Agotado());

      await expectLater(
        e.emitir(),
        throwsA(
          isA<SinNumerosDisponibles>().having(
            (SinNumerosDisponibles ex) => ex.motivo,
            'motivo',
            allOf(contains('soporte'), isNot(contains('ampliar'))),
          ),
        ),
      );
    });

    test('agotado: la transacción se deshace y no queda PDF', () async {
      final _Escenario e = _Escenario(estadoDelTramo: const Agotado());

      await expectLater(e.emitir(), throwsA(isA<SinNumerosDisponibles>()));

      expect(e.diario.pasos, contains('deshace'));
      expect(e.diario.pasos, isNot(contains('genera PDF')));
      expect(e.pdf.generados, isEmpty);
    });
  });

  group('EmitirFactura — no se consulta el estado adentro', () {
    test('emitir no consulta el estado del tramo ni una sola vez', () async {
      final _Escenario e = _Escenario(estadoDelTramo: const PorAgotarse(87));

      final DocumentoEmitido emitida = await e.emitir();

      expect(emitida.convieneAvisar, isTrue);
      expect(e.secuencia.consultasDeEstado, 0);
      expect(e.diario.pasos, isNot(contains('consulta estado')));
    });

    test('el aviso sale del mismo pedido que entregó el número', () async {
      final _Escenario e = _Escenario(estadoDelTramo: const PorAgotarse(3));

      final DocumentoEmitido emitida = await e.emitir();

      expect(emitida.convieneAvisar, isTrue);
      expect(e.secuencia.entregados, 1);
      expect(e.secuencia.consultasDeEstado, 0);
    });
  });

  group('EmitirFactura — si algo falla, no queda nada', () {
    test('falla al guardar: la transacción se deshace', () async {
      final _Escenario e = _Escenario(fallaAlGuardar: true);

      await expectLater(e.emitir(), throwsA(isA<StateError>()));

      expect(e.diario.pasos, contains('deshace'));
      expect(e.diario.pasos, isNot(contains('confirma')));
      expect(e.repositorio.guardadas, isEmpty);
    });

    test('falla al confirmar: no se da por emitida ni se genera el PDF', () async {
      final _Escenario e = _Escenario(fallaAlConfirmar: true);

      await expectLater(e.emitir(), throwsA(isA<StateError>()));

      expect(e.diario.pasos, contains('deshace'));
      expect(e.emisorFalso.emitidas, isEmpty);
      expect(e.pdf.generados, isEmpty);
    });

    test('el PDF se genera después de confirmar, no antes', () async {
      final _Escenario e = _Escenario();

      await e.emitir();

      expect(
        e.diario.pasos.indexOf('genera PDF'),
        greaterThan(e.diario.pasos.indexOf('confirma')),
      );
    });
  });

  group('si falla DESPUÉS de confirmar, la venta ya está registrada', () {
    test('el fallo del PDF no se confunde con un fallo de la emisión', () async {
      final _Escenario e = _Escenario(pdfFalla: true);

      await expectLater(
        e.emitir(),
        throwsA(isA<DocumentoNoProducido>()),
      );
    });

    test('la excepción trae la factura, para poder decir cuál quedó emitida', () async {
      final _Escenario e = _Escenario(pdfFalla: true);

      await expectLater(
        e.emitir(),
        throwsA(
          isA<DocumentoNoProducido>().having(
            (DocumentoNoProducido ex) => ex.documento.numero.presentado,
            'la factura emitida',
            'F-8001',
          ),
        ),
      );
    });

    test('la venta quedó guardada y el número consumido: no hay que reintentar', () async {
      final _Escenario e = _Escenario(pdfFalla: true);

      await expectLater(e.emitir(), throwsA(isA<DocumentoNoProducido>()));

      expect(e.repositorio.guardadas, hasLength(1));
      expect(e.secuencia.entregados, 1);
      expect(e.diario.pasos, contains('confirma'));
      expect(e.diario.pasos, isNot(contains('deshace')));
    });

    test('un fallo del emisor se trata igual', () async {
      final _Escenario e = _Escenario(emisor: _EmisorQueFalla());

      await expectLater(e.emitir(), throwsA(isA<DocumentoNoProducido>()));
      expect(e.repositorio.guardadas, hasLength(1));
    });
  });

  group('EmitirFactura — el cliente', () {
    test('sin cliente se emite igual', () async {
      final _Escenario e = _Escenario();

      expect((await e.emitir()).documento.clienteId, isNull);
    });

    test('con cliente, la factura queda vinculada', () async {
      final _Escenario e = _Escenario();
      final BorradorDeFactura borrador = _borradorConTresLineas()..clienteId = 'c-7';

      expect((await e.emitir(borrador: borrador)).documento.clienteId, 'c-7');
    });

    test('con cliente, el papel recibe su código y su nombre', () async {
      final _Escenario e = _Escenario(
        clientes: <Cliente>[
          Cliente(
            id: 'c-7',
            codigo: const CodigoCliente(7),
            nombre: 'Ana Pérez',
            creadoEn: _ahora,
          ),
        ],
      );
      final BorradorDeFactura borrador = _borradorConTresLineas()..clienteId = 'c-7';

      await e.emitir(borrador: borrador);

      final ClienteImpreso? impreso = e.pdf.clientesDelPapel.single;
      expect(impreso, isNotNull, reason: 'Una venta con cliente tiene que nombrarlo en el papel.');
      expect(impreso!.nombre, 'Ana Pérez');
      expect(impreso.codigo, '0007');
    });

    test('con un cliente que este equipo no tiene, la venta queda y el papel no sale',
        () async {
      final _Escenario e = _Escenario(clientes: const <Cliente>[]);
      final BorradorDeFactura borrador = _borradorConTresLineas()..clienteId = 'c-7';

      await expectLater(
        e.emitir(borrador: borrador),
        throwsA(
          isA<DocumentoNoProducido>().having(
            (DocumentoNoProducido fallo) => fallo.causa,
            'causa',
            isA<ClienteAusente>(),
          ),
        ),
      );
      expect(e.repositorio.guardadas, hasLength(1));
      expect(e.pdf.clientesDelPapel, isEmpty, reason: 'Sin su cliente no se pide ningún papel.');
    });
  });

  group('EmitirFactura — el requisito no funcional: un emisor nuevo sin tocar el dominio', () {
    test('un emisor distinto se enchufa y recibe la factura', () async {
      final _EmisorDeOtraAutoridad otro = _EmisorDeOtraAutoridad();
      final _Escenario e = _Escenario(emisor: otro);

      final DocumentoEmitido emitida = await e.emitir();

      expect(otro.numerosDeclarados, <String>['F-8001']);
      expect(emitida.documento.numero.presentado, 'F-8001');
    });

    test('el emisor se llama después de confirmar, no dentro de la transacción', () async {
      final _Escenario e = _Escenario();

      await e.emitir();

      expect(
        e.diario.pasos.indexOf('da por emitida'),
        greaterThan(e.diario.pasos.indexOf('confirma')),
      );
    });
  });

  group('EmitirFactura — compartir', () {
    test('comparte el PDF con el número como nombre de archivo', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitir();
      await e.compartirDocumento.ejecutar(emitida);

      expect(e.compartidor.compartidos, <String>['F-8001.pdf']);
    });

    test('si la persona cierra el selector, no es un error', () async {
      final _Escenario e = _Escenario();
      e.compartidor.respuesta = false;

      final DocumentoEmitido emitida = await e.emitir();

      expect(await e.compartirDocumento.ejecutar(emitida), isFalse);
    });

    test('emitir no comparte por su cuenta', () async {
      final _Escenario e = _Escenario();

      await e.emitir();

      expect(e.compartidor.compartidos, isEmpty);
    });
  });

  group('convertida desde una cotización', () {
    Cotizacion origen() => Cotizacion(
          id: 'c-1',
          numero: const NumeroDeDocumento(
            serie: SerieDeNumeracion.cotizaciones,
            valor: 8000,
          ),
          fechaHora: _ahora,
          clienteId: null,
          usuarioId: 'id-rafael',
          dispositivoId: 'd-computadora',
          lineas: <LineaDocumento>[
            LineaProducto(
              id: 'lc-1',
              orden: 1,
              descripcion: 'Tenis',
              cantidad: 1,
              precioUnitario: Colones.de(30000),
              descuento: const SinDescuento(),
            ),
          ],
          descuentoTotal: const SinDescuento(),
          venceEl: Vencimiento.leido(DateTime.utc(2026, 9, 6)),
          estado: EstadoDeCotizacion.vigente,
        );

    test('la factura queda enlazada a la cotización que la originó', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitir(origen: origen());

      expect((emitida.documento as Factura).cotizacionOrigenId, 'c-1');
      expect(e.repositorio.guardadas.single.cotizacionOrigenId, 'c-1');
    });

    test('y la cotización queda marcada como convertida', () async {
      final _Escenario e = _Escenario();

      await e.emitir(origen: origen());

      expect(e.repositorio.marcadas, <String>['c-1']);
    });

    test('las dos mitades ocurren dentro de la transacción, antes de confirmar', () async {
      final _Escenario e = _Escenario();

      await e.emitir(origen: origen());

      final int guarda = e.diario.pasos.indexOf('guarda documento');
      final int marca = e.diario.pasos.indexOf('marca convertida');
      final int confirma = e.diario.pasos.indexOf('confirma');

      expect(guarda, greaterThan(-1));
      expect(marca, greaterThan(guarda));
      expect(confirma, greaterThan(marca));
    });

    test('si marcar falla, no queda la factura ni se confirma', () async {
      final _Escenario e = _Escenario();
      e.repositorio.fallaAlMarcar = true;

      await expectLater(e.emitir(origen: origen()), throwsA(isA<StateError>()));

      expect(e.diario.pasos, contains('deshace'));
      expect(e.diario.pasos, isNot(contains('confirma')));
    });

    test('sin origen, no se marca nada y el enlace queda nulo', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitir();

      expect((emitida.documento as Factura).cotizacionOrigenId, isNull);
      expect(e.repositorio.marcadas, isEmpty);
      expect(e.diario.pasos, isNot(contains('marca convertida')));
    });

    test('la factura convertida lleva el día contable del día en que se convierte', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitir(origen: origen());

      expect((emitida.documento as Factura).diaContable.texto, '2026-08-24');
    });
  });
}
