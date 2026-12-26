import 'dart:typed_data';

import 'saludo.dart';
import 'tramas.dart';

/// Por qué el que espera no sigue con una conexión.
enum MotivoDeRechazo {
  codigoNoReconocido(1),

  /// No lo reconoció, y con ése se acabaron los intentos.
  codigoQuemado(2),

  /// Está atendiendo a otro.
  ocupado(3),

  /// Saluda con otra versión.
  otraVersion(4);

  const MotivoDeRechazo(this.numero);

  final int numero;

  Trama get trama =>
      Trama(TipoDeTrama.rechazo, Uint8List.fromList(<int>[numero, Saludo.version]));
}
