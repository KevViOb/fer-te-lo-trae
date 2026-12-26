import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/numeracion/equipo_del_negocio.dart';
import '../puertos/salida/almacen_de_copias.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/lector_de_la_base.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_dispositivo.dart';
import 'resultados_de_sincronizacion.dart';

/// La copia de todo que queda en la computadora al sincronizar.
class CopiaAutomatica {
  const CopiaAutomatica({
    required RepositorioDispositivo dispositivos,
    required LectorDeLaBase lector,
    required AlmacenDeCopias copias,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _dispositivos = dispositivos,
        _lector = lector,
        _copias = copias,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioDispositivo _dispositivos;
  final LectorDeLaBase _lector;
  final AlmacenDeCopias _copias;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  Future<CopiaDeSincronizacion> ejecutar(
      {required String idUsuario, void Function()? alCopiar}) async {
    try {
      if ((await _dispositivos.registrado())?.equipo != EquipoDelNegocio.computadora) {
        return CopiaDeSincronizacion.noCorresponde;
      }
      alCopiar?.call();
      await _copias.guardar(await _lector.todo(conAcceso: true));
      return CopiaDeSincronizacion.guardada;
    } catch (_) {
      try {
        await _bitacora.asentar(AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: _reloj.momentoActual,
          tipo: AsientoDeRespaldo.copiaFallida,
          detalle: 'No se pudo guardar la copia automática al sincronizar',
          idAutor: idUsuario,
        ));
      } catch (_) {
        // Un fallo acá no cambia el resultado.
      }
      return CopiaDeSincronizacion.fallida;
    }
  }
}
