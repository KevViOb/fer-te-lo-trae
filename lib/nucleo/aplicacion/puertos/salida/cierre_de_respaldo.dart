import 'dart:typed_data';

import 'contenido_de_respaldo.dart';

/// El archivo recién armado no se pudo volver a abrir igual, o no se podría restaurar.
final class RespaldoSinComprobar implements Exception {
  const RespaldoSinComprobar();
}

/// El [archivo], y lo que se leyó de sus bytes al volver a abrirlo.
typedef RespaldoCerrado = ({Uint8List archivo, ContenidoDeRespaldo leido});

/// El archivo que sale del equipo, cifrado con la contraseña del propietario.
abstract interface class CierreDeRespaldo {
  /// Lo cierra y lo reabre con otra clave, derivada aparte.
  Future<RespaldoCerrado> cerrar(ContenidoDeRespaldo contenido, String contrasena);

  /// Lanza un [RespaldoRechazado] si no se puede usar.
  Future<ContenidoDeRespaldo> abrir(Uint8List archivo, String contrasena);
}
