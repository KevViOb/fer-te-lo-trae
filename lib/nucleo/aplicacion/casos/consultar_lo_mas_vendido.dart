import '../../dominio/caja/lo_mas_vendido.dart';
import '../../dominio/caja/periodo.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/repositorio_documentos.dart';

/// Qué se vendió más en un período.
class ConsultarLoMasVendido {
  const ConsultarLoMasVendido(this._documentos);

  final RepositorioDocumentos _documentos;

  /// El reporte de [periodo], que puede ser un día, una semana o un año.
  Future<LoMasVendido> ejecutar({
    required PermisoSensible permiso,
    required String idUsuario,
    required Periodo periodo,
  }) async {
    permiso.exigirPara(Accion.consultarCierreYReportes, idUsuario);

    return _documentos.loMasVendidoDe(periodo);
  }
}
