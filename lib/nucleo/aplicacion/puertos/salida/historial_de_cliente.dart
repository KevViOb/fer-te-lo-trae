import '../../../dominio/cliente/compras_de_cliente.dart';

/// Lo que un cliente ha comprado.
abstract interface class HistorialDeCliente {
  /// Sus facturas, anuladas incluidas, de la más nueva a la más vieja.
  Future<List<CompraDeCliente>> de(String clienteId);
}
