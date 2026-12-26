import '../../../dominio/cliente/cliente.dart';
import 'transacciones.dart';

/// Se quiso corregir un cliente que no está.
class ClienteNoEncontrado implements Exception {
  const ClienteNoEncontrado(this.id);

  final String id;

  @override
  String toString() => 'ClienteNoEncontrado: no hay ningún cliente con el identificador $id';
}

/// El cliente ya no está como se leyó.
class ClienteCambiado implements Exception {
  const ClienteCambiado(this.actual);

  final Cliente actual;

  @override
  String toString() => 'ClienteCambiado: el cliente cambió desde que se leyó';
}

/// Guardar y recuperar los clientes del negocio.
abstract interface class RepositorioClientes {
  /// Da de alta un cliente dentro de la transacción que también avanzó su código.
  Future<void> guardar(Cliente cliente, UnidadDeTrabajo uow);

  /// Cambia nombre, WhatsApp y correo.
  Future<void> actualizarDatos(
    Cliente cliente, {
    required Cliente leido,
    required UnidadDeTrabajo uow,
  });

  Future<Cliente?> porId(String id);

  /// Los clientes cuyo código, nombre, WhatsApp o correo contengan [texto], para elegir a quién se
  /// le factura.
  Future<List<Cliente>> buscar(String texto);
}
