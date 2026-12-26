import 'dart:typed_data';

/// Cómo terminó el pedido de guardar.
enum ResultadoDeGuardado { guardado, cancelado }

/// Deja un archivo donde la persona elija.
abstract interface class GuardadorDeArchivo {
  /// Propone [nombre] y escribe [bytes] donde se elija.
  Future<ResultadoDeGuardado> guardar(Uint8List bytes, String nombre);
}
