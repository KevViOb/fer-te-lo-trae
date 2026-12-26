import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_segundo_factor.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 9, 6, 15);
final DiaContable _hoy = DiaContable.deTexto('2026-09-06');

const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);
const Sesion _soporte = Sesion(idUsuario: 'id-soporte', nombre: 'soporte', rol: Rol.soporte);

/// El doble del puerto.
class _Documentos implements RepositorioDocumentos {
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
  _Documentos([this.cierre]);

  final CierreCaja? cierre;
  final List<String> consultados = <String>[];

  @override
  Future<CierreCaja> cierreDe(DiaContable dia) async {
    consultados.add(dia.texto);
    return cierre ?? CierreCaja.enCero(dia);
  }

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
      throw UnimplementedError('este doble no cruza cotización con factura');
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

Future<Permiso> _permisoPara(
  Sesion sesion,
  Accion accion, {
  ResultadoSegundoFactor factor = ResultadoSegundoFactor.concedido,
}) =>
    ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(factor),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(sesion, accion);

Future<PermisoSensible> _delCierre(Sesion sesion) async =>
    await _permisoPara(sesion, Accion.consultarCierreYReportes) as PermisoSensible;

void main() {
  group('ConsultarCierreDeCaja — el permiso', () {
    test('el propietario recibe un permiso SENSIBLE, no uno simple', () async {
      expect(
        await _permisoPara(_rafael, Accion.consultarCierreYReportes),
        isA<PermisoSensible>(),
      );
    });

    test('la colaboradora NO puede: la fila es de propietario solamente', () async {
      expect(
        await _permisoPara(_gabriela, Accion.consultarCierreYReportes),
        isA<Denegado>(),
      );
    });

    test('soporte tampoco: es el mínimo privilegio del desarrollador', () async {
      expect(
        await _permisoPara(_soporte, Accion.consultarCierreYReportes),
        isA<Denegado>(),
      );
    });

    test('SÍ exige segundo factor, y la política lo dice', () async {
      expect(
        const PoliticaSegundoFactor().exige(Accion.consultarCierreYReportes),
        isTrue,
      );
    });

    test('con el segundo factor negado no hay permiso', () async {
      final Permiso permiso = await _permisoPara(
        _rafael,
        Accion.consultarCierreYReportes,
        factor: ResultadoSegundoFactor.negado,
      );

      expect(permiso, isA<Denegado>());
    });

    test('se exige antes de leer nada, y el repositorio no se toca', () async {
      final _Documentos documentos = _Documentos();

      await expectLater(
        ConsultarCierreDeCaja(documentos).ejecutar(
          permiso: await _delCierre(_rafael),
          idUsuario: 'otro-usuario',
          dia: _hoy,
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(documentos.consultados, isEmpty);
    });

    test('un permiso de OTRA acción no sirve acá, aunque sea sensible', () async {
      final PermisoSensible deAnular =
          await _permisoPara(_rafael, Accion.anularFactura) as PermisoSensible;
      final _Documentos documentos = _Documentos();

      await expectLater(
        ConsultarCierreDeCaja(documentos).ejecutar(
          permiso: deAnular,
          idUsuario: 'id-rafael',
          dia: _hoy,
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(documentos.consultados, isEmpty);
    });
  });

  group('ConsultarCierreDeCaja — lo que devuelve', () {
    test('pregunta por el día pedido y devuelve lo que trajo', () async {
      final _Documentos documentos = _Documentos(CierreCaja(
        dia: _hoy,
        facturas: 4,
        vendido: Colones.de(180000),
        recibido: Colones.de(120000),
      ));

      final CierreCaja c = await ConsultarCierreDeCaja(documentos).ejecutar(
        permiso: await _delCierre(_rafael),
        idUsuario: 'id-rafael',
        dia: _hoy,
      );

      expect(documentos.consultados, <String>['2026-09-06']);
      expect(c.facturas, 4);
      expect(c.vendido, Colones.de(180000));
      expect(c.recibido, Colones.de(120000));
    });

    test('un día sin ventas llega como cierre en cero, y el caso de uso no lo re-comprueba',
        () async {
      final CierreCaja c = await ConsultarCierreDeCaja(_Documentos()).ejecutar(
        permiso: await _delCierre(_rafael),
        idUsuario: 'id-rafael',
        dia: _hoy,
      );

      expect(c.facturas, 0);
      expect(c.vendido, Colones.cero);
      expect(c.recibido, Colones.cero);
    });
  });
}
