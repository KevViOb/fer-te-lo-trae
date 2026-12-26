import 'contenido_de_respaldo.dart';

/// Lee todo lo que hay en la base, como estaba en un solo instante.
abstract interface class LectorDeLaBase {
  /// Con [conAcceso] lleva también los usuarios y la recuperación.
  Future<ContenidoDeRespaldo> todo({required bool conAcceso});
}
