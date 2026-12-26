import '../../../dominio/auditoria/asiento_bitacora.dart';
import 'contenido_de_respaldo.dart';

/// Este equipo ya tiene ventas, cotizaciones o clientes.
final class EquipoConDatos implements Exception {
  const EquipoConDatos();
}

/// Este equipo ya tiene usuarios, y no se dio el permiso de uno.
final class HayUsuarios implements Exception {
  const HayUsuarios();
}

/// Se cortó antes de terminar.
final class RestauracionSinTerminar implements Exception {
  const RestauracionSinTerminar();
}

/// Pone el contenido de un respaldo en un equipo que no tiene nada que perder.
abstract interface class RestauradorDeLaBase {
  /// Si no hay ventas, cotizaciones ni clientes.
  Future<bool> estaVacia();

  /// Si [contenido] se podría restaurar.
  Future<void> comprobar(ContenidoDeRespaldo contenido);

  /// Arma aparte, migra, comprueba y copia en una sola transacción.
  Future<void> ponerEnBaseVacia(
    ContenidoDeRespaldo contenido, {
    required AsientoBitacora asiento,
    required bool sinUsuarios,
  });
}
