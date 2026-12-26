import '../../../dominio/auditoria/asiento_bitacora.dart';
import '../../../dominio/sincronizacion/conjunto_de_registros.dart';
import '../../../dominio/sincronizacion/plan_de_fusion.dart';

/// Lo guardado cambió entre la foto y el momento de guardar.
class LoPropioCambio implements Exception {
  const LoPropioCambio();

  @override
  String toString() => 'LoPropioCambio: lo guardado ya no es lo que se leyó para sincronizar';
}

/// De dónde sale lo que se le manda al otro equipo, y dónde queda lo que se recibió.
abstract interface class AlmacenDeSincronizacion {
  /// Todo lo que viaja, leído en una sola transacción.
  Future<ConjuntoDeRegistros> foto();

  /// Si ya sincronizó con el equipo de esa instalación.
  Future<bool> conoce(String idDelEquipo);

  /// Guarda [plan], anota [asientos] y, si está, recuerda al equipo [recordar].
  Future<void> incorporar(PlanDeFusion plan,
      {required List<AsientoBitacora> asientos, String? recordar});
}
