import '../../dominio/numeracion/estado_de_tramo.dart';
import '../../dominio/numeracion/serie_de_numeracion.dart';
import '../puertos/salida/secuencia_de_documentos.dart';
import '../puertos/salida/transacciones.dart';

/// Preguntar cuántos números quedan, sin consumir ninguno.
class ConsultarEstadoDeNumeracion {
  const ConsultarEstadoDeNumeracion(this._secuencias);

  final SecuenciaDeDocumentos _secuencias;

  /// Si se llama desde adentro de una transacción, hay que pasarle su [uow].
  Future<EstadoDeTramo> de(SerieDeNumeracion serie, {UnidadDeTrabajo? uow}) =>
      _secuencias.estado(serie, uow: uow);
}
