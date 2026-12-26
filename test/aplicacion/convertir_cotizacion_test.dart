import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/convertir_cotizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/producir_papel.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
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
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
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

final DateTime _ahora = DateTime.utc(2026, 9, 3, 15, 30);

const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _soporte = Sesion(idUsuario: 'id-soporte', nombre: 'soporte', rol: Rol.soporte);

ControlDeAcceso _control() => ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    );

LineaProducto _linea({Descuento descuento = const SinDescuento()}) => LineaProducto(
      id: 'linea-vieja',
      orden: 1,
      descripcion: 'Tenis',
      cantidad: 1,
      precioUnitario: Colones.de(30000),
      descuento: descuento,
    );

Cotizacion _cotizacion({
  EstadoDeCotizacion estado = EstadoDeCotizacion.vigente,
  DateTime? vence,
  Descuento descuentoDeLinea = const SinDescuento(),
  Descuento descuentoTotal = const SinDescuento(),
}) =>
    Cotizacion(
      id: 'c-1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: 8000),
      fechaHora: _ahora,
      clienteId: 'cli-7',
      usuarioId: 'id-rafael',
      dispositivoId: 'd-1',
      lineas: <LineaDocumento>[_linea(descuento: descuentoDeLinea)],
      descuentoTotal: descuentoTotal,
      venceEl: Vencimiento.leido(vence ?? DateTime.utc(2026, 9, 6, 15, 30)),
      estado: estado,
    );

Factura _facturaQueLaGenero([int numero = 8123]) => Factura(
      id: 'f-$numero',
      numero: NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: numero),
      fechaHora: _ahora,
      diaContable: DiaContable.deEmision(_ahora),
      clienteId: 'cli-7',
      usuarioId: 'id-rafael',
      dispositivoId: 'd-1',
      lineas: <LineaDocumento>[_linea()],
      descuentoTotal: const SinDescuento(),
      estado: EstadoDeFactura.pagada,
      pagos: const <Pago>[],
      cotizacionOrigenId: 'c-1',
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

  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca facturas como pagadas');

  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula facturas');
  _Documentos({this.cotizacion, this.factura, this.otraFactura});

  Cotizacion? cotizacion;
  Factura? factura;

  /// La que salió de la misma cotización en el otro equipo.
  Factura? otraFactura;

  /// Cuántas veces se preguntó por la factura que la generó.
  int consultasDeFactura = 0;

  @override
  Future<Cotizacion?> cotizacionPorId(String id) async =>
      id == cotizacion?.id ? cotizacion : null;

  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) async {
    consultasDeFactura++;
    return <Factura>[?factura, ?otraFactura]
        .where((Factura f) => f.cotizacionOrigenId == cotizacionId)
        .toList();
  }

  @override
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no guarda: convertir no emite');

  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) =>
      throw UnimplementedError('este doble no cuenta conversiones');

  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca: convertir no emite');

  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista facturas');

  @override
  Future<Factura?> porId(String id) => throw UnimplementedError('este doble no lee facturas');
}

/// El padrón de este equipo, con los clientes que se le pongan.
class _Clientes implements RepositorioClientes {
  _Clientes(this.conocidos);

  final List<Cliente> conocidos;

