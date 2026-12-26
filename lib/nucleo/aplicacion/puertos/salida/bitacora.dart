import '../../../dominio/auditoria/asiento_bitacora.dart';
import 'transacciones.dart';

/// Asentar hechos sensibles.
abstract interface class Bitacora {
  /// Con [uow], el asiento entra en esa transacción y comparte su suerte.
  Future<void> asentar(AsientoBitacora asiento, {UnidadDeTrabajo? uow});
}
