import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/usuario.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_ingreso.dart';
import '../puertos/salida/repositorio_usuarios.dart';
import '../puertos/salida/segundo_factor.dart';
import '../puertos/salida/transacciones.dart';
import 'comprobar_contrasena.dart';

sealed class ResultadoDeActivar {
  const ResultadoDeActivar();
}

class IngresoActivado extends ResultadoDeActivar {
  const IngresoActivado();
}

class NoEsSuContrasena extends ResultadoDeActivar {
  const NoEsSuContrasena();
}

class HayQueEsperar extends ResultadoDeActivar {
  const HayQueEsperar(this.restante);

  final Duration restante;
}

/// La contraseña era, y el equipo no confirmó.
class ElEquipoNoConfirmo extends ResultadoDeActivar {
  const ElEquipoNoConfirmo(this.respuesta);

  final ResultadoSegundoFactor respuesta;
}

/// Alguien que ya entró permite que desde ahora se entre con este equipo en su nombre.
class ActivarIngresoConElEquipo {
  const ActivarIngresoConElEquipo({
    required RepositorioIngreso ingreso,
    required RepositorioUsuarios usuarios,
    required ComprobarContrasena comprobar,
    required SegundoFactor segundoFactor,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _ingreso = ingreso,
        _usuarios = usuarios,
        _comprobar = comprobar,
        _segundoFactor = segundoFactor,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioIngreso _ingreso;
  final RepositorioUsuarios _usuarios;
  final ComprobarContrasena _comprobar;
  final SegundoFactor _segundoFactor;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Lanza [UsuarioInexistente] si [idUsuario] no tiene usuario, que es el caso de soporte.
  Future<ResultadoDeActivar> ejecutar({
    required String idUsuario,
    required String contrasena,
  }) async {
    final Usuario? quien = await _usuarios.porId(idUsuario);
    if (quien == null || quien.esDeSoporte) {
      throw UsuarioInexistente(idUsuario);
    }

    final Usuario comprobado;
    switch (await _comprobar.ejecutar(quien, contrasena)) {
      case ContrasenaIncorrecta():
        return const NoEsSuContrasena();
      case ContrasenaEnEspera(:final Duration restante):
        return HayQueEsperar(restante);
      case ContrasenaCorrecta(:final Usuario usuario):
        comprobado = usuario;
    }

    final ResultadoSegundoFactor respuesta =
        await _segundoFactor.solicitar('Confirme que es usted para activarlo');
    if (respuesta != ResultadoSegundoFactor.concedido) {
      return ElEquipoNoConfirmo(respuesta);
    }

    final String? anterior = (await _ingreso.guardado()).conElEquipo?.idUsuario;
    final Usuario? reemplazado =
        anterior == null || anterior == idUsuario ? null : await _usuarios.porId(anterior);
    final DateTime ahora = _reloj.momentoActual;
    try {
      await _ejecutor.en((UnidadDeTrabajo uow) async {
        await _ingreso.activar(comprobado, ahora, uow);
        await _bitacora.asentar(
          AsientoBitacora(
            id: _identificadores.nuevo(),
            momento: ahora,
            tipo: AsientoDeIngreso.activado,
            detalle: '${comprobado.nombre} puede entrar con la huella, el rostro o el PIN de este equipo'
                '${reemplazado == null ? '' : ', en lugar de ${reemplazado.nombre}'}',
            idAutor: idUsuario,
          ),
          uow: uow,
        );
      });
    } on CredencialQueCambio {
      return const NoEsSuContrasena();
    }
    return const IngresoActivado();
  }
}
