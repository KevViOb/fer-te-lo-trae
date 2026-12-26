/// Hace una cuenta larga fuera del hilo de la pantalla.
abstract interface class TrabajoAparte {
  /// [trabajo] se copia al otro hilo con todo lo que capture.
  Future<T> hacer<T>(T Function() trabajo);
}
