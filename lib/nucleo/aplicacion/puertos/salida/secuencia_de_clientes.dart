import '../../../dominio/cliente/resultado_de_codigo.dart';
import '../../../dominio/numeracion/bloque_de_numeracion.dart';
import 'transacciones.dart';

/// La cuenta de códigos de cliente del equipo, dentro del mismo tramo con el que numera sus
/// documentos.
abstract interface class SecuenciaDeClientes {
  /// Crea la cuenta arrancando en `bloque.desde - 1`.
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow);

  /// Entrega el siguiente código, o dice que el tramo se agotó.
  Future<ResultadoDeCodigo> siguiente(UnidadDeTrabajo uow);
}
