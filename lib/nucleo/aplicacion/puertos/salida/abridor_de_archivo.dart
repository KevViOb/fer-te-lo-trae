import 'dart:typed_data';

/// Trae un archivo que la persona elija.
abstract interface class AbridorDeArchivo {
  /// Nulo si canceló.
  Future<Uint8List?> abrir();
}
