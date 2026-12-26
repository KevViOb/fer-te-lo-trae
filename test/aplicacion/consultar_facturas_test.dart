import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_facturas.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/fallos_de_consulta.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/producir_papel.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/compartidor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';
import 'dobles_de_respaldos.dart' show GuardadorFalso;
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';

final DateTime _ahora = DateTime.utc(2026, 8, 13, 10, 0);

DiaContable _dia(String texto) => DiaContable.deTexto(texto);

ControlDeAcceso _control() => ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    );

const Sesion _rafael = Sesion(
  idUsuario: 'id-rafael',
  nombre: 'rafael',
  rol: Rol.propietario,
);

const Sesion _gabriela = Sesion(
  idUsuario: 'id-gabriela',
  nombre: 'gabriela',
  rol: Rol.colaboradora,
);

const Sesion _soporte = Sesion(
  idUsuario: 'id-soporte',
  nombre: 'soporte',
  rol: Rol.soporte,
);

Future<Permiso> _permisoPara(Sesion sesion, Accion accion) =>
    _control().autorizar(sesion, accion);

ResumenDeFactura _resumen(int numero, String dia) => ResumenDeFactura(
      id: 'f$numero',
      numero: NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: numero),
      fechaHora: _ahora,
      diaContable: _dia(dia),
      cliente: null,
      estado: EstadoDeFactura.pagada,
      total: Colones.de(30000),
    );

class _RepositorioFalso implements RepositorioDocumentos {
  @override
  Future<TotalDelPeriodo> totalDe(Periodo periodo) =>
      throw UnimplementedError('este doble no calcula el total de un periodo');

  @override
  Future<List<TotalDelPeriodo>> serieMensualDe(int anio) =>
      throw UnimplementedError('este doble no calcula la serie mensual');

  @override
  Future<IngresosPorForma> ingresosPorFormaDe(Periodo periodo) =>
      throw UnimplementedError('este doble no desglosa los ingresos por forma de pago');

  @override
  Future<LoMasVendido> loMasVendidoDe(Periodo periodo) =>
      throw UnimplementedError('este doble no arma el reporte de lo mas vendido');

  @override
  Future<CierreCaja> cierreDe(DiaContable dia) =>
      throw UnimplementedError('este doble no calcula el cierre del dia');

  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca facturas como pagadas');

  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula facturas');
  _RepositorioFalso(this._filas);

  final List<ResumenDeFactura> _filas;

  Periodo? pedido;
  int veces = 0;

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) async {
    pedido = periodo;
    veces++;
    return _filas;
  }

  @override
  Future<void> guardar(Documento factura, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no guarda');

  /// Lo que `porId` devuelve.
  Factura? detalle;
  String? idPedido;

  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');

  @override
  Future<Cotizacion?> cotizacionPorId(String id) =>
      throw UnimplementedError('este doble no lee cotizaciones');

  @override
  Future<Factura?> porId(String id) async {
    idPedido = id;
    return detalle;
  }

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

/// Una factura mínima para el detalle.
Factura _factura({String? clienteId}) => Factura(
      id: 'f-1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
      fechaHora: _ahora,
      clienteId: clienteId,
      usuarioId: 'id-rafael',
      dispositivoId: 'd-1',
      lineas: <LineaDocumento>[
        LineaProducto(
          id: 'l-1',
          orden: 1,
          descripcion: 'Tenis',
          cantidad: 1,
          precioUnitario: Colones.de(30000),
          descuento: const SinDescuento(),
        ),
      ],
      descuentoTotal: const SinDescuento(),
      diaContable: _dia('2026-08-13'),
      estado: EstadoDeFactura.pagada,
      pagos: const <Pago>[],
    );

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

/// Un generador que devuelve cuatro bytes, o lanza si se le pide.
class _PdfFalso implements GeneradorPDF {
  _PdfFalso({this.falla = false});

  final bool falla;
  int veces = 0;

  /// El cliente con que se pidió cada papel.
  final List<ClienteImpreso?> clientesDelPapel = <ClienteImpreso?>[];

  @override
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) async {
    veces++;
    clientesDelPapel.add(cliente);
    if (falla) {
      throw StateError('la tipografía no cargó');
    }
    return Uint8List.fromList(<int>[37, 80, 68, 70]);
  }
}

class _CompartidorFalso implements CompartidorDeArchivo {
  String? nombre;

  @override
  Future<bool> compartirPdf(Uint8List bytes, String nombreArchivo) async {
    nombre = nombreArchivo;
    return true;
  }
}

