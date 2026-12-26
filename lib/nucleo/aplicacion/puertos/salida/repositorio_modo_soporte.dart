import '../../../seguridad/modo_soporte.dart';
import 'transacciones.dart';

/// El modo soporte ya no es el que se leyó.
class ModoSoporteQueCambio implements Exception {
  const ModoSoporteQueCambio();

  @override
  String toString() => 'ModoSoporteQueCambio: cambió entre la lectura y la escritura';
}

/// El modo soporte de este equipo.
abstract interface class RepositorioModoSoporte {
  /// El guardado, esté vigente o no.
  Future<ModoSoporte?> guardado();

  /// Pone [modo] en lugar del que hubiera.
  Future<void> poner(ModoSoporte modo, UnidadDeTrabajo uow);

  /// Anota que [leido] se vio [ahora].
  Future<void> anotarVisto(ModoSoporte leido, DateTime ahora);

  /// Deja [leido] con [intentosFallidos] y su espera.
  Future<void> anotarIntentos(
    ModoSoporte leido,
    UnidadDeTrabajo uow, {
    required int intentosFallidos,
    DateTime? bloqueadoHasta,
  });

  Future<void> borrar(ModoSoporte leido, UnidadDeTrabajo uow);
}
