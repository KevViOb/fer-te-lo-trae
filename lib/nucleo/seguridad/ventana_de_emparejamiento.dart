/// Por qué un código dejó de servir, o que todavía sirve.
enum EstadoDelCodigo {
  vigente,

  /// Pasaron los cinco minutos.
  vencido,

  /// Ya conectó una vez.
  usado,

  /// Lo quemaron los intentos fallidos.
  quemado,
}

/// Mientras esto lo admite, el código sirve.
class VentanaDeEmparejamiento {
  VentanaDeEmparejamiento({required this.abiertaEn});

  static const Duration vigencia = Duration(minutes: 5);
  static const int intentosPermitidos = 5;

  final DateTime abiertaEn;

  int _fallos = 0;
  bool _usado = false;

  /// En qué está el código.
  EstadoDelCodigo estado(DateTime ahora) {
    if (_usado) {
      return EstadoDelCodigo.usado;
    }
    if (_fallos >= intentosPermitidos) {
      return EstadoDelCodigo.quemado;
    }
    return queda(ahora) == Duration.zero ? EstadoDelCodigo.vencido : EstadoDelCodigo.vigente;
  }

  /// Lo que falta para que venza.
  Duration queda(DateTime ahora) {
    final Duration resto = abiertaEn.add(vigencia).difference(ahora);
    if (resto.isNegative) {
      return Duration.zero;
    }
    return resto > vigencia ? vigencia : resto;
  }

  /// Alguien se conectó con un código que no era.
  EstadoDelCodigo anotarFallo(DateTime ahora) {
    _fallos++;
    return estado(ahora);
  }

  /// El código correcto llegó.
  bool usar(DateTime ahora) {
    if (estado(ahora) != EstadoDelCodigo.vigente) {
      return false;
    }
    _usado = true;
    return true;
  }
}
