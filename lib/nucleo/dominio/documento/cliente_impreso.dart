import '../cliente/cliente.dart';

/// El cliente, tal como el papel lo nombra.
final class ClienteImpreso {
  /// Privado, por lo mismo que `DesgloseImpreso`.
  const ClienteImpreso._({required this.codigo, required this.nombre});

  factory ClienteImpreso.de(Cliente cliente) =>
      ClienteImpreso._(codigo: cliente.codigo.presentado, nombre: cliente.nombre);

  /// El código como se lee, con sus ceros.
  final String codigo;

  /// El nombre tal como quedó registrado.
  final String nombre;
}
