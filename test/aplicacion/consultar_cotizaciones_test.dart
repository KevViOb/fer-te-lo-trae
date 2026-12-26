import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_cotizaciones.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/fallos_de_consulta.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/producir_papel.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/compartidor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';
import 'dobles_de_respaldos.dart' show GuardadorFalso;
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';

final DateTime _ahora = DateTime.utc(2026, 8, 13, 15);

const Sesion _rafael =
    Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);
const Sesion _soporte =
    Sesion(idUsuario: 'id-soporte', nombre: 'soporte', rol: Rol.soporte);

DiaContable _dia(String texto) => DiaContable.deTexto(texto);

Future<Permiso> _permisoPara(Sesion sesion, Accion accion) => ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(sesion, accion);

Cotizacion _cotizacion({String? clienteId}) => Cotizacion(
      id: 'c-1',
      numero: const NumeroDeDocumento(
        serie: SerieDeNumeracion.cotizaciones,
        valor: 8000,
      ),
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
      venceEl: Vencimiento.leido(DateTime.utc(2026, 8, 16, 15)),
      estado: EstadoDeCotizacion.vigente,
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
  _RepositorioFalso({this.detalle});

  /// El listado que devuelve.
  final List<ResumenDeCotizacion> filas = const <ResumenDeCotizacion>[];
  final Cotizacion? detalle;

  int veces = 0;
  Periodo? recibido;

  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) async {
    veces++;
    recibido = periodo;
    return filas;
  }

  @override
  Future<Cotizacion?> cotizacionPorId(String id) async {
    veces++;
    return detalle;
  }

  @override
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no guarda');

  @override
  Future<Factura?> porId(String id) => throw UnimplementedError('este doble no lee facturas');

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista facturas');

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

class _PdfFalso implements GeneradorPDF {
  _PdfFalso({this.falla = false});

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
    if (falla) {
      throw StateError('no se pudo producir el documento');
    }
    generados.add(documento);
    clientesDelPapel.add(cliente);
    return Uint8List.fromList(<int>[37, 80, 68, 70]);
  }
}

class _CompartidorFalso implements CompartidorDeArchivo {
  final List<String> compartidos = <String>[];

  @override
  Future<bool> compartirPdf(Uint8List bytes, String nombre) async {
    compartidos.add(nombre);
    return true;
  }
}

