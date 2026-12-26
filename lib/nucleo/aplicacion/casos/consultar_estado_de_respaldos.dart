import '../puertos/salida/estado_de_respaldos.dart';

class ConsultarEstadoDeRespaldos {
  const ConsultarEstadoDeRespaldos(this._estado);

  final EstadoDeRespaldos _estado;

  Future<ResumenDeRespaldos> ejecutar() => _estado.resumen();
}
