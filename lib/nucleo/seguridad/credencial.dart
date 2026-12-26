/// Con qué se produjo un hash de contraseña.
class ParametrosDeDerivacion {
  const ParametrosDeDerivacion({
    required this.algoritmo,
    required this.iteraciones,
  });

  final String algoritmo;
  final int iteraciones;

  @override
  bool operator ==(Object other) =>
      other is ParametrosDeDerivacion &&
      other.algoritmo == algoritmo &&
      other.iteraciones == iteraciones;

  @override
  int get hashCode => Object.hash(algoritmo, iteraciones);

  @override
  String toString() => '$algoritmo x$iteraciones';
}

/// La contraseña de un usuario, tal como se guarda.
class Credencial {
  const Credencial({
    required this.parametros,
    required this.sal,
    required this.hash,
  });

  final ParametrosDeDerivacion parametros;

  /// Aleatoria y distinta por contraseña, para que dos contraseñas iguales no produzcan el mismo
  /// hash y una tabla precalculada no sirva.
  final List<int> sal;

  final List<int> hash;

  /// Compara dos hashes sin cortar en la primera diferencia.
  static bool coincide(List<int> a, List<int> b) {
    if (a.length != b.length) {
      return false;
    }
    int diferencia = 0;
    for (int i = 0; i < a.length; i++) {
      diferencia |= a[i] ^ b[i];
    }
    return diferencia == 0;
  }
}
