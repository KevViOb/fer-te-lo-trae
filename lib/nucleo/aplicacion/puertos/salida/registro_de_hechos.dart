import '../../../dominio/auditoria/hecho_asentado.dart';
import '../../../dominio/caja/dia_contable.dart';

/// Leer la bitácora.
abstract interface class RegistroDeHechos {
  /// Los hechos de los días de calendario de [desde] a [hasta], los dos incluidos, del más nuevo al
  /// más viejo.
  Future<List<HechoAsentado>> entre(
    DiaContable desde,
    DiaContable hasta, {
    required bool soloCambios,
  });

  /// El antes y el después de uno, o nulo si no existe.
  Future<ValoresDelHecho?> valoresDe(String id);

  /// El nombre de cada usuario de [ids] que está en este equipo, por identificador.
  Future<Map<String, String>> nombresDePersonas(Set<String> ids);

  /// El nombre de HOY de cada cliente de [codigos] que está en este equipo, por código presentado.
  Future<Map<String, String>> nombresDeClientes(Set<String> codigos);
}
