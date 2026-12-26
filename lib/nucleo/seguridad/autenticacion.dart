import '../aplicacion/puertos/salida/derivador_de_clave.dart';
import 'credencial.dart';
import 'usuario.dart';

/// Verificar una contraseña y decidir cuánto hay que esperar tras fallar.
class Autenticacion {
  const Autenticacion(this._derivador);

  final DerivadorDeClave _derivador;

  /// A partir de cuántos fallos empieza la espera.
  static const int fallosAntesDeEsperar = 5;

  /// Tope de la espera.
  static const Duration esperaMaxima = Duration(minutes: 15);

  /// Cuánto hay que esperar después de [intentosFallidos] seguidos.
  static Duration esperaPara(int intentosFallidos) {
    if (intentosFallidos < fallosAntesDeEsperar) {
      return Duration.zero;
    }
    final int duplicaciones = intentosFallidos - fallosAntesDeEsperar;
    if (duplicaciones >= 32) {
      return esperaMaxima;
    }
    final Duration calculada = Duration(seconds: 30 * (1 << duplicaciones));
    return calculada > esperaMaxima ? esperaMaxima : calculada;
  }

  bool bloqueado(Usuario usuario, DateTime ahora) => enEspera(usuario.bloqueadoHasta, ahora);

  /// La misma pregunta para la contraseña de recuperación, que tiene su propio contador.
  static bool enEspera(DateTime? hasta, DateTime ahora) =>
      hasta != null && hasta.isAfter(ahora) && hasta.difference(ahora) <= esperaMaxima;

  /// Deriva [contrasena] con los parámetros guardados en la credencial, no con los vigentes.
  Future<bool> credencialCoincide(Credencial credencial, String contrasena) async {
    final List<int> derivada = await _derivador.derivar(
      contrasena: contrasena,
      sal: credencial.sal,
      parametros: credencial.parametros,
    );
    return Credencial.coincide(derivada, credencial.hash);
  }
}
