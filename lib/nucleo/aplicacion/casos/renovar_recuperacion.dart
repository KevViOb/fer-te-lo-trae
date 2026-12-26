import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../../seguridad/recuperacion.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_recuperacion.dart';
import '../puertos/salida/transacciones.dart';
import 'preparar_recuperacion.dart';

/// El propietario reemplaza la contraseña de recuperación porque perdió la que tenía.
class RenovarRecuperacion {
  const RenovarRecuperacion({
    required RepositorioRecuperacion recuperaciones,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _recuperaciones = recuperaciones,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioRecuperacion _recuperaciones;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// [permiso] tiene que ser de `administrarUsuarios` y de [idUsuario], que es el propietario.
  Future<void> ejecutar({
    required PermisoSensible permiso,
    required String idUsuario,
    required RecuperacionPreparada nueva,
  }) async {
    permiso.exigirPara(Accion.administrarUsuarios, idUsuario);

    final Recuperacion? vigente = await _recuperaciones.vigente();
    final DateTime ahora = _reloj.momentoActual;
    final Recuperacion laNueva = Recuperacion(credencial: nueva.credencial, creadaEn: ahora);

    await _ejecutor.en((UnidadDeTrabajo uow) async {
      if (vigente == null) {
        await _recuperaciones.iniciar(laNueva, uow);
      } else {
        await _recuperaciones.reemplazar(
          hashLeido: vigente.credencial.hash,
          nueva: laNueva,
          uow: uow,
        );
      }
      await _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: ahora,
          tipo: AsientoDeUsuarios.recuperacionRenovada,
          detalle: 'Se generó otra contraseña de recuperación',
          idAutor: idUsuario,
        ),
        uow: uow,
      );
    });
  }
}
