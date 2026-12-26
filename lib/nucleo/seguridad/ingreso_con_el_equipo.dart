/// Quién puede entrar con la huella, el rostro o el PIN de este equipo.
class IngresoConElEquipo {
  const IngresoConElEquipo({required this.idUsuario, required this.contrasenaEn});

  /// Cada cuánto hay que escribir la contraseña igual, para que no se olvide.
  static const Duration cada = Duration(days: 30);

  /// Lo que puede atrasarse el reloj sin pedirla.
  static const Duration holgura = Duration(minutes: 5);

  final String idUsuario;

  /// La última vez que esa persona escribió su contraseña en este equipo.
  final DateTime contrasenaEn;

  /// También si atrasaron el reloj.
  bool pideContrasenaEn(DateTime ahora) =>
      !ahora.isBefore(contrasenaEn.add(cada)) || ahora.isBefore(contrasenaEn.subtract(holgura));
}
