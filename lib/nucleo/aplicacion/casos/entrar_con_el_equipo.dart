import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/ingreso_con_el_equipo.dart';
import '../../seguridad/sesion.dart';
import '../../seguridad/usuario.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_ingreso.dart';
import '../puertos/salida/repositorio_usuarios.dart';
import '../puertos/salida/segundo_factor.dart';

sealed class ResultadoDeEntrarConElEquipo {
  const ResultadoDeEntrarConElEquipo();
}

class EntroConElEquipo extends ResultadoDeEntrarConElEquipo {
  const EntroConElEquipo(this.sesion);

  final Sesion sesion;
}

/// Siempre queda la contraseña.
class NoEntroConElEquipo extends ResultadoDeEntrarConElEquipo {
  const NoEntroConElEquipo(this.motivo);

  final PorQueNoEntro motivo;
}

enum PorQueNoEntro {
  /// Se canceló, o el equipo no reconoció a nadie.
  sinConfirmar,

  /// Toca escribir la contraseña.
  tocaLaContrasena,

  /// El equipo ya no tiene huella, rostro ni PIN.
  sinConfigurar,

  /// El sistema bloqueó la huella por muchos intentos, o no pudo pedirla.
  bloqueado,

  /// Esa persona ya no lo tiene activado acá.
  yaNoEsta,
}

/// Entrar con la huella, el rostro o el PIN del equipo, en lugar de la contraseña.
class EntrarConElEquipo {
  const EntrarConElEquipo({
    required RepositorioIngreso ingreso,
    required RepositorioUsuarios usuarios,
    required SegundoFactor segundoFactor,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _ingreso = ingreso,
        _usuarios = usuarios,
        _segundoFactor = segundoFactor,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioIngreso _ingreso;
  final RepositorioUsuarios _usuarios;
  final SegundoFactor _segundoFactor;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// [idUsuario] es a quien la pantalla le ofreció entrar.
  Future<ResultadoDeEntrarConElEquipo> ejecutar(String idUsuario) async {
    final PorQueNoEntro? antes = (await _revisar(idUsuario)).porQueNo;
    if (antes != null) {
      return NoEntroConElEquipo(antes);
    }

    switch (await _segundoFactor.solicitar('Confirme que es usted para entrar')) {
      case ResultadoSegundoFactor.concedido:
        break;
      case ResultadoSegundoFactor.negado:
        return const NoEntroConElEquipo(PorQueNoEntro.sinConfirmar);
      case ResultadoSegundoFactor.noConfigurado:

        await _ingreso.exigirContrasena(idUsuario);
        return const NoEntroConElEquipo(PorQueNoEntro.sinConfigurar);
      case ResultadoSegundoFactor.bloqueadoTemporalmente:

        await _asentar(
            AsientoDeSeguridad.intentoFallido, 'El equipo no pudo pedir la huella para entrar', null);
        return const NoEntroConElEquipo(PorQueNoEntro.bloqueado);
    }

    final ({Usuario? usuario, PorQueNoEntro? porQueNo}) despues = await _revisar(idUsuario);
    final Usuario? usuario = despues.usuario;
    if (usuario == null) {
      return NoEntroConElEquipo(despues.porQueNo!);
    }

    await _ingreso.recordar(usuario.id);
    await _asentar(AsientoDeSeguridad.sesionIniciada,
        'Inició sesión con la huella, el rostro o el PIN del equipo', usuario.id);
    return EntroConElEquipo(
      Sesion(idUsuario: usuario.id, nombre: usuario.nombre, rol: usuario.rol),
    );
  }

  /// O quién entraría, o por qué no.
  Future<({Usuario? usuario, PorQueNoEntro? porQueNo})> _revisar(String idUsuario) async {
    final IngresoConElEquipo? activado = (await _ingreso.guardado()).conElEquipo;
    final Usuario? usuario =
        activado?.idUsuario == idUsuario ? await _usuarios.porId(idUsuario) : null;
    if (activado == null || usuario == null || usuario.esDeSoporte) {
      return (usuario: null, porQueNo: PorQueNoEntro.yaNoEsta);
    }
    return activado.pideContrasenaEn(_reloj.momentoActual)
        ? (usuario: null, porQueNo: PorQueNoEntro.tocaLaContrasena)
        : (usuario: usuario, porQueNo: null);
  }

  Future<void> _asentar(String tipo, String detalle, String? idAutor) => _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: _reloj.momentoActual,
          tipo: tipo,
          detalle: detalle,
          idAutor: idAutor,
        ),
      );
}
