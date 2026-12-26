import 'guardia_de_soporte.dart';

/// Si el modo soporte está activo, y hasta cuándo.
class EstadoDeSoporte {
  const EstadoDeSoporte(this._guardia);

  final GuardiaDeSoporte _guardia;

  /// Hasta cuándo sirve, o nulo si está apagado.
  Future<DateTime?> ejecutar() async => (await _guardia.vigente())?.venceEn;
}
