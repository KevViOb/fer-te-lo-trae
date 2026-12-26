import '../../dominio/auditoria/asiento_bitacora.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_ingreso.dart';
import '../puertos/salida/transacciones.dart';

/// La persona vuelve a entrar en este equipo solo con su contraseña.
class ApagarIngresoConElEquipo {
  const ApagarIngresoConElEquipo({
    required RepositorioIngreso ingreso,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _ingreso = ingreso,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioIngreso _ingreso;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  Future<void> ejecutar(String idUsuario) => _ejecutor.en((UnidadDeTrabajo uow) async {
        if (!await _ingreso.apagar(idUsuario, uow)) {
          return;
        }
        await _bitacora.asentar(
          AsientoBitacora(
            id: _identificadores.nuevo(),
            momento: _reloj.momentoActual,
            tipo: AsientoDeIngreso.apagado,
            detalle: 'Vuelve a entrar solo con su contraseña en este equipo',
            idAutor: idUsuario,
          ),
          uow: uow,
        );
      });
}
