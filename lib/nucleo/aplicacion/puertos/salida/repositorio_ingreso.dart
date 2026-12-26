import '../../../seguridad/ingreso_con_el_equipo.dart';
import '../../../seguridad/usuario.dart';
import 'transacciones.dart';

/// Quién entró de último, por su identidad, y quién puede entrar con el equipo.
typedef IngresoGuardado = ({String? ultimo, IngresoConElEquipo? conElEquipo});

/// Lo que este equipo recuerda del ingreso.
abstract interface class RepositorioIngreso {
  Future<IngresoGuardado> guardado();

  /// Anota que [idUsuario] entró.
  Future<void> recordar(String idUsuario, {DateTime? contrasenaEn});

  /// Deja que solo [usuario] entre con el equipo.
  Future<void> activar(Usuario usuario, DateTime contrasenaEn, UnidadDeTrabajo uow);

  /// Que la próxima vez [idUsuario] escriba su contraseña, aunque no hayan pasado los 30 días.
  Future<void> exigirContrasena(String idUsuario);

  /// `false` si no lo tenía activado [idUsuario], y entonces no toca nada.
  Future<bool> apagar(String idUsuario, UnidadDeTrabajo uow);
}
