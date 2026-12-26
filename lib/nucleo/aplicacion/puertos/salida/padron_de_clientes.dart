import '../../../dominio/cliente/cliente.dart';

/// Todos los clientes del negocio, para la pantalla que los muestra y los filtra.
abstract interface class PadronDeClientes {
  Future<List<Cliente>> todos();
}
