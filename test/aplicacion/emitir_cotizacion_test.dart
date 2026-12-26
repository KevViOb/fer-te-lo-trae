import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/documento_emitido.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_cotizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/fallos_de_emision.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/producir_papel.dart';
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
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/confirmacion_de_descuentos.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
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

import '../arquitectura/sin_comentarios.dart';
import 'dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 9, 3, 15, 30);

class _MotorDirecto implements MotorTransaccional {
  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) =>
      trabajo('sin base');
}

class _Secuencias implements SecuenciaDeDocumentos {
  final List<SerieDeNumeracion> pedidas = <SerieDeNumeracion>[];
  int entregados = 0;
  EstadoDeTramo estadoDelTramo = const Holgado(4998);

  @override
  Future<void> iniciar(Object bloque, UnidadDeTrabajo uow) async {}

  @override
  Future<EstadoDeTramo> estado(SerieDeNumeracion serie, {UnidadDeTrabajo? uow}) async =>
      estadoDelTramo;

  @override
  Future<ResultadoDeNumeracion> siguiente(
    SerieDeNumeracion serie,
    UnidadDeTrabajo uow,
  ) async {
    pedidas.add(serie);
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

  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca facturas como pagadas');

  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula facturas');
  final List<Documento> guardados = <Documento>[];

  @override
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow) async =>
      guardados.add(documento);

  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');

  @override
  Future<Cotizacion?> cotizacionPorId(String id) =>
      throw UnimplementedError('este doble no lee cotizaciones');

  @override
  Future<Factura?> porId(String id) async => null;

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista');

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

class _Pdf implements GeneradorPDF {
  _Pdf({this.falla = false});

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
    clientesDelPapel.add(cliente);
    if (falla) {
      throw StateError('no se pudo producir el documento');
    }
    generados.add(documento);
    return Uint8List.fromList(<int>[37, 80, 68, 70]);
  }
}

const Sesion _rafael = Sesion(
  idUsuario: 'id-rafael',
  nombre: 'rafael',
  rol: Rol.propietario,
);

const Sesion _soporte = Sesion(
  idUsuario: 'id-soporte',
  nombre: 'soporte',
  rol: Rol.soporte,
);

ControlDeAcceso _control() => ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    );

Future<Permiso> _autorizar(Sesion sesion) =>
    _control().autorizar(sesion, Accion.emitirFacturaYCotizacion);

BorradorDeCotizacion _borrador({DateTime? vence}) => BorradorDeCotizacion(
      venceEl: vence == null
          ? Vencimiento.porOmision(_ahora)
          : Vencimiento.el(vence, desde: _ahora),
    )..agregar(
        LineaProducto(
          id: 'l-1',
          orden: 0,
          descripcion: 'Tenis',
          cantidad: 1,
          precioUnitario: Colones.de(30000),
          descuento: const SinDescuento(),
        ),
      );

class _Escenario {
  _Escenario({
    bool pdfFalla = false,
    EstadoDeTramo? tramo,
    Iterable<Cliente> clientes = const <Cliente>[],
  }) {
    if (tramo != null) {
      secuencias.estadoDelTramo = tramo;
    }
    pdf = _Pdf(falla: pdfFalla);
    caso = EmitirCotizacion(
      documentos: documentos,
      secuencias: secuencias,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      pdf: pdf,
      clientes: _Clientes(clientes),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
    );
  }

  final _Secuencias secuencias = _Secuencias();
  final _Documentos documentos = _Documentos();
  late final _Pdf pdf;
  late final EmitirCotizacion caso;

  Future<DocumentoEmitido> emitir({
    BorradorDeCotizacion? borrador,
    Sesion sesion = _rafael,
    ConfirmacionDeDescuentos? confirmacion,
  }) async =>
      caso.ejecutar(
        permiso: await _autorizar(sesion) as PermisoSimple,
        idUsuario: sesion.idUsuario,
        dispositivoId: 'd-computadora',
        borrador: borrador ?? _borrador(),
        confirmacion: confirmacion,
      );

  Cotizacion get guardada => documentos.guardados.single as Cotizacion;
}

