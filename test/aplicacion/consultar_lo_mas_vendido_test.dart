import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 9, 6, 15);
final Periodo _mes = Periodo.mes(DiaContable.deTexto('2026-09-06'));

const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);

class _Documentos implements RepositorioDocumentos {
  final List<String> consultados = <String>[];

  /// El único método con comportamiento real acá, porque es el que este caso de uso consume.
  @override
  Future<LoMasVendido> loMasVendidoDe(Periodo periodo) async {
    consultados.add('vendido ${periodo.desde.texto}..${periodo.hasta.texto}');
    return LoMasVendido.de(periodo, const <ArticuloVendido>[
      ArticuloVendido(descripcion: 'tenis', tipo: TipoDeArticulo.producto, cantidad: 9),
      ArticuloVendido(descripcion: 'ruedo', tipo: TipoDeArticulo.servicio, cantidad: 4),
    ]);
  }

  @override
  Future<IngresosPorForma> ingresosPorFormaDe(Periodo periodo) =>
      throw UnimplementedError('este doble no desglosa por forma de pago');
  @override
  Future<TotalDelPeriodo> totalDe(Periodo periodo) =>
      throw UnimplementedError('este doble no calcula el total de un periodo');
  @override
  Future<List<TotalDelPeriodo>> serieMensualDe(int anio) =>
      throw UnimplementedError('este doble no calcula la serie mensual');
  @override
  Future<CierreCaja> cierreDe(DiaContable dia) =>
      throw UnimplementedError('este doble no calcula el cierre del día');
  @override
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no guarda');
  @override
  Future<Factura?> porId(String id) => throw UnimplementedError('este doble no busca facturas');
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
      throw UnimplementedError('este doble no enlaza');
  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca convertidas');
  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca pagadas');

  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula facturas');
  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) =>
      throw UnimplementedError('este doble no mide conversión');
}

Future<Permiso> _permisoPara(Sesion sesion) => ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(sesion, Accion.consultarCierreYReportes);

Future<PermisoSensible> _delPropietario() async =>
    await _permisoPara(_rafael) as PermisoSensible;

void main() {
  group('ConsultarLoMasVendido — el camino feliz', () {
    test('el reporte llega tal cual, con el rango que se pidió', () async {
      final _Documentos documentos = _Documentos();

      final LoMasVendido r = await ConsultarLoMasVendido(documentos).ejecutar(
        permiso: await _delPropietario(),
        idUsuario: 'id-rafael',
        periodo: _mes,
      );

      expect(documentos.consultados, <String>['vendido 2026-09-01..2026-09-30']);
      expect(r.articulos, hasLength(2));
      expect(r.articulos.first.descripcion, 'tenis');
    });

    test('el caso de uso NO reordena ni recorta: pasa lo que el puerto devuelve', () async {
      final _Documentos documentos = _Documentos();

      final LoMasVendido r = await ConsultarLoMasVendido(documentos).ejecutar(
        permiso: await _delPropietario(),
        idUsuario: 'id-rafael',
        periodo: _mes,
      );

      expect(r.articulos.first.cantidad, 9);
      expect(r.articulos.last.tipo, TipoDeArticulo.servicio);
    });
  });

  group('ConsultarLoMasVendido — el permiso', () {
    test('lo exige ANTES de leer, y el repositorio no se toca', () async {
      final _Documentos documentos = _Documentos();

      await expectLater(
        ConsultarLoMasVendido(documentos).ejecutar(
          permiso: await _delPropietario(),
          idUsuario: 'otro-usuario',
          periodo: _mes,
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(documentos.consultados, isEmpty);
    });

    test('la colaboradora no obtiene el permiso que este caso de uso exige', () async {
      expect(await _permisoPara(_gabriela), isNot(isA<PermisoSensible>()));
    });
  });
}
