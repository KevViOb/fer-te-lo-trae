/// El código con el que el negocio identifica a un cliente.
class CodigoCliente {
  const CodigoCliente(this.valor);

  final int valor;

  /// Cuántos dígitos se muestran.
  static const int digitos = 4;

  String get presentado => valor.toString().padLeft(digitos, '0');

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is CodigoCliente && other.valor == valor;

  @override
  int get hashCode => valor.hashCode;

  @override
  String toString() => presentado;
}