void main() {
  group('quién puede consultar cotizaciones', () {
    test('el propietario sí', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso();
      final Permiso permiso = await _permisoPara(_rafael, Accion.consultarCotizaciones);

      await ConsultarCotizaciones(
        repositorio: repositorio,
        pdf: _PdfFalso(),
        clientes: _Clientes(),
        compartidor: _CompartidorFalso(),
        guardador: GuardadorFalso(<String>[]),
      ).ejecutar(permiso as PermisoConcedido, _rafael.idUsuario, Periodo.dia(_dia('2026-08-13')));

      expect(repositorio.veces, 1);
    });

    test('la colaboradora también, y ahí está lo que la separa del cierre de caja', () async {
      final Permiso permiso = await _permisoPara(_gabriela, Accion.consultarCotizaciones);

      expect(permiso, isA<PermisoSimple>());
    });

    test('soporte no', () async {
      final Permiso permiso = await _permisoPara(_soporte, Accion.consultarCotizaciones);

      expect(permiso, isA<Denegado>());
    });
  });

  group('el permiso se exige para esta acción y no para otra', () {
    test('un permiso de consultar facturas no sirve para consultar cotizaciones', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso();
      final Permiso deOtraPuerta = await _permisoPara(_rafael, Accion.consultarFacturas);

      expect(
        () => ConsultarCotizaciones(
          repositorio: repositorio,
          pdf: _PdfFalso(),
          clientes: _Clientes(),
          compartidor: _CompartidorFalso(),
          guardador: GuardadorFalso(<String>[]),
        ).ejecutar(
          deOtraPuerta as PermisoConcedido,
          _rafael.idUsuario,
          Periodo.dia(_dia('2026-08-13')),
        ),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('tampoco el de emitir', () async {
      final Permiso deOtraPuerta =
          await _permisoPara(_rafael, Accion.emitirFacturaYCotizacion);

      expect(
        () => ConsultarCotizaciones(
          repositorio: _RepositorioFalso(),
          pdf: _PdfFalso(),
          clientes: _Clientes(),
          compartidor: _CompartidorFalso(),
          guardador: GuardadorFalso(<String>[]),
        ).ejecutar(
          deOtraPuerta as PermisoConcedido,
          _rafael.idUsuario,
          Periodo.dia(_dia('2026-08-13')),
        ),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('el permiso de otra persona no sirve', () async {
      final Permiso deRafael = await _permisoPara(_rafael, Accion.consultarCotizaciones);

      expect(
        () => ConsultarCotizaciones(
          repositorio: _RepositorioFalso(),
          pdf: _PdfFalso(),
          clientes: _Clientes(),
          compartidor: _CompartidorFalso(),
          guardador: GuardadorFalso(<String>[]),
        ).ejecutar(
          deRafael as PermisoConcedido,
          _gabriela.idUsuario,
          Periodo.dia(_dia('2026-08-13')),
        ),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('se exige antes de tocar el repositorio', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso();
      final Permiso deOtraPuerta = await _permisoPara(_rafael, Accion.consultarFacturas);

      try {
        await ConsultarCotizaciones(
          repositorio: repositorio,
          pdf: _PdfFalso(),
          clientes: _Clientes(),
          compartidor: _CompartidorFalso(),
          guardador: GuardadorFalso(<String>[]),
        ).ejecutar(
          deOtraPuerta as PermisoConcedido,
          _rafael.idUsuario,
          Periodo.dia(_dia('2026-08-13')),
        );
      } catch (_) {
        // Un fallo acá no cambia el resultado.
      }

      expect(repositorio.veces, 0,
          reason: 'Leer los datos del negocio es el efecto que acá hay que impedir.');
    });

    test('el detalle también lo exige, y no solo el listado', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso(detalle: _cotizacion());
      final Permiso deOtraPuerta = await _permisoPara(_rafael, Accion.consultarFacturas);

      expect(
        () => ConsultarCotizaciones(
          repositorio: repositorio,
          pdf: _PdfFalso(),
          clientes: _Clientes(),
          compartidor: _CompartidorFalso(),
          guardador: GuardadorFalso(<String>[]),
        ).detalleDe(deOtraPuerta as PermisoConcedido, _rafael.idUsuario, 'c-1'),
        throwsA(isA<PermisoInvalido>()),
      );
    });
  });

  group('lo que le pasa al repositorio', () {
    test('le llega el período tal cual, sin reinterpretarlo', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso();
      final Permiso permiso = await _permisoPara(_rafael, Accion.consultarCotizaciones);
      final Periodo mes = Periodo.mes(_dia('2026-08-13'));

      await ConsultarCotizaciones(
        repositorio: repositorio,
        pdf: _PdfFalso(),
        clientes: _Clientes(),
        compartidor: _CompartidorFalso(),
        guardador: GuardadorFalso(<String>[]),
      ).ejecutar(permiso as PermisoConcedido, _rafael.idUsuario, mes);

      expect(repositorio.recibido, same(mes));
    });

    test('el detalle devuelve lo que el repositorio trae', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso(detalle: _cotizacion());
      final Permiso permiso = await _permisoPara(_rafael, Accion.consultarCotizaciones);

      final Cotizacion? leida = await ConsultarCotizaciones(
        repositorio: repositorio,
        pdf: _PdfFalso(),
        clientes: _Clientes(),
        compartidor: _CompartidorFalso(),
        guardador: GuardadorFalso(<String>[]),
      ).detalleDe(permiso as PermisoConcedido, _rafael.idUsuario, 'c-1');

      expect(leida?.numero.presentado, 'C-8000');
      expect(leida?.lineas, hasLength(1));
    });
  });

  group('el papel se produce de lo guardado', () {
    test('el PDF sale de la cotización que se le pasa, sin abrir ningún archivo', () async {
      final _PdfFalso pdf = _PdfFalso();
      final Permiso permiso = await _permisoPara(_rafael, Accion.consultarCotizaciones);
      final Cotizacion cotizacion = _cotizacion();

      final Uint8List bytes = await ConsultarCotizaciones(
        repositorio: _RepositorioFalso(),
        pdf: pdf,
        clientes: _Clientes(),
        compartidor: _CompartidorFalso(),
        guardador: GuardadorFalso(<String>[]),
      ).documentoDe(permiso as PermisoConcedido, _rafael.idUsuario, cotizacion);

      expect(pdf.generados.single, same(cotizacion));
      expect(bytes, isNotEmpty);
    });

    test('si el generador falla, no se dice que la cotización no exista', () async {
      final Permiso permiso = await _permisoPara(_rafael, Accion.consultarCotizaciones);

      expect(
        () => ConsultarCotizaciones(
          repositorio: _RepositorioFalso(),
          pdf: _PdfFalso(falla: true),
          clientes: _Clientes(),
          compartidor: _CompartidorFalso(),
          guardador: GuardadorFalso(<String>[]),
        ).documentoDe(permiso as PermisoConcedido, _rafael.idUsuario, _cotizacion()),
        throwsA(
          isA<DocumentoNoRegenerado>().having(
            (DocumentoNoRegenerado f) => f.documento.numero.presentado,
            'documento.numero',
            'C-8000',
          ),
        ),
      );
    });

    test('con cliente, el papel recibe su código y su nombre', () async {
      final _PdfFalso pdf = _PdfFalso();
      final Permiso permiso = await _permisoPara(_rafael, Accion.consultarCotizaciones);

      await ConsultarCotizaciones(
        repositorio: _RepositorioFalso(),
        pdf: pdf,
        clientes: _Clientes(<Cliente>[
          Cliente(
            id: 'c-7',
            codigo: const CodigoCliente(7),
            nombre: 'Ana Pérez',
            creadoEn: _ahora,
          ),
        ]),
        compartidor: _CompartidorFalso(),
        guardador: GuardadorFalso(<String>[]),
      ).documentoDe(permiso as PermisoConcedido, _rafael.idUsuario, _cotizacion(clienteId: 'c-7'));

      final ClienteImpreso? impreso = pdf.clientesDelPapel.single;
      expect(impreso, isNotNull, reason: 'Un documento con cliente tiene que nombrarlo en el papel.');
      expect(impreso!.nombre, 'Ana Pérez');
      expect(impreso.codigo, '0007');
    });

    test('con un cliente que este equipo no tiene, el fallo trae ClienteAusente', () async {
      final Permiso permiso = await _permisoPara(_rafael, Accion.consultarCotizaciones);

      await expectLater(
        () => ConsultarCotizaciones(
          repositorio: _RepositorioFalso(),
          pdf: _PdfFalso(),
          clientes: _Clientes(),
          compartidor: _CompartidorFalso(),
          guardador: GuardadorFalso(<String>[]),
        ).documentoDe(
          permiso as PermisoConcedido,
          _rafael.idUsuario,
          _cotizacion(clienteId: 'c-7'),
        ),
        throwsA(
          isA<DocumentoNoRegenerado>().having(
            (DocumentoNoRegenerado fallo) => fallo.causa,
            'causa',
            isA<ClienteAusente>(),
          ),
        ),
      );
    });

    test('compartir usa el número con su prefijo como nombre', () async {
      final _CompartidorFalso compartidor = _CompartidorFalso();
      final Permiso permiso = await _permisoPara(_rafael, Accion.consultarCotizaciones);
      final ConsultarCotizaciones caso = ConsultarCotizaciones(
        repositorio: _RepositorioFalso(),
        pdf: _PdfFalso(),
        clientes: _Clientes(),
        compartidor: compartidor,
        guardador: GuardadorFalso(<String>[]),
      );
      final Cotizacion cotizacion = _cotizacion();

      final Uint8List bytes = await caso.documentoDe(
        permiso as PermisoConcedido,
        _rafael.idUsuario,
        cotizacion,
      );
      await caso.compartir(bytes, cotizacion);

      expect(compartidor.compartidos, <String>['C-8000.pdf']);
    });
  });

  group('guardar el PDF', () {
    test('entrega los mismos bytes, con el número y su prefijo', () async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[]);
      final Uint8List papel = Uint8List.fromList(<int>[1, 2, 3]);
      final ConsultarCotizaciones caso = ConsultarCotizaciones(
        repositorio: _RepositorioFalso(),
        pdf: _PdfFalso(),
        clientes: _Clientes(),
        compartidor: _CompartidorFalso(),
        guardador: guardador,
      );

      expect(await caso.guardar(papel, _cotizacion()), ResultadoDeGuardado.guardado);
      expect(guardador.bytes, papel);
      expect(guardador.nombre, 'C-8000.pdf');
    });
  });
}
