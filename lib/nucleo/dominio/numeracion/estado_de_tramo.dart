/// En qué situación está el tramo de números de una serie.
sealed class EstadoDeTramo {
  const EstadoDeTramo();

  /// Cuántos números quedan por entregar, contando el que se entregaría ahora.
  int get restantes;
}

/// Queda margen de sobra.
final class Holgado extends EstadoDeTramo {
  const Holgado(this.restantes);

  @override
  final int restantes;
}

/// Quedan menos de [BloqueDeNumeracion.umbralDeAviso].
final class PorAgotarse extends EstadoDeTramo {
  const PorAgotarse(this.restantes);

  @override
  final int restantes;
}

/// No queda ninguno.
final class Agotado extends EstadoDeTramo {
  const Agotado();

  @override
  int get restantes => 0;
}
