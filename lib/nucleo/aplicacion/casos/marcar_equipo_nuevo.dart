import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';

/// El propietario dice que este equipo nunca se había usado, y el aviso se apaga.
class MarcarEquipoNuevo {
  const MarcarEquipoNuevo({
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores;

  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  Future<void> ejecutar({required PermisoSensible permiso, required String idUsuario}) async {
    permiso.exigirPara(Accion.restaurarRespaldo, idUsuario);
    await _bitacora.asentar(AsientoBitacora(
      id: _identificadores.nuevo(),
      momento: _reloj.momentoActual,
      tipo: AsientoDeInstalacion.equipoNuevo,
      detalle: 'El propietario indicó que este equipo no se había usado antes',
      idAutor: idUsuario,
    ));
  }
}
