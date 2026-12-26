import '../../dominio/caja/cierre_de_caja.dart';
import '../../dominio/caja/dia_contable.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/repositorio_documentos.dart';

/// Cómo cerró un día del negocio.
class ConsultarCierreDeCaja {
  const ConsultarCierreDeCaja(this._documentos);

  final RepositorioDocumentos _documentos;

  /// El cierre de [dia].
  Future<CierreCaja> ejecutar({
    required PermisoSensible permiso,
    required String idUsuario,
    required DiaContable dia,
  }) async {
    permiso.exigirPara(Accion.consultarCierreYReportes, idUsuario);

    return _documentos.cierreDe(dia);
  }
}
