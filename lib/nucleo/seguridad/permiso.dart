part of 'control_de_acceso.dart';

/// Cómo se confirmó la identidad antes de una operación sensible.
enum MedioDeVerificacion {
  /// Huella, rostro o PIN del propio dispositivo.
  biometria,

  /// La contraseña del propietario.
  contrasenaDelPropietario,
}

/// Lo que responde el control de acceso.
sealed class Permiso {
  const Permiso();
}

/// La operación no puede ocurrir.
final class Denegado extends Permiso {
  const Denegado(this.motivo);

  /// Redactado para mostrarse a la persona.
  final String motivo;
}

/// Lo que tienen en común los dos permisos que sí dejan operar.
sealed class PermisoConcedido extends Permiso {
  const PermisoConcedido({required this.idUsuario, required this.accion});

  final String idUsuario;
  final Accion accion;

  /// Lo llama la operación antes de producir cualquier efecto.
  void exigirPara(Accion accionEsperada, String idUsuarioEsperado) {
    if (accion != accionEsperada) {
      throw PermisoInvalido(
        'El permiso se otorgó para ${accion.name} y se está usando para '
        '${accionEsperada.name}',
      );
    }
    if (idUsuario != idUsuarioEsperado) {
      throw PermisoInvalido(
        'El permiso se otorgó a otra persona distinta de la que está operando',
      );
    }
  }
}

/// Autorizado por rol.
final class PermisoSimple extends PermisoConcedido {
  const PermisoSimple._({required super.idUsuario, required super.accion});
}

/// Autorizado por rol y con el segundo factor resuelto.
final class PermisoSensible extends PermisoConcedido {
  const PermisoSensible._({
    required super.idUsuario,
    required super.accion,
    required this.medio,
  });

  final MedioDeVerificacion medio;
}

/// Se intentó usar un permiso para algo que no es aquello para lo que se otorgó.
class PermisoInvalido implements Exception {
  const PermisoInvalido(this.mensaje);

  final String mensaje;

  @override
  String toString() => 'PermisoInvalido: $mensaje';
}