ConsultarFacturas _caso(
  RepositorioDocumentos repositorio, {
  GeneradorPDF? pdf,
  CompartidorDeArchivo? compartidor,
  Iterable<Cliente> clientes = const <Cliente>[],
}) =>
    ConsultarFacturas(
      repositorio: repositorio,
      pdf: pdf ?? _PdfFalso(),
      clientes: _Clientes(clientes),
      cuentas: CuentasDelPapel(),
      reloj: RelojFijo(_ahora),
      compartidor: compartidor ?? _CompartidorFalso(),
      guardador: GuardadorFalso(<String>[]),
    );

PapelDeFactura _papel({int? numeroDeAbono}) => PapelDeFactura(
      pdf: Uint8List.fromList(<int>[1, 2, 3]),
      factura: _factura(),
      numeroDeAbono: numeroDeAbono,
    );

void main() {
  group('quién puede consultar', () {
    test('el propietario puede', () async {
      final _RepositorioFalso repositorio =
          _RepositorioFalso(<ResumenDeFactura>[_resumen(1, '2026-08-13')]);
      final Permiso permiso = await _permisoPara(_rafael, Accion.consultarFacturas);

      final List<ResumenDeFactura> filas = await _caso(repositorio).ejecutar(
        permiso as PermisoConcedido,
        _rafael.idUsuario,
        Periodo.dia(_dia('2026-08-13')),
      );

      expect(filas, hasLength(1));
    });

    test('la colaboradora puede, y ése es el motivo de que la fila sea propia', () async {
      final _RepositorioFalso repositorio =
          _RepositorioFalso(<ResumenDeFactura>[_resumen(1, '2026-08-13')]);
      final Permiso permiso = await _permisoPara(_gabriela, Accion.consultarFacturas);

      expect(permiso, isA<PermisoConcedido>());

      final List<ResumenDeFactura> filas = await _caso(repositorio).ejecutar(
        permiso as PermisoConcedido,
        _gabriela.idUsuario,
        Periodo.dia(_dia('2026-08-13')),
      );

      expect(filas, hasLength(1));
    });

    test('soporte no puede, y el rechazo llega antes de que exista un permiso', () async {
      final Permiso permiso = await _permisoPara(_soporte, Accion.consultarFacturas);

      expect(permiso, isA<Denegado>(),
          reason: 'El listado expone las ventas del negocio línea por línea. La §3.3 le '
              'niega a soporte los reportes por el mismo motivo.');
    });

    test('el rechazo ocurre sin ninguna pantalla de por medio', () async {
      final Permiso permiso = await _permisoPara(_soporte, Accion.consultarFacturas);

      expect(permiso, isA<Denegado>());
    });
  });

  group('el permiso se exige para esta acción y no para otra', () {
    test('un permiso de emitir no sirve para consultar', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso(<ResumenDeFactura>[]);
      final Permiso deOtraPuerta =
          await _permisoPara(_rafael, Accion.emitirFacturaYCotizacion);

      expect(
        () => _caso(repositorio).ejecutar(
          deOtraPuerta as PermisoConcedido,
          _rafael.idUsuario,
          Periodo.dia(_dia('2026-08-13')),
        ),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('el permiso de otra persona no sirve', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso(<ResumenDeFactura>[]);
      final Permiso deRafael = await _permisoPara(_rafael, Accion.consultarFacturas);

      expect(
        () => _caso(repositorio).ejecutar(
          deRafael as PermisoConcedido,
          _gabriela.idUsuario,
          Periodo.dia(_dia('2026-08-13')),
        ),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('se exige antes de tocar el repositorio', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso(<ResumenDeFactura>[]);
      final Permiso deOtraPuerta =
          await _permisoPara(_rafael, Accion.emitirFacturaYCotizacion);

      try {
        await _caso(repositorio).ejecutar(
          deOtraPuerta as PermisoConcedido,
          _rafael.idUsuario,
          Periodo.dia(_dia('2026-08-13')),
        );
      } catch (_) {
        // Un fallo acá no cambia el resultado.
      }

      expect(repositorio.veces, 0,
          reason: 'El permiso se verifica antes de cualquier efecto, y leer los '
              'datos del negocio es el efecto que acá hay que impedir.');
    });
  });

  group('lo que le pasa al repositorio', () {
    test('le llega el período tal cual, sin reinterpretarlo', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso(<ResumenDeFactura>[]);
      final Permiso permiso = await _permisoPara(_rafael, Accion.consultarFacturas);
      final Periodo semana = Periodo.semana(_dia('2026-08-13'));

      await _caso(repositorio)
          .ejecutar(permiso as PermisoConcedido, _rafael.idUsuario, semana);

      expect(repositorio.pedido, semana);
      expect(repositorio.pedido!.desde, _dia('2026-08-10'));
      expect(repositorio.pedido!.hasta, _dia('2026-08-16'));
    });

    test('devuelve lo que el repositorio entrega, en el mismo orden', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso(<ResumenDeFactura>[
        _resumen(3, '2026-08-13'),
        _resumen(2, '2026-08-12'),
        _resumen(1, '2026-08-11'),
      ]);
      final Permiso permiso = await _permisoPara(_rafael, Accion.consultarFacturas);

      final List<ResumenDeFactura> filas = await _caso(repositorio).ejecutar(
        permiso as PermisoConcedido,
        _rafael.idUsuario,
        Periodo.mes(_dia('2026-08-01')),
      );

      expect(filas.map((ResumenDeFactura r) => r.numero.valor).toList(), <int>[3, 2, 1]);
    });

    test('un período sin facturas devuelve la lista vacía y no lanza', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso(<ResumenDeFactura>[]);
      final Permiso permiso = await _permisoPara(_rafael, Accion.consultarFacturas);

      expect(
        await _caso(repositorio).ejecutar(
          permiso as PermisoConcedido,
          _rafael.idUsuario,
          Periodo.dia(_dia('2026-08-13')),
        ),
        isEmpty,
      );
    });
  });
  group('el detalle y el papel', () {
    late _RepositorioFalso repositorio;
    late PermisoConcedido permiso;

    setUp(() async {
      repositorio = _RepositorioFalso(<ResumenDeFactura>[])..detalle = _factura();
      permiso =
          await _permisoPara(_rafael, Accion.consultarFacturas) as PermisoConcedido;
    });

    test('el detalle trae la factura entera por su identificador', () async {
      final Factura? f =
          await _caso(repositorio).detalleDe(permiso, _rafael.idUsuario, 'f-1');

      expect(repositorio.idPedido, 'f-1');
      expect(f, isNotNull);
      expect(f!.numero.presentado, 'F-8001');
    });

    test('una factura que ya no está devuelve nulo en vez de lanzar', () async {
      repositorio.detalle = null;

      expect(await _caso(repositorio).detalleDe(permiso, _rafael.idUsuario, 'f-9'), isNull);
    });

    test('el detalle también exige el permiso para esta acción', () async {
      final Permiso deOtraPuerta =
          await _permisoPara(_rafael, Accion.emitirFacturaYCotizacion);

      expect(
        () => _caso(repositorio)
            .detalleDe(deOtraPuerta as PermisoConcedido, _rafael.idUsuario, 'f-1'),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('el documento se produce de lo guardado, sin abrir ningún archivo', () async {
      final _PdfFalso pdf = _PdfFalso();

      final PapelDeFactura papel = await _caso(repositorio, pdf: pdf)
          .documentoDe(permiso, _rafael.idUsuario, _factura());

      expect(pdf.veces, 1, reason: 'el generador se llamó con la factura guardada');
      expect(papel.pdf, isNotEmpty);
      expect(papel.numeroDeAbono, isNull);
    });

    test('el documento también exige el permiso para esta acción', () async {
      final Permiso deOtraPuerta =
          await _permisoPara(_rafael, Accion.emitirFacturaYCotizacion);

      expect(
        () => _caso(repositorio)
            .documentoDe(deOtraPuerta as PermisoConcedido, _rafael.idUsuario, _factura()),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('si el generador falla, no se dice que la factura no exista', () async {
      final _PdfFalso pdf = _PdfFalso(falla: true);

      await expectLater(
        () => _caso(repositorio, pdf: pdf)
            .documentoDe(permiso, _rafael.idUsuario, _factura()),
        throwsA(isA<DocumentoNoRegenerado>()),
      );
    });

    test('el fallo dice cuál era la factura y que volver a pedirlo es seguro', () async {
      final _PdfFalso pdf = _PdfFalso(falla: true);

      try {
        await _caso(repositorio, pdf: pdf)
            .documentoDe(permiso, _rafael.idUsuario, _factura());
        fail('tenía que lanzar');
      } on DocumentoNoRegenerado catch (fallo) {
        expect(fallo.documento.numero.presentado, 'F-8001');
        expect('$fallo', contains('seguro'));
        expect('$fallo', isNot(contains('no existe')));
      }
    });

    test('con cliente, el papel recibe su código y su nombre', () async {
      final _PdfFalso pdf = _PdfFalso();

      await _caso(
        repositorio,
        pdf: pdf,
        clientes: <Cliente>[
          Cliente(
            id: 'c-7',
            codigo: const CodigoCliente(7),
            nombre: 'Ana Pérez',
            creadoEn: _ahora,
          ),
        ],
      ).documentoDe(permiso, _rafael.idUsuario, _factura(clienteId: 'c-7'));

      final ClienteImpreso? impreso = pdf.clientesDelPapel.single;
      expect(impreso, isNotNull, reason: 'Una venta con cliente tiene que nombrarlo en el papel.');
      expect(impreso!.nombre, 'Ana Pérez');
      expect(impreso.codigo, '0007');
    });

    test('con un cliente que este equipo no tiene, el fallo trae ClienteAusente', () async {
      await expectLater(
        () => _caso(repositorio)
            .documentoDe(permiso, _rafael.idUsuario, _factura(clienteId: 'c-7')),
        throwsA(
          isA<DocumentoNoRegenerado>().having(
            (DocumentoNoRegenerado fallo) => fallo.causa,
            'causa',
            isA<ClienteAusente>(),
          ),
        ),
      );
    });

    test('compartir usa el número presentado como nombre del archivo', () async {
      final _CompartidorFalso compartidor = _CompartidorFalso();

      await _caso(repositorio, compartidor: compartidor)
          .compartir(_papel());

      expect(compartidor.nombre, 'F-8001.pdf');
    });
  });

  group('el papel de un abono recién registrado', () {
    test('sin el permiso de consultar no hay papel', () async {
      final Permiso deOtraPuerta =
          await _permisoPara(_rafael, Accion.emitirFacturaYCotizacion);
      final _PdfFalso pdf = _PdfFalso();

      await expectLater(
        _caso(_RepositorioFalso(<ResumenDeFactura>[]), pdf: pdf).papelDelAbono(
          deOtraPuerta as PermisoConcedido,
          _rafael.idUsuario,
          facturaId: 'f-1',
          abonoId: 'a-1',
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(pdf.veces, 0);
    });

    test('si la factura no está, lo dice y no hay papel', () async {
      final _PdfFalso pdf = _PdfFalso();

      await expectLater(
        _caso(_RepositorioFalso(<ResumenDeFactura>[]), pdf: pdf).papelDelAbono(
          await _permisoPara(_rafael, Accion.consultarFacturas) as PermisoConcedido,
          _rafael.idUsuario,
          facturaId: 'no-esta',
          abonoId: 'a-1',
        ),
        throwsStateError,
      );
      expect(pdf.veces, 0);
    });
  });

  group('guardar el PDF', () {
    final PapelDeFactura papel = _papel();

    ConsultarFacturas caso(GuardadorFalso guardador, [_CompartidorFalso? compartidor]) =>
        ConsultarFacturas(
          repositorio: _RepositorioFalso(<ResumenDeFactura>[]),
          pdf: _PdfFalso(),
          clientes: _Clientes(const <Cliente>[]),
          cuentas: CuentasDelPapel(),
          reloj: RelojFijo(_ahora),
          compartidor: compartidor ?? _CompartidorFalso(),
          guardador: guardador,
        );

    test('entrega los mismos bytes, con el número como nombre', () async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[]);

      expect(await caso(guardador).guardar(papel), ResultadoDeGuardado.guardado);
      expect(guardador.bytes, papel.pdf);
      expect(guardador.nombre, 'F-8001.pdf');
    });

    test('cancelar se devuelve como cancelado', () async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[])
        ..resultado = ResultadoDeGuardado.cancelado;

      expect(await caso(guardador).guardar(papel), ResultadoDeGuardado.cancelado);
      expect(guardador.nombre, 'F-8001.pdf');
    });

    test('si no se pudo escribir, el fallo sube', () async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[])..fallo = StateError('sin espacio');

      await expectLater(caso(guardador).guardar(papel), throwsStateError);
    });

    test('el papel de un abono dice en el nombre cuál es, al guardar y al compartir', () async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[]);
      final _CompartidorFalso compartidor = _CompartidorFalso();
      final ConsultarFacturas los = caso(guardador, compartidor);

      await los.guardar(_papel(numeroDeAbono: 2));
      await los.compartir(_papel(numeroDeAbono: 2));

      expect(guardador.nombre, 'F-8001 abono 2.pdf');
      expect(compartidor.nombre, guardador.nombre);
    });

    test('el nombre es el mismo que al compartir', () async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[]);
      final _CompartidorFalso compartidor = _CompartidorFalso();
      final ConsultarFacturas los = caso(guardador, compartidor);

      await los.compartir(papel);
      await los.guardar(papel);

      expect(guardador.nombre, compartidor.nombre);
    });
  });
}
