import '../../dominio/caja/periodo.dart';
import '../../dominio/caja/total_del_periodo.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/repositorio_documentos.dart';

/// Los totales por semana, mes y año.
class ConsultarTotalesDePeriodo {
  const ConsultarTotalesDePeriodo(this._documentos);

  final RepositorioDocumentos _documentos;

  /// El agregado de un rango completo.
  Future<TotalDelPeriodo> total({
    required PermisoSensible permiso,
    required String idUsuario,
    required Periodo periodo,
  }) async {
    permiso.exigirPara(Accion.consultarCierreYReportes, idUsuario);

    return _documentos.totalDe(periodo);
  }

  /// Una fila por mes del año, siempre doce.
  Future<List<TotalDelPeriodo>> serieMensual({
    required PermisoSensible permiso,
    required String idUsuario,
    required int anio,
  }) async {
    permiso.exigirPara(Accion.consultarCierreYReportes, idUsuario);

    return _documentos.serieMensualDe(anio);
  }
}
