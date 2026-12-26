import '../../dominio/sincronizacion/comprobar_pareja.dart';
import '../../dominio/sincronizacion/equipo_presentado.dart';
import '../puertos/salida/transporte_sincronizacion.dart';

/// Cómo terminó de esperar el equipo que mostró el código.
sealed class ResultadoDeEspera {}

/// Cómo terminó el equipo donde se escribió el código.
sealed class ResultadoDeConexion {}

/// Los tres finales de dos equipos que ya probaron tener el mismo código.
sealed class ResultadoDePresentacion implements ResultadoDeEspera, ResultadoDeConexion {
  const ResultadoDePresentacion();
}

/// Los dos quedaron conectados, y los dos lo comprobaron.
final class EquiposConectados extends ResultadoDePresentacion {
  const EquiposConectados({required this.otro, required this.canal});

  final EquipoPresentado otro;

  final CanalSeguro canal;
}

/// El código era el correcto y aun así no pueden sincronizar.
final class ParejaRechazada extends ResultadoDePresentacion {
  const ParejaRechazada({required this.otro, required this.motivo});

  final EquipoPresentado otro;
  final ParejaIncompatible motivo;
}

/// Se cortó a medias.
final class ConexionCortada extends ResultadoDePresentacion {
  const ConexionCortada();
}

/// Este equipo no está en ninguna red.
final class SinRed implements ResultadoDeEspera, ResultadoDeConexion {
  const SinRed();
}

/// Se salió de la pantalla.
final class EmparejamientoCancelado implements ResultadoDeEspera, ResultadoDeConexion {
  const EmparejamientoCancelado();
}

/// El sistema no dejó abrir un puerto.
final class EsperaImposible implements ResultadoDeEspera {
  const EsperaImposible();
}

/// Pasaron los cinco minutos.
final class CodigoVencido implements ResultadoDeEspera {
  const CodigoVencido();
}

/// Se acabaron los intentos.
final class CodigoQuemado implements ResultadoDeEspera {
  const CodigoQuemado();
}

/// Lo que se escribió no puede ser un código.
final class CodigoMalEscrito implements ResultadoDeConexion {
  const CodigoMalEscrito();
}

/// Lo que se escribió no es una dirección.
final class DireccionMalEscrita implements ResultadoDeConexion {
  const DireccionMalEscrita();
}

/// La dirección no es de una red privada.
final class DireccionDeAfuera implements ResultadoDeConexion {
  const DireccionDeAfuera();
}

/// Nadie contestó en quince segundos, o en la dirección escrita.
final class EquipoNoEncontrado implements ResultadoDeConexion {
  const EquipoNoEncontrado();
}

/// El otro equipo no reconoció el código.
final class CodigoRechazado implements ResultadoDeConexion {
  const CodigoRechazado({required this.quemado});

  /// Si con éste se acabaron los intentos.
  final bool quemado;
}

/// El otro equipo está atendiendo a un tercero.
final class EquipoOcupado implements ResultadoDeConexion {
  const EquipoOcupado();
}

/// Las aplicaciones son tan distintas que no llegaron a presentarse.
final class AplicacionesDistintas implements ResultadoDeConexion {
  const AplicacionesDistintas({required this.hayQueActualizarEste});

  /// `true` si la vieja es la de este equipo; si no, la del otro.
  final bool hayQueActualizarEste;
}
