import '../../dominio/caja/periodo.dart';
import '../../dominio/documento/tasa_de_conversion.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/repositorio_documentos.dart';

/// Cuántas de las cotizaciones de un período terminaron en venta.
class ConsultarConversion {
  ConsultarConversion({required RepositorioDocumentos repositorio})
      : _repositorio = repositorio;

  final RepositorioDocumentos _repositorio;

  /// La tasa de conversión de [periodo].
  Future<TasaDeConversion> ejecutar(
    PermisoConcedido permiso,
    String idUsuario,
    Periodo periodo,
  ) async {
    permiso.exigirPara(Accion.consultarCierreYReportes, idUsuario);

    return _repositorio.conversionDe(periodo);
  }
}