  @override
  Future<Cliente?> porId(String id) async =>
      conocidos.where((Cliente c) => c.id == id).firstOrNull;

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

final Cliente _ana = Cliente(
  id: 'cli-7',
  codigo: CodigoCliente(7),
  nombre: 'Ana Mora',
  creadoEn: _ahora,
);

ConvertirCotizacion _caso(_Documentos documentos, {bool sinElCliente = false}) =>
    ConvertirCotizacion(
      documentos: documentos,
      clientes: _Clientes(<Cliente>[if (!sinElCliente) _ana]),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
    );

/// La autorización va adentro de una función asíncrona y no en el argumento, y eso lo enseñó una
/// prueba que fallaba por el motivo equivocado.
Future<ConversionPreparada> _preparar(
  _Documentos documentos, {
  Sesion sesion = _rafael,
  Accion accion = Accion.emitirFacturaYCotizacion,
  String idCotizacion = 'c-1',
  bool confirmoVencimiento = false,
  bool sinElCliente = false,
}) async {
  final Permiso permiso = await _control().autorizar(sesion, accion);
  return _caso(documentos, sinElCliente: sinElCliente).preparar(
    permiso: permiso as PermisoSimple,
    idUsuario: sesion.idUsuario,
    idCotizacion: idCotizacion,
    confirmoVencimiento: confirmoVencimiento,
  );
}

void main() {
  group('R2 · vigente y sin convertir: se arma la venta', () {
    test('el borrador lleva líneas, descuentos y cliente', () async {
      final _Documentos documentos = _Documentos(cotizacion: _cotizacion());

      final ConversionPreparada preparada = await _preparar(documentos);

      expect(preparada.borrador.lineas.single.descripcion, 'Tenis');
      expect(preparada.borrador.clienteId, 'cli-7');
      expect(preparada.borrador.total, Colones.de(30000));
    });

    test('lleva el cliente de la cotización, para mostrarlo elegido', () async {
      final _Documentos documentos = _Documentos(cotizacion: _cotizacion());

      final ConversionPreparada preparada = await _preparar(documentos);

      expect(preparada.cliente?.nombre, 'Ana Mora');
    });

    test('con el cliente fuera de este equipo no hay venta, ni sin él', () async {
      final _Documentos documentos = _Documentos(cotizacion: _cotizacion());

      await expectLater(
        _preparar(documentos, sinElCliente: true),
        throwsA(isA<ClienteAusente>()),
      );
    });

    test('vencida y sin el cliente, no hace confirmar algo que después niega', () async {
      final _Documentos documentos =
          _Documentos(cotizacion: _cotizacion(vence: DateTime.utc(2020)));

      await expectLater(
        _preparar(documentos, sinElCliente: true),
        throwsA(isA<ClienteAusente>()),
      );
    });

    test('devuelve la cotización tal como está guardada, para que EmitirFactura la enlace',
        () async {
      final _Documentos documentos = _Documentos(cotizacion: _cotizacion());

      final ConversionPreparada preparada = await _preparar(documentos);

      expect(preparada.cotizacion.id, 'c-1');
      expect(preparada.cotizacion.fueConvertida, isFalse);
    });

    test('las líneas del borrador no son las filas de la cotización', () async {
      final _Documentos documentos = _Documentos(cotizacion: _cotizacion());

      final ConversionPreparada preparada = await _preparar(documentos);

      expect(preparada.borrador.lineas.single.id, isNot('linea-vieja'));
    });
  });

  group('la confirmación del 40 % viaja hecha, y no en blanco', () {
    test('un descuento excesivo de la cotización llega confirmado', () async {
      final _Documentos documentos = _Documentos(
        cotizacion: _cotizacion(descuentoDeLinea: DescuentoPorcentaje(60)),
      );

      final ConversionPreparada preparada = await _preparar(documentos);

      expect(preparada.borrador.descuentosExcesivos, hasLength(1));
      expect(
        preparada.confirmacionHeredada.cubre(preparada.borrador.descuentosExcesivos),
        isTrue,
        reason: 'la pregunta ya se hizo al cotizar: repetirla obligaría a repetir la '
            'negociación con el cliente delante',
      );
    });

    test('si alguien edita el descuento en la vista previa, deja de cubrir', () async {
      final _Documentos documentos = _Documentos(
        cotizacion: _cotizacion(descuentoDeLinea: DescuentoPorcentaje(60)),
      );

      final ConversionPreparada preparada = await _preparar(documentos);
      preparada.borrador.aplicarDescuento(1, DescuentoPorcentaje(90));

      expect(
        preparada.confirmacionHeredada.cubre(preparada.borrador.descuentosExcesivos),
        isFalse,
        reason: 'ese 90 % no lo confirmó nadie',
      );
    });

    test('sin excesos, la confirmación viene vacía y no molesta', () async {
      final _Documentos documentos = _Documentos(cotizacion: _cotizacion());

      final ConversionPreparada preparada = await _preparar(documentos);

      expect(preparada.borrador.descuentosExcesivos, isEmpty);
      expect(preparada.confirmacionHeredada.confirmados, isEmpty);
    });
  });

  group('R1 · ya convertida: se rechaza nombrando la factura', () {
    test('no se vuelve a convertir', () async {
      final _Documentos documentos = _Documentos(
        cotizacion: _cotizacion(estado: EstadoDeCotizacion.convertida),
        factura: _facturaQueLaGenero(),
      );

      await expectLater(
        _preparar(documentos),
        throwsA(isA<CotizacionYaConvertida>()),
      );
    });

    test('y el mensaje trae el número de esa factura', () async {
      final _Documentos documentos = _Documentos(
        cotizacion: _cotizacion(estado: EstadoDeCotizacion.convertida),
        factura: _facturaQueLaGenero(),
      );

      await expectLater(
        _preparar(documentos),
        throwsA(
          isA<CotizacionYaConvertida>().having(
            (CotizacionYaConvertida e) => e.motivo,
            'motivo',
            contains('F-8123'),
          ),
        ),
      );
      expect(documentos.consultasDeFactura, 1);
    });

    test('con tres, se leen como una lista', () {
      expect(
        numerosDe(<Factura>[
          for (final int n in <int>[8123, 12, 5001]) _facturaQueLaGenero(n),
        ]),
        'F-8123, F-0012 y F-5001',
      );
    });

    test('convertida en los dos equipos, el mensaje nombra las dos facturas', () async {
      final _Documentos documentos = _Documentos(
        cotizacion: _cotizacion(estado: EstadoDeCotizacion.convertida),
        factura: _facturaQueLaGenero(),
        otraFactura: _facturaQueLaGenero(12),
      );

      await expectLater(
        _preparar(documentos),
        throwsA(isA<CotizacionYaConvertida>().having(
          (CotizacionYaConvertida e) => e.motivo,
          'motivo',
          'La cotización C-8000 ya generó las facturas F-8123 y F-0012',
        )),
      );
    });

    test('marcada pero sin factura enlazada, igual se rechaza y lo dice', () async {
      final _Documentos documentos = _Documentos(
        cotizacion: _cotizacion(estado: EstadoDeCotizacion.convertida),
      );

      await expectLater(
        _preparar(documentos),
        throwsA(
          isA<CotizacionYaConvertida>().having(
            (CotizacionYaConvertida e) => e.motivo,
            'motivo',
            contains('C-8000'),
          ),
        ),
      );
    });

    test('vencida y confirmada, ya convertida sigue ganando', () async {
      final _Documentos documentos = _Documentos(
        cotizacion: _cotizacion(
          estado: EstadoDeCotizacion.convertida,
          vence: DateTime.utc(2026, 8, 1),
        ),
        factura: _facturaQueLaGenero(),
      );

      await expectLater(
        _preparar(documentos, confirmoVencimiento: true),
        throwsA(isA<CotizacionYaConvertida>()),
      );
    });
  });

  group('R3 y R4 · el vencimiento', () {
    test('R3 · vencida sin confirmar: advierte y espera', () async {
      final _Documentos documentos =
          _Documentos(cotizacion: _cotizacion(vence: DateTime.utc(2026, 8, 1)));

      await expectLater(
        _preparar(documentos),
        throwsA(
          isA<CotizacionVencidaSinConfirmar>().having(
            (CotizacionVencidaSinConfirmar e) => e.cotizacion.numero.presentado,
            'la cotización',
            'C-8000',
          ),
        ),
      );
    });

    test('R4 · vencida y confirmada: se convierte igual', () async {
      final _Documentos documentos =
          _Documentos(cotizacion: _cotizacion(vence: DateTime.utc(2026, 8, 1)));

      final ConversionPreparada preparada = await _preparar(documentos, confirmoVencimiento: true);

      expect(preparada.borrador.total, Colones.de(30000));
    });

    test('en el instante exacto todavía vale y no advierte', () async {
      final _Documentos documentos = _Documentos(cotizacion: _cotizacion(vence: _ahora));

      final ConversionPreparada preparada = await _preparar(documentos);

      expect(preparada.cotizacion.estaVencidaA(_ahora), isFalse);
    });

    test('un milisegundo después sí advierte', () async {
      final _Documentos documentos = _Documentos(
        cotizacion: _cotizacion(vence: _ahora.subtract(const Duration(milliseconds: 1))),
      );

      await expectLater(
        _preparar(documentos),
        throwsA(isA<CotizacionVencidaSinConfirmar>()),
      );
    });

    test('confirmar el vencimiento no confirma un descuento nuevo', () async {
      final _Documentos documentos = _Documentos(
        cotizacion: _cotizacion(
          vence: DateTime.utc(2026, 8, 1),
          descuentoDeLinea: DescuentoPorcentaje(50),
        ),
      );

      final ConversionPreparada preparada = await _preparar(documentos, confirmoVencimiento: true);
      preparada.borrador.aplicarDescuento(1, DescuentoPorcentaje(95));

      expect(
        preparada.confirmacionHeredada.cubre(preparada.borrador.descuentosExcesivos),
        isFalse,
      );
    });
  });

  group('el permiso, antes de cualquier efecto', () {
    test('soporte no puede convertir', () async {
      final _Documentos documentos = _Documentos(cotizacion: _cotizacion());

      await expectLater(
        _preparar(documentos, sesion: _soporte),

        throwsA(isA<TypeError>()),
      );
    });

    test('un permiso de otra acción se rechaza', () async {
      final _Documentos documentos = _Documentos(cotizacion: _cotizacion());
      await expectLater(
        _preparar(documentos, accion: Accion.administrarClientes),
        throwsA(isA<PermisoInvalido>()),
      );
    });
  });

  test('una cotización que ya no está se dice, no se rompe', () async {
    final _Documentos documentos = _Documentos(cotizacion: _cotizacion());

    await expectLater(
      _preparar(documentos, idCotizacion: 'no-existe'),
      throwsA(isA<CotizacionNoEncontrada>()),
    );
  });

  group('el criterio de aceptación también pide permiso', () {
    test('con el permiso de consultar cotizaciones, devuelve la factura', () async {
      final _Documentos documentos = _Documentos(
        cotizacion: _cotizacion(estado: EstadoDeCotizacion.convertida),
        factura: _facturaQueLaGenero(),
      );
      final Permiso permiso =
          await _control().autorizar(_rafael, Accion.consultarCotizaciones);

      final List<Factura> facturas = await _caso(documentos).facturasQueGenero(
        permiso: permiso as PermisoSimple,
        idUsuario: 'id-rafael',
        idCotizacion: 'c-1',
      );

      expect(facturas.single.numero.presentado, 'F-8123');
    });

    test('el permiso de otra acción no sirve', () async {
      final _Documentos documentos = _Documentos(
        cotizacion: _cotizacion(estado: EstadoDeCotizacion.convertida),
        factura: _facturaQueLaGenero(),
      );

      await expectLater(
        () async {
          final Permiso permiso =
              await _control().autorizar(_rafael, Accion.administrarClientes);
          return _caso(documentos).facturasQueGenero(
            permiso: permiso as PermisoSimple,
            idUsuario: 'id-rafael',
            idCotizacion: 'c-1',
          );
        }(),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('soporte no puede leerla', () async {
      final _Documentos documentos = _Documentos(
        cotizacion: _cotizacion(estado: EstadoDeCotizacion.convertida),
        factura: _facturaQueLaGenero(),
      );

      await expectLater(
        () async {
          final Permiso permiso =
              await _control().autorizar(_soporte, Accion.consultarCotizaciones);
          return _caso(documentos).facturasQueGenero(
            permiso: permiso as PermisoSimple,
            idUsuario: 'id-soporte',
            idCotizacion: 'c-1',
          );
        }(),
        throwsA(isA<TypeError>()),
      );
    });
  });
}
