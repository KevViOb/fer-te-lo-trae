import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../../seguridad/modo_soporte.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_modo_soporte.dart';
import '../puertos/salida/transacciones.dart';
import 'guardia_de_soporte.dart';

/// El propietario cierra el modo soporte antes de que caduque.
class ApagarSoporte {
  const ApagarSoporte({
    required GuardiaDeSoporte guardia,
    required RepositorioModoSoporte repositorio,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _guardia = guardia,
        _repositorio = repositorio,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final GuardiaDeSoporte _guardia;
  final RepositorioModoSoporte _repositorio;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// [permiso] tiene que ser de `apagarModoSoporte` y de [idUsuario].
  Future<void> ejecutar({
    required PermisoConcedido permiso,
    required String idUsuario,
  }) async {
    permiso.exigirPara(Accion.apagarModoSoporte, idUsuario);

    while (true) {
      final ModoSoporte? modo = await _guardia.vigente();
      if (modo == null) {
        return;
      }
      try {
        await _ejecutor.en((UnidadDeTrabajo uow) async {
          await _repositorio.borrar(modo, uow);
          await _bitacora.asentar(
            AsientoBitacora(
              id: _identificadores.nuevo(),
              momento: _reloj.momentoActual,
              tipo: AsientoDeSoporte.apagado,
              detalle: 'Se apagó antes de las 72 horas',
              idAutor: idUsuario,
            ),
            uow: uow,
          );
        });
        return;
      } on ModoSoporteQueCambio {
        // Un fallo acá no cambia el resultado.
      }
    }
  }
}
