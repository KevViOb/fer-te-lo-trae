/// Por qué no se pudo crear un usuario o cambiarle la contraseña.
library;

/// Se quiso crear al propietario en un equipo que ya tiene usuarios.
class YaHayUsuarios implements Exception {
  const YaHayUsuarios();

  @override
  String toString() => 'YaHayUsuarios: el propietario se crea una sola vez, en un equipo sin usuarios';
}

/// La contraseña inicial no habilita a crear el usuario.
class LaInicialNoSirve implements Exception {
  const LaInicialNoSirve();

  @override
  String toString() => 'LaInicialNoSirve: hay que volver a empezar desde el ingreso';
}

/// Ya hay una colaboradora, y cabe una sola.
class ColaboradoraYaExiste implements Exception {
  const ColaboradoraYaExiste(this.nombre);

  /// Cómo se llama la que ya está, para que el mensaje la pueda nombrar.
  final String nombre;

  @override
  String toString() => 'ColaboradoraYaExiste: ya está $nombre';
}

/// Todavía no hay ninguna colaboradora a quien cambiarle la contraseña.
class SinColaboradora implements Exception {
  const SinColaboradora();

  @override
  String toString() => 'SinColaboradora: este equipo no tiene colaboradora';
}

/// El nombre está vacío o tiene solo espacios.
class NombreDeUsuarioVacio implements Exception {
  const NombreDeUsuarioVacio();

  @override
  String toString() => 'NombreDeUsuarioVacio: el usuario necesita un nombre';
}

/// El nombre es el de otro usuario, sin mirar mayúsculas ni tildes.
class NombreDeUsuarioRepetido implements Exception {
  const NombreDeUsuarioRepetido(this.nombre);

  /// Cómo está escrito el que ya existe, que puede no ser igual a lo que se escribió ahora.
  final String nombre;

  @override
  String toString() => 'NombreDeUsuarioRepetido: ya existe $nombre';
}
