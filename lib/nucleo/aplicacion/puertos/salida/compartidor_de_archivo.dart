import 'dart:typed_data';

/// Entrega el PDF por fuera de la aplicación.
abstract interface class CompartidorDeArchivo {
  /// Entrega [bytes] al sistema con el nombre [nombre].
  Future<bool> compartirPdf(Uint8List bytes, String nombre);
}