void main() {
  group('el camino que funciona', () {
    test('guarda la cotización con su número, su total y sus líneas', () async {
      final _Escenario e = _Escenario();

      await e.emitir();

      expect(e.guardada.numero.presentado, 'C-8001');
      expect(e.guardada.total, Colones.de(30000));
      expect(e.guardada.lineas, hasLength(1));
    });

    test('el número sale de la serie de cotizaciones y no de la de facturas', () async {
      final _Escenario e = _Escenario();

      await e.emitir();

      expect(e.secuencias.pedidas, <SerieDeNumeracion>[SerieDeNumeracion.cotizaciones]);
    });

    test('nace vigente, y ése es el único estado que esta historia escribe', () async {
      final _Escenario e = _Escenario();

      await e.emitir();

      expect(e.guardada.estado, EstadoDeCotizacion.vigente);
    });

    test('el vencimiento del borrador viaja al documento', () async {
      final _Escenario e = _Escenario();

      await e.emitir(borrador: _borrador(vence: DateTime.utc(2026, 9, 20, 17)));

      expect(e.guardada.venceEl.cuando, DateTime.utc(2026, 9, 20, 17));
    });

    test('la fecha sale del reloj inyectado y no de la máquina', () async {
      final _Escenario e = _Escenario();

      await e.emitir();

      expect(e.guardada.fechaHora, _ahora);
    });

    test('produce el PDF del documento que guardó', () async {
      final _Escenario e = _Escenario();

      final DocumentoEmitido emitida = await e.emitir();

      expect(e.pdf.generados.single, same(e.guardada));
      expect(emitida.pdf, isNotEmpty);
    });

    test('el aviso del tramo viaja con el número, sin consultar nada', () async {
      final _Escenario e = _Escenario(tramo: const PorAgotarse(50));

      expect((await e.emitir()).convieneAvisar, isTrue);
    });
  });

  group('no pasa por el emisor de comprobantes', () {
    test('el caso de uso ni siquiera nombra el puerto', () {
      final File archivo =
          File('lib/nucleo/aplicacion/casos/emitir_cotizacion.dart');
      expect(archivo.existsSync(), isTrue, reason: 'No existe el caso de uso');

      expect(
        sinComentarios(archivo.readAsStringSync()),
        isNot(contains('EmisorComprobante')),
        reason: 'Una cotización no es un comprobante: es un precio con fecha. Ese puerto es por '
            'de un emisor electrónico futuro, y pasarle una cotización sería '
            'declarar ante la autoridad una venta que no ocurrió.',
      );
    });
  });

  group('la alerta del 40 % corre igual que en una factura', () {
    BorradorDeCotizacion conDescuentoExcesivo() =>
        _borrador()..aplicarDescuento(1, DescuentoPorcentaje(41));

    test('sin confirmar, no emite', () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.emitir(borrador: conDescuentoExcesivo()),
        throwsA(isA<DescuentosSinConfirmar>()),
      );
    });

    test('sin confirmar, tampoco pide número', () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.emitir(borrador: conDescuentoExcesivo()),
        throwsA(isA<DescuentosSinConfirmar>()),
      );

      expect(e.secuencias.pedidas, isEmpty);
      expect(e.documentos.guardados, isEmpty);
    });

    test('con la confirmación, emite con el descuento tal como se puso', () async {
      final _Escenario e = _Escenario();
      final BorradorDeCotizacion borrador = conDescuentoExcesivo();

      await e.emitir(
        borrador: borrador,
        confirmacion: ConfirmacionDeDescuentos(borrador.descuentosExcesivos),
      );

      expect(e.guardada.total, Colones.de(17700));
    });

    test('el descuento del total también dispara, sin ninguna línea rebajada', () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.emitir(borrador: _borrador()..descuentoTotal = DescuentoPorcentaje(60)),
        throwsA(isA<DescuentosSinConfirmar>()),
      );
    });
  });

  group('lo que se rechaza antes de tocar el consecutivo', () {
    test('sin permiso no emite, y el rechazo llega antes de cualquier efecto', () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.emitir(sesion: _soporte),
        throwsA(isA<TypeError>()),
      );

      expect(e.secuencias.pedidas, isEmpty);
      expect(e.documentos.guardados, isEmpty);
    });

    test('sin líneas no emite, y no pide número', () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.emitir(borrador: BorradorDeCotizacion(venceEl: Vencimiento.porOmision(_ahora))),
        throwsA(isA<DocumentoSinLineas>()),
      );

      expect(e.secuencias.pedidas, isEmpty);
    });

    test('con el tramo agotado no emite, y lo dice con el texto de la decisión', () async {
      final _Escenario e = _Escenario(tramo: const Agotado());

      await expectLater(
        e.emitir(),
        throwsA(
          isA<SinNumerosDisponibles>().having(
            (SinNumerosDisponibles f) => f.motivo,
            'motivo',
            contains('soporte'),
          ),
        ),
      );
    });
  });

  group('si el papel falla después de guardar', () {
    test('el fallo lleva la cotización adentro, para poder nombrarla', () async {
      final _Escenario e = _Escenario(pdfFalla: true);

      await expectLater(
        e.emitir(),
        throwsA(
          isA<DocumentoNoProducido>().having(
            (DocumentoNoProducido f) => f.documento.numero.presentado,
            'documento.numero',
            'C-8001',
          ),
        ),
      );
    });

    test('y la cotización queda guardada: no hay que emitirla de nuevo', () async {
      final _Escenario e = _Escenario(pdfFalla: true);

      await expectLater(e.emitir(), throwsA(isA<DocumentoNoProducido>()));

      expect(e.documentos.guardados, hasLength(1));
    });
  });

  group('el cliente en el papel', () {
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

      await e.emitir(borrador: _borrador()..clienteId = 'c-7');

      final ClienteImpreso? impreso = e.pdf.clientesDelPapel.single;
      expect(impreso, isNotNull, reason: 'Un documento con cliente tiene que nombrarlo en el papel.');
      expect(impreso!.nombre, 'Ana Pérez');
      expect(impreso.codigo, '0007');
    });

    test('con un cliente que este equipo no tiene, la cotización queda y el papel no sale',
        () async {
      final _Escenario e = _Escenario();

      await expectLater(
        e.emitir(borrador: _borrador()..clienteId = 'c-7'),
        throwsA(
          isA<DocumentoNoProducido>().having(
            (DocumentoNoProducido fallo) => fallo.causa,
            'causa',
            isA<ClienteAusente>(),
          ),
        ),
      );
      expect(e.documentos.guardados, hasLength(1));
      expect(e.pdf.clientesDelPapel, isEmpty, reason: 'Sin su cliente no se pide ningún papel.');
    });
  });
}
