import '../../../seguridad/recuperacion.dart';
import 'transacciones.dart';

/// La contraseña de recuperación ya no es la que se leyó.
class RecuperacionQueCambio implements Exception {
  const RecuperacionQueCambio();

  @override
  String toString() =>
      'RecuperacionQueCambio: la contraseña de recuperación cambió entre la lectura y la escritura';
}

/// La contraseña de recuperación de este equipo, como hash.
abstract interface class RepositorioRecuperacion {
  /// La de este equipo, o nulo si nunca se generó.
  Future<Recuperacion?> vigente();

  /// Guarda la primera.
  Future<void> iniciar(Recuperacion recuperacion, UnidadDeTrabajo uow);

  /// Guarda el contador y la espera de [recuperacion] después de un intento fallido.
  Future<void> anotarIntento(Recuperacion recuperacion, UnidadDeTrabajo uow);

  /// Pone [nueva] en lugar de la que tenía [hashLeido].
  Future<void> reemplazar({
    required List<int> hashLeido,
    required Recuperacion nueva,
    required UnidadDeTrabajo uow,
  });
}
