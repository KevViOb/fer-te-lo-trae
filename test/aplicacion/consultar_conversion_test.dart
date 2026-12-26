import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_conversion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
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

final DateTime _ahora = DateTime.utc(2026, 9, 15, 15);

const Sesion _rafael =
    Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);
const Sesion _soporte =
    Sesion(idUsuario: 'id-soporte', nombre: 'soporte', rol: Rol.soporte);

DiaContable _dia(String texto) => DiaContable.deTexto(texto);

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

void main() {
  late _RepositorioDoble repositorio;
  late ConsultarConversion caso;
  final Periodo septiembre = Periodo.mes(_dia('2026-09-15'));

  setUp(() {
    repositorio = _RepositorioDoble();
    caso = ConsultarConversion(repositorio: repositorio);
  });

  group('el propietario consulta su reporte', () {
    test('devuelve la tasa del período que se le pidió', () async {
      repositorio.tasa = const TasaDeConversion(entregadas: 10, convertidas: 4);
      final Permiso permiso =
          await _permisoPara(_rafael, Accion.consultarCierreYReportes);

      final TasaDeConversion tasa = await caso.ejecutar(
        permiso as PermisoConcedido,
        _rafael.idUsuario,
        septiembre,
      );

      expect(tasa.entregadas, 10);
      expect(tasa.convertidas, 4);
      expect(tasa.porcentaje, 40);
      expect(repositorio.recibido, septiembre);
    });

    test('el permiso que sirve es sensible, porque la acción exige segundo factor', () async {
      final Permiso permiso =
          await _permisoPara(_rafael, Accion.consultarCierreYReportes);

      expect(permiso, isA<PermisoSensible>());
    });
  });

  group('quién no puede', () {
    test('la colaboradora no consulta reportes', () async {
      final Permiso permiso =
          await _permisoPara(_gabriela, Accion.consultarCierreYReportes);

      expect(permiso, isA<Denegado>());
      expect(repositorio.veces, 0);
    });

    test('el soporte tampoco', () async {
      final Permiso permiso =
          await _permisoPara(_soporte, Accion.consultarCierreYReportes);

      expect(permiso, isA<Denegado>());
      expect(repositorio.veces, 0);
    });

    test('sin superar el segundo factor no hay permiso', () async {
      final Permiso permiso = await _permisoPara(
        _rafael,
        Accion.consultarCierreYReportes,
        factor: ResultadoSegundoFactor.negado,
      );

      expect(permiso, isA<Denegado>());
      expect(repositorio.veces, 0);
    });
  });

  group('el permiso se exige para esta acción y antes de consultar', () {
    test('un permiso de otra puerta no sirve, aunque sea del mismo usuario', () async {
      final Permiso ajeno = await _permisoPara(_rafael, Accion.consultarCotizaciones);

      await expectLater(
        () => caso.ejecutar(ajeno as PermisoConcedido, _rafael.idUsuario, septiembre),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('un permiso de otro usuario no sirve', () async {
      final Permiso deRafael =
          await _permisoPara(_rafael, Accion.consultarCierreYReportes);

      await expectLater(
        () => caso.ejecutar(deRafael as PermisoConcedido, 'id-gabriela', septiembre),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('con permiso ajeno el repositorio no se toca', () async {
      final Permiso ajeno = await _permisoPara(_rafael, Accion.consultarCotizaciones);

      await expectLater(
        () => caso.ejecutar(ajeno as PermisoConcedido, _rafael.idUsuario, septiembre),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(repositorio.veces, 0,
          reason: 'exigirPara tiene que correr antes de tocar el repositorio');
    });
  });
}

class _RepositorioDoble implements RepositorioDocumentos {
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
  TasaDeConversion tasa = const TasaDeConversion(entregadas: 0, convertidas: 0);
  int veces = 0;
  Periodo? recibido;

  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) async {
    veces++;
    recibido = periodo;
    return tasa;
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
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');

  @override
  Future<Cotizacion?> cotizacionPorId(String id) =>
      throw UnimplementedError('este doble no lee cotizaciones');

  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) =>
      throw UnimplementedError('este doble no busca la factura de una cotizacion');

  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca cotizaciones convertidas');
}
