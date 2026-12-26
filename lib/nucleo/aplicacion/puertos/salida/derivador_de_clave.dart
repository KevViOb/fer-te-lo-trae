import '../../../seguridad/credencial.dart';

/// Deriva una clave a partir de una contraseña, con un factor de trabajo deliberado.
abstract interface class DerivadorDeClave {
  /// La lista es de quien la pide y se puede escribir.
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  });
}
