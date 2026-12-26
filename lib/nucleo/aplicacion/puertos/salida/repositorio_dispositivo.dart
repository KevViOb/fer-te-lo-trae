import '../../../dominio/numeracion/dispositivo.dart';
import 'transacciones.dart';

/// La identidad de este equipo.
abstract interface class RepositorioDispositivo {
  /// El equipo de esta instalación, o nulo si todavía no se eligió.
  Future<Dispositivo?> registrado();

  /// Lo registra por única vez.
  Future<void> registrar(Dispositivo dispositivo, UnidadDeTrabajo uow);
}
