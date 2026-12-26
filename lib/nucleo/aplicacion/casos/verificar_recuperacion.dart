import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/autenticacion.dart';
import '../../seguridad/contrasena_de_recuperacion.dart';
import '../../seguridad/recuperacion.dart';
import '../../seguridad/usuario.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_recuperacion.dart';
import '../puertos/salida/repositorio_usuarios.dart';
import '../puertos/salida/transacciones.dart';
import '../../seguridad/veces_seguidas.dart';

/// Lo que puede pasar al escribir la contraseña de recuperación.
sealed class ResultadoDeRecuperacion {
  const ResultadoDeRecuperacion();
}

/// La prueba de que se escribió bien.
final class RecuperacionVerificada extends ResultadoDeRecuperacion {
  const RecuperacionVerificada._({
    required this.idPropietario,
    required this.nombreDeUsuario,
    required this.hashLeido,
  });

  final String idPropietario;

  /// Para mostrárselo.
  final String nombreDeUsuario;

  /// Cuál se verificó.
  final List<int> hashLeido;
}

/// No es la de este equipo, o está mal escrita.
final class RecuperacionIncorrecta extends ResultadoDeRecuperacion {
  const RecuperacionIncorrecta();
}

/// Hubo demasiados intentos y hay que esperar.
final class RecuperacionBloqueada extends ResultadoDeRecuperacion {
  const RecuperacionBloqueada(this.restante);

  final Duration restante;
}

/// Este equipo no tiene contraseña de recuperación.
final class SinRecuperacion extends ResultadoDeRecuperacion {
  const SinRecuperacion();
}

/// Comprueba la contraseña de recuperación de este equipo.
class VerificarRecuperacion {
  const VerificarRecuperacion({
    required RepositorioUsuarios usuarios,
    required RepositorioRecuperacion recuperaciones,
    required Autenticacion autenticacion,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _usuarios = usuarios,
        _recuperaciones = recuperaciones,
        _autenticacion = autenticacion,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioUsuarios _usuarios;
  final RepositorioRecuperacion _recuperaciones;
  final Autenticacion _autenticacion;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// [escrita] llega como la escribió la persona, con guiones o sin ellos.
  Future<ResultadoDeRecuperacion> ejecutar(String escrita) async {
    final DateTime ahora = _reloj.momentoActual;
    final Recuperacion? vigente = await _recuperaciones.vigente();
    final Usuario? propietario = await _usuarios.propietario();
    if (vigente == null || propietario == null) {
      return const SinRecuperacion();
    }

    final DateTime? hasta = vigente.bloqueadoHasta;
    if (hasta != null && Autenticacion.enEspera(hasta, ahora)) {
      await _bitacora.asentar(_asiento(ahora, 'Intento durante la espera por intentos fallidos'));
      return RecuperacionBloqueada(hasta.difference(ahora));
    }

    final bool coincide = await _autenticacion.credencialCoincide(
      vigente.credencial,
      ContrasenaDeRecuperacion.normalizar(escrita),
    );
    if (coincide) {
      return RecuperacionVerificada._(
        idPropietario: propietario.id,
        nombreDeUsuario: propietario.nombre,
        hashLeido: vigente.credencial.hash,
      );
    }

    final int fallos = vigente.intentosFallidos + 1;
    final Duration espera = Autenticacion.esperaPara(fallos);
    await _ejecutor.en((UnidadDeTrabajo uow) async {
      await _recuperaciones.anotarIntento(
        vigente.conIntentosFallidos(
          fallos,
          bloqueadoHasta: espera == Duration.zero ? null : ahora.add(espera),
        ),
        uow,
      );
      await _bitacora.asentar(
        _asiento(ahora, conLasSeguidas('Contraseña de recuperación incorrecta', fallos)),
        uow: uow,
      );
    });
    return const RecuperacionIncorrecta();
  }

  AsientoBitacora _asiento(DateTime ahora, String detalle) => AsientoBitacora(
        id: _identificadores.nuevo(),
        momento: ahora,
        tipo: AsientoDeUsuarios.recuperacionFallida,
        detalle: detalle,
      );
}
