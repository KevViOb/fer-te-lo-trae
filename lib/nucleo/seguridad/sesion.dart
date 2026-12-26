import 'rol.dart';

/// Quién está usando la aplicación ahora.
class Sesion {
  const Sesion({
    required this.idUsuario,
    required this.nombre,
    required this.rol,
  });

  final String idUsuario;
  final String nombre;
  final Rol rol;
}
