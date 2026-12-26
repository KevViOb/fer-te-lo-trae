import 'dart:typed_data';

import '../../../dominio/sincronizacion/direccion_de_equipo.dart';
import '../../../seguridad/codigo_de_emparejamiento.dart';

/// Conectar este equipo con otro del negocio y darle al núcleo por dónde hablarle.
abstract interface class TransporteSincronizacion {
  /// Si este equipo está en alguna red donde pueda haber otro.
  Future<bool> hayRed();

  /// Empieza a escuchar.
  Future<EsperaEnLaRed> esperar({
    required CodigoDeEmparejamiento codigo,
    required PorteroDeLaEspera portero,
  });

  /// Busca en la red al equipo que muestra [codigo], o va a [direccion] si se la escribió.
  ConexionEnCurso conectar({required CodigoDeEmparejamiento codigo, DireccionDeEquipo? direccion});
}

/// Quien decide si el código todavía sirve.
abstract interface class PorteroDeLaEspera {
  /// Si vale la pena atender a alguien.
  bool get elCodigoSirve;

  /// La prueba no correspondía al código.
  bool intentoFallido();

  /// La prueba correspondía.
  bool codigoAcertado();

  /// Los dos lados quedaron con el mismo secreto.
  void conectado(CanalSeguro canal);
}

/// Un puerto abierto, y cómo encontrarlo.
abstract interface class EsperaEnLaRed {
  /// Lo que se le muestra a la persona para el plan B, una por red en la que está el equipo.
  List<String> get direcciones;

  /// Cierra el puerto, corta lo que estuviera a medias y suelta el código.
  Future<void> cerrar();
}

/// Una búsqueda o una conexión que todavía no terminó.
abstract interface class ConexionEnCurso {
  /// El canal, o un [FalloDeConexion].
  Future<CanalSeguro> get canal;

  /// La corta, y [canal] termina en [ConexionCancelada].
  Future<void> cancelar();
}

/// Los bytes entre los dos equipos, ya cifrados y autenticados.
abstract interface class CanalSeguro {
  /// Lo más que mide un mensaje.
  static const int largoMaximo = 64 * 1024;

  /// Cuántos mensajes se guardan sin que nadie los pida.
  static const int maximoSinLeer = 256;

  /// Lanza [CanalCerrado] si ya no hay a quién, y [ArgumentError] si pasa de [largoMaximo].
  Future<void> enviar(Uint8List mensaje);

  /// El siguiente, en el orden en que se mandaron.
  Future<Uint8List> recibir();

  /// Se completa cuando el canal se cierra, de este lado, del otro o porque se cortó la red.
  Future<void> get cerrado;

  /// Corta y tira las claves.
  Future<void> cerrar();
}

/// El canal ya no está.
final class CanalCerrado implements Exception {
  const CanalCerrado();
}

/// El sistema no dejó abrir ningún puerto.
final class NoSePudoEscuchar implements Exception {
  const NoSePudoEscuchar();
}

/// Por qué [ConexionEnCurso] no terminó en un canal.
sealed class FalloDeConexion implements Exception {
  const FalloDeConexion();
}

/// Nadie contestó.
final class NadieContesto extends FalloDeConexion {
  const NadieContesto();
}

/// La dirección escrita no es de una red privada.
final class DireccionFueraDeLaRed extends FalloDeConexion {
  const DireccionFueraDeLaRed();
}

/// El otro equipo no reconoció el código.
final class CodigoNoReconocido extends FalloDeConexion {
  const CodigoNoReconocido({required this.quemado});

  /// Si el otro equipo avisó que se acabaron los intentos.
  final bool quemado;
}

/// El otro equipo estaba atendiendo a un tercero.
final class OtroSeAdelanto extends FalloDeConexion {
  const OtroSeAdelanto();
}

/// Las dos aplicaciones no se saludan igual.
final class OtraFormaDeSaludar extends FalloDeConexion {
  const OtraFormaDeSaludar({required this.hayQueActualizarEste});

  final bool hayQueActualizarEste;
}

/// Contestó y la conexión se cortó antes de terminar.
final class SeCortoAntesDeConectar extends FalloDeConexion {
  const SeCortoAntesDeConectar();
}

/// La cortó quien la había pedido.
final class ConexionCancelada extends FalloDeConexion {
  const ConexionCancelada();
}
