import 'credencial.dart';
import 'usuario_inicial.dart';

/// La contraseña nueva no llega al mínimo.
class ContrasenaCorta implements Exception {
  const ContrasenaCorta();

  @override
  String toString() => 'ContrasenaCorta: lleva al menos ${PoliticaContrasena.largoMinimo} caracteres';
}

class ContrasenaInicial implements Exception {
  const ContrasenaInicial();

  @override
  String toString() => 'ContrasenaInicial: hay que elegir otra';
}

/// Los parámetros con los que se guardan las contraseñas hoy, y cuándo hay que actualizar una que
/// se guardó con otros.
class PoliticaContrasena {
  const PoliticaContrasena._();

  static const ParametrosDeDerivacion vigentes = ParametrosDeDerivacion(
    algoritmo: 'pbkdf2-hmac-sha256',
    iteraciones: 130000,
  );

  /// Lo mínimo que lleva una contraseña nueva, sin exigir símbolos ni mayúsculas.
  static const int largoMinimo = 8;

  /// `true` si [contrasena] llega al mínimo.
  static bool alcanzaElMinimo(String contrasena) => contrasena.runes.length >= largoMinimo;

  /// Lo que tiene que cumplir toda contraseña nueva.
  static void exigir(String contrasena) {
    if (!alcanzaElMinimo(contrasena)) {
      throw const ContrasenaCorta();
    }
    if (UsuarioInicial.esDeAlguien(contrasena)) {
      throw const ContrasenaInicial();
    }
  }

  /// Longitud de la sal, en bytes.
  static const int bytesDeSal = 16;

  /// Longitud de la clave derivada, en bits.
  static const int bitsDeClave = 256;

  /// `true` si una credencial guardada con [parametros] hay que volver a guardarla con los
  /// vigentes.
  static bool necesitaReparametrizar(ParametrosDeDerivacion parametros) {
    if (parametros.algoritmo != vigentes.algoritmo) {
      return true;
    }
    return parametros.iteraciones < vigentes.iteraciones;
  }
}
