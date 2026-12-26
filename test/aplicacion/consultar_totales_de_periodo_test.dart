import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_totales_de_periodo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';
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
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 9, 6, 15);
final Periodo _mes = Periodo.mes(DiaContable.deTexto('2026-09-06'));

const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);

/// El doble del puerto.
class _Documentos implements RepositorioDocumentos {
  final List<String> consultados = <String>[];

  @override
  Future<IngresosPorForma> ingresosPorFormaDe(Periodo periodo) =>
      throw UnimplementedError('este doble no desglosa los ingresos por forma de pago');

  @override
  Future<LoMasVendido> loMasVendidoDe(Periodo periodo) =>
      throw UnimplementedError('este doble no arma el reporte de lo mas vendido');

  @override
  Future<TotalDelPeriodo> totalDe(Periodo periodo) async {
    consultados.add('total ${periodo.desde.texto}..${periodo.hasta.texto}');
    return TotalDelPeriodo(
      periodo: periodo,
      facturas: 3,
      vendido: Colones.de(135000),
      recibido: Colones.de(90000),
    );
  }

  @override
  Future<List<TotalDelPeriodo>> serieMensualDe(int anio) async {
    consultados.add('serie $anio');
    return <TotalDelPeriodo>[
      for (int mes = 1; mes <= 12; mes++)
        TotalDelPeriodo.enCero(
          Periodo.mes(DiaContable.deTexto('$anio-${mes.toString().padLeft(2, '0')}-01')),
        ),
    ];
  }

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
  group('ConsultarTotalesDePeriodo — el camino feliz', () {
    test('el agregado de un rango llega tal cual', () async {
      final _Documentos documentos = _Documentos();

      final TotalDelPeriodo t = await ConsultarTotalesDePeriodo(documentos).total(
        permiso: await _delPropietario(),
        idUsuario: 'id-rafael',
        periodo: _mes,
      );

      expect(t.facturas, 3);
      expect(t.vendido, Colones.de(135000));
      expect(t.recibido, Colones.de(90000));
      expect(documentos.consultados, <String>['total 2026-09-01..2026-09-30']);
    });

    test('la serie llega con sus doce meses', () async {
      final _Documentos documentos = _Documentos();

      final List<TotalDelPeriodo> serie =
          await ConsultarTotalesDePeriodo(documentos).serieMensual(
        permiso: await _delPropietario(),
        idUsuario: 'id-rafael',
        anio: 2026,
      );

      expect(serie, hasLength(12));
      expect(documentos.consultados, <String>['serie 2026']);
    });

    test('el caso de uso NO recalcula nada: pasa lo que el puerto devuelve', () async {
      final _Documentos documentos = _Documentos();

      final List<TotalDelPeriodo> serie =
          await ConsultarTotalesDePeriodo(documentos).serieMensual(
        permiso: await _delPropietario(),
        idUsuario: 'id-rafael',
        anio: 2026,
      );

      expect(serie.every((TotalDelPeriodo t) => t.facturas == 0), isTrue);
    });
  });

  group('ConsultarTotalesDePeriodo — el permiso, en LAS DOS puertas (B-01 de la historia)', () {
    test('`total` lo exige antes de leer, y el repositorio no se toca', () async {
      final _Documentos documentos = _Documentos();

      await expectLater(
        ConsultarTotalesDePeriodo(documentos).total(
          permiso: await _delPropietario(),
          idUsuario: 'otro-usuario',
          periodo: _mes,
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(
        documentos.consultados,
        isEmpty,
        reason: 'El efecto que se impide es LEER. Con `exigirPara` después de la consulta, los '
            'números ya estarían en memoria cuando llega el rechazo.',
      );
    });

    test('`serieMensual` TAMBIÉN lo exige antes de leer', () async {
      final _Documentos documentos = _Documentos();

      await expectLater(
        ConsultarTotalesDePeriodo(documentos).serieMensual(
          permiso: await _delPropietario(),
          idUsuario: 'otro-usuario',
          anio: 2026,
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(documentos.consultados, isEmpty);
    });

    test('la colaboradora no llega: la fila es de propietario solamente', () async {
      expect(await _permisoPara(_gabriela), isA<Denegado>());
    });

    test('el permiso es de `consultarCierreYReportes` y no de otra acción', () async {
      final _Documentos documentos = _Documentos();
      final PermisoSensible permiso = await _delPropietario();

      await expectLater(
        ConsultarTotalesDePeriodo(documentos).total(
          permiso: permiso,
          idUsuario: 'id-rafael',
          periodo: _mes,
        ),
        completes,
      );
    });
  });
}
