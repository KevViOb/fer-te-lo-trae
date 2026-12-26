/// Cómo respondió el dispositivo cuando se le pidió el segundo factor.
enum ResultadoSegundoFactor {
  /// La persona probó su identidad ante el dispositivo.
  concedido,

  /// La persona canceló, o la verificación falló.
  negado,

  /// El equipo no tiene biometría ni bloqueo configurado, o no tiene sensor.
  noConfigurado,

  /// El sistema bloqueó la biometría por demasiados intentos fallidos seguidos.
  bloqueadoTemporalmente,
}

/// Pide al propio dispositivo que verifique a quien está operando.
abstract interface class SegundoFactor {
  /// Si el equipo tiene huella, rostro o PIN configurados.
  Future<bool> disponible();

  Future<ResultadoSegundoFactor> solicitar(String motivo);
}
