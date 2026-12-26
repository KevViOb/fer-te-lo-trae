import '../../seguridad/contrasena_de_recuperacion.dart';
import '../../seguridad/creador_de_credenciales.dart';
import '../../seguridad/credencial.dart';

/// Una contraseña de recuperación lista para mostrarse, con lo que se va a guardar de ella.
class RecuperacionPreparada {
  const RecuperacionPreparada._({required this.contrasena, required this.credencial});

  /// Lo que se le muestra a la persona, una sola vez.
  final ContrasenaDeRecuperacion contrasena;

  /// Lo que se guarda.
  final Credencial credencial;

  @override
  String toString() => 'RecuperacionPreparada(oculta)';
}

/// Genera una contraseña de recuperación para mostrarla.
class PrepararRecuperacion {
  /// [generarAzar] tiene que ser criptográfico, el mismo que genera las sales.
  const PrepararRecuperacion({
    required CreadorDeCredenciales credenciales,
    required List<int> Function(int) generarAzar,
  })  : _credenciales = credenciales,
        _generarAzar = generarAzar;

  final CreadorDeCredenciales _credenciales;
  final List<int> Function(int) _generarAzar;

  Future<RecuperacionPreparada> ejecutar() async {
    final ContrasenaDeRecuperacion contrasena =
        ContrasenaDeRecuperacion.desdeBytes(_generarAzar(ContrasenaDeRecuperacion.bytes));
    return RecuperacionPreparada._(
      contrasena: contrasena,
      credencial: await _credenciales.desde(contrasena.paraDerivar),
    );
  }
}
