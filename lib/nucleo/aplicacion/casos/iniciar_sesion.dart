import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/politica_contrasena.dart';
import '../../seguridad/sesion.dart';
import '../../seguridad/usuario.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/derivador_de_clave.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_ingreso.dart';
import '../puertos/salida/repositorio_usuarios.dart';
import 'comprobar_contrasena.dart';

/// Lo que puede pasar al intentar entrar.
sealed class ResultadoInicioSesion {
  const ResultadoInicioSesion();
}

class SesionIniciada extends ResultadoInicioSesion {
  const SesionIniciada(this.sesion, {this.noSeRecordo});

  final Sesion sesion;

  /// Por qué no se pudo anotar quién entró, o nulo.
  final Object? noSeRecordo;
}

/// Usuario inexistente o contraseña equivocada.
class CredencialInvalida extends ResultadoInicioSesion {
  const CredencialInvalida();
}

class AccesoBloqueado extends ResultadoInicioSesion {
  const AccesoBloqueado(this.restante);

  final Duration restante;
}

/// Entrar a la aplicación como quien uno es.
class IniciarSesion {
  IniciarSesion({
    required RepositorioUsuarios repositorioUsuarios,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
    required ComprobarContrasena comprobar,
    required RepositorioIngreso ingreso,
    required DerivadorDeClave derivador,
    required List<int> Function(int) generarSal,
  })  : _repositorioUsuarios = repositorioUsuarios,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores,
        _comprobar = comprobar,
        _ingreso = ingreso,
        _derivador = derivador,
        _generarSal = generarSal;

  final RepositorioUsuarios _repositorioUsuarios;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;
  final ComprobarContrasena _comprobar;
  final RepositorioIngreso _ingreso;
  final DerivadorDeClave _derivador;
  final List<int> Function(int) _generarSal;

  Future<ResultadoInicioSesion> ejecutar({
    required String nombre,
    required String contrasena,
  }) async {
    final Usuario? usuario = await _repositorioUsuarios.porNombre(nombre);

    if (usuario == null || usuario.esDeSoporte) {
      await _derivador.derivar(
        contrasena: contrasena,
        sal: _generarSal(PoliticaContrasena.bytesDeSal),
        parametros: PoliticaContrasena.vigentes,
      );
      await _asentar(AsientoDeSeguridad.intentoFallido,
          'Intento con un nombre de usuario que no existe', null);
      return const CredencialInvalida();
    }

    switch (await _comprobar.ejecutar(usuario, contrasena)) {
      case ContrasenaEnEspera(:final Duration restante):
        return AccesoBloqueado(restante);
      case ContrasenaIncorrecta():
        return const CredencialInvalida();
      case ContrasenaCorrecta():
        break;
    }

    await _asentar(AsientoDeSeguridad.sesionIniciada, 'Inició sesión', usuario.id);

    Object? noSeRecordo;
    try {
      await _ingreso.recordar(usuario.id, contrasenaEn: _reloj.momentoActual);
    } catch (error) {
      noSeRecordo = error;
    }

    return SesionIniciada(
      Sesion(idUsuario: usuario.id, nombre: usuario.nombre, rol: usuario.rol),
      noSeRecordo: noSeRecordo,
    );
  }

  /// No se envuelve en un `try`.
  Future<void> _asentar(String tipo, String detalle, String? idAutor) {
    return _bitacora.asentar(
      AsientoBitacora(
        id: _identificadores.nuevo(),
        momento: _reloj.momentoActual,
        tipo: tipo,
        detalle: detalle,
        idAutor: idAutor,
      ),
    );
  }
}
