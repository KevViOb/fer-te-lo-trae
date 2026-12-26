import '../../../seguridad/usuario.dart';
import 'transacciones.dart';

/// Se intentó crear un usuario que ya existe.
class UsuarioRepetido implements Exception {
  const UsuarioRepetido(this.id);

  final String id;

  @override
  String toString() => 'UsuarioRepetido: ya hay un usuario que choca con $id';
}

/// Se quiso crear un usuario para soporte, que no tiene.
class UsuarioDeSoporte implements Exception {
  const UsuarioDeSoporte();

  @override
  String toString() => 'UsuarioDeSoporte: soporte no tiene usuario';
}

/// Se quiso cambiar la contraseña de un usuario que no está en la base.
class UsuarioInexistente implements Exception {
  const UsuarioInexistente(this.id);

  final String id;

  @override
  String toString() => 'UsuarioInexistente: no hay ningún usuario $id';
}

/// La contraseña guardada ya no es la que se leyó.
class CredencialQueCambio implements Exception {
  const CredencialQueCambio(this.id);

  final String id;

  @override
  String toString() => 'CredencialQueCambio: la de $id cambió entre la lectura y la escritura';
}

/// Guardar y recuperar usuarios, sus credenciales y su estado de bloqueo.
abstract interface class RepositorioUsuarios {
  /// El usuario que se llama [nombre], según `Usuario.seLlama`.
  Future<Usuario?> porNombre(String nombre);

  Future<Usuario?> porId(String id);

  /// El propietario del negocio.
  Future<Usuario?> propietario();

  /// Todos, que son dos como máximo.
  Future<List<Usuario>> todos();

  /// Da de alta a [usuario].
  Future<void> crear(Usuario usuario, UnidadDeTrabajo uow);

  /// Le guarda a un usuario que existe la credencial y el estado de bloqueo de [usuario].
  Future<void> cambiarCredencial(Usuario usuario, UnidadDeTrabajo uow, {List<int>? hashLeido});

  /// Guarda el contador y la espera de [usuario] después de comprobar su contraseña, y nada más.
  Future<void> anotarIntentos(Usuario usuario);

  /// Lo mismo que [anotarIntentos], y además guarda la credencial de [usuario], que es la misma
  /// contraseña derivada con los parámetros vigentes.
  Future<void> reparametrizar(Usuario usuario, {required List<int> hashLeido});

  Future<int> cantidad();

  /// Cuándo se creó al propietario en este equipo, sin pasar de [hasta], o nulo si no consta.
  Future<DateTime?> altaDelPropietario({required DateTime hasta});
}
