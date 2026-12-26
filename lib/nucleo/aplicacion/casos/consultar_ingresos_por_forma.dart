import '../../dominio/caja/ingresos_por_forma.dart';
import '../../dominio/caja/periodo.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/repositorio_documentos.dart';

/// Por dónde entró el dinero de un período.
class ConsultarIngresosPorForma {
  const ConsultarIngresosPorForma(this._documentos);

  final RepositorioDocumentos _documentos;

  /// El desglose de [periodo], que puede ser un día, una semana o un año.
  Future<IngresosPorForma> ejecutar({
    required PermisoSensible permiso,
    required String idUsuario,
    required Periodo periodo,
  }) async {
    permiso.exigirPara(Accion.consultarCierreYReportes, idUsuario);

    return _documentos.ingresosPorFormaDe(periodo);
  }
}
