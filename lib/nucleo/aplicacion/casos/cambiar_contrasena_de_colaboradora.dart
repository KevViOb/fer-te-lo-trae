import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../../seguridad/creador_de_credenciales.dart';
import '../../seguridad/credencial.dart';
import '../../seguridad/persona_del_negocio.dart';
import '../../seguridad/politica_contrasena.dart';
import '../../seguridad/usuario.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_usuarios.dart';
import '../puertos/salida/transacciones.dart';
import 'fallos_de_usuarios.dart';

/// El propietario le define otra contraseña a la colaboradora que olvidó la suya.
class CambiarContrasenaDeColaboradora {
  const CambiarContrasenaDeColaboradora({
    required RepositorioUsuarios usuarios,
    required CreadorDeCredenciales credenciales,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _usuarios = usuarios,
        _credenciales = credenciales,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioUsuarios _usuarios;
  final CreadorDeCredenciales _credenciales;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// [permiso] tiene que ser de `administrarUsuarios` y de [idUsuario], que es el propietario.
  Future<void> ejecutar({
    required PermisoSensible permiso,
    required String idUsuario,
    required String contrasena,
  }) async {
    permiso.exigirPara(Accion.administrarUsuarios, idUsuario);

    PoliticaContrasena.exigir(contrasena);
    final Usuario? colaboradora = await _usuarios.porId(PersonaDelNegocio.colaboradora.id);
    if (colaboradora == null) {
      throw const SinColaboradora();
    }

    final Credencial credencial = await _credenciales.desde(contrasena);
    final DateTime ahora = _reloj.momentoActual;

    await _ejecutor.en((UnidadDeTrabajo uow) async {
      await _usuarios.cambiarCredencial(
        colaboradora.conCredencial(credencial).conIntentosFallidos(0),
        uow,
      );
      await _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: ahora,
          tipo: AsientoDeUsuarios.contrasenaCambiada,
          detalle: 'Se definió otra contraseña para ${colaboradora.nombre}',
          idAutor: idUsuario,
        ),
        uow: uow,
      );
    });
  }
}
