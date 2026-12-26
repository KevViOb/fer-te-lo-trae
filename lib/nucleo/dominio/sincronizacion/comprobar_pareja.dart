import 'equipo_presentado.dart';

/// Si dos equipos pueden sincronizar entre sí, visto desde uno de los dos.
sealed class ResultadoDePareja {
  const ResultadoDePareja();
}

final class ParejaCompatible extends ResultadoDePareja {
  const ParejaCompatible();
}

/// Por qué no pueden.
sealed class ParejaIncompatible extends ResultadoDePareja {
  const ParejaIncompatible();
}

/// El otro es este mismo equipo.
final class EsEsteMismoEquipo extends ParejaIncompatible {
  const EsEsteMismoEquipo();
}

/// Los dos numeran dentro del mismo tramo.
final class MismoBloque extends ParejaIncompatible {
  const MismoBloque();
}

/// La aplicación de este equipo es más vieja que la del otro.
final class HayQueActualizarEste extends ParejaIncompatible {
  const HayQueActualizarEste();
}

/// La aplicación del otro es más vieja que la de este.
final class HayQueActualizarElOtro extends ParejaIncompatible {
  const HayQueActualizarElOtro();
}

/// Este lado los ve compatibles y el otro contestó que no.
final class RechazadaPorElOtro extends ParejaIncompatible {
  const RechazadaPorElOtro();
}

/// La evalúan los dos lados.
ResultadoDePareja comprobarPareja(EquipoPresentado propio, EquipoPresentado ajeno) {
  if (propio.id == ajeno.id) {
    return const EsEsteMismoEquipo();
  }
  if (propio.bloque.sePisaCon(ajeno.bloque)) {
    return const MismoBloque();
  }
  if (propio.versionDeLaBase < ajeno.versionDeLaBase) {
    return const HayQueActualizarEste();
  }
  if (propio.versionDeLaBase > ajeno.versionDeLaBase) {
    return const HayQueActualizarElOtro();
  }
  return const ParejaCompatible();
}
