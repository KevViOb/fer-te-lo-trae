/// La cadena de control de acceso.
library;

import '../aplicacion/puertos/salida/bitacora.dart';
import '../aplicacion/puertos/salida/generador_identificadores.dart';
import '../aplicacion/puertos/salida/reloj.dart';
import '../aplicacion/puertos/salida/repositorio_usuarios.dart';
import '../aplicacion/puertos/salida/segundo_factor.dart';
import '../dominio/auditoria/asiento_bitacora.dart';
import 'accion.dart';
import 'autenticacion.dart';
import 'autorizacion.dart';
import 'nombre_de_accion.dart';
import 'politica_segundo_factor.dart';
import 'sesion.dart';
import 'usuario.dart';
import 'veces_seguidas.dart';

part 'permiso.dart';

/// Quien la interfaz usa para pedirle otra vez la contraseña al propietario cuando el dispositivo
/// no tiene biometría o la acción no la acepta.
typedef PedirContrasena = Future<String?> Function();

/// Por qué se pide la contraseña del propietario.
enum _PorQueLaContrasena {
  /// Permanente y legítimo.
  equipoSinBiometria(AsientoDeSeguridad.caminoAlternativo, 'Este equipo no tiene huella ni rostro configurados'),

  /// Un tercero puede provocarlo a voluntad, y por eso deja rastro propio.
  biometriaBloqueada(AsientoDeSeguridad.caminoAlternativo,
      'La huella o el rostro quedaron bloqueados por intentos fallidos'),

  /// Canceló, o el equipo no reconoció a nadie.
  noConfirmoElEquipo(AsientoDeSeguridad.caminoAlternativo, 'No se confirmó con el equipo'),

  /// No es una alternativa.
  laAccionLaPide(
      AsientoDeSeguridad.contrasenaDelPropietario, 'Esta acción siempre pide la contraseña');

  const _PorQueLaContrasena(this.tipoDeAsiento, this.texto);

  final String tipoDeAsiento;
  final String texto;
}

/// Resuelve, en un solo lugar, si una operación puede ocurrir.
class ControlDeAcceso {
  ControlDeAcceso({
    required RepositorioUsuarios repositorioUsuarios,
    required SegundoFactor segundoFactor,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
    required Autenticacion autenticacion,
    Autorizacion autorizacion = const Autorizacion(),
    PoliticaSegundoFactor politicaSegundoFactor = const PoliticaSegundoFactor(),
  })  : _repositorioUsuarios = repositorioUsuarios,
        _segundoFactor = segundoFactor,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores,
        _autenticacion = autenticacion,
        _autorizacion = autorizacion,
        _politicaSegundoFactor = politicaSegundoFactor;

  final RepositorioUsuarios _repositorioUsuarios;
  final SegundoFactor _segundoFactor;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;
  final Autenticacion _autenticacion;
  final Autorizacion _autorizacion;
  final PoliticaSegundoFactor _politicaSegundoFactor;

  /// El primer eslabón solo.
  Future<String?> rechazoPorRol(Sesion sesion, Accion accion) async {
    if (_autorizacion.puede(sesion.rol, accion)) {
      return null;
    }
    await _asentar(
      AsientoDeSeguridad.accesoDenegado,
      'El rol ${sesion.rol.name} no puede ${nombreDeAccion(accion)}',
      sesion.idUsuario,
    );
    return 'Su rol no permite esta operación';
  }

  /// Los tres eslabones, en orden.
  Future<Permiso> autorizar(
    Sesion sesion,
    Accion accion, {
    PedirContrasena? pedirContrasenaDelPropietario,
  }) async {
    final String? porRol = await rechazoPorRol(sesion, accion);
    if (porRol != null) {
      return Denegado(porRol);
    }

    if (!_politicaSegundoFactor.exige(accion)) {
      return PermisoSimple._(idUsuario: sesion.idUsuario, accion: accion);
    }

    if (!_politicaSegundoFactor.aceptaElDelEquipo(accion)) {
      return _conLaContrasenaDelPropietario(sesion, accion, pedirContrasenaDelPropietario,
          porQue: _PorQueLaContrasena.laAccionLaPide);
    }

    final ResultadoSegundoFactor resultado =
        await _segundoFactor.solicitar(_politicaSegundoFactor.motivoDe(accion));

    switch (resultado) {
      case ResultadoSegundoFactor.concedido:
        return PermisoSensible._(
          idUsuario: sesion.idUsuario,
          accion: accion,
          medio: MedioDeVerificacion.biometria,
        );

      case ResultadoSegundoFactor.negado:

        return _conLaContrasenaDelPropietario(sesion, accion, pedirContrasenaDelPropietario,
            porQue: _PorQueLaContrasena.noConfirmoElEquipo);

      case ResultadoSegundoFactor.noConfigurado:
        return _conLaContrasenaDelPropietario(sesion, accion, pedirContrasenaDelPropietario,
            porQue: _PorQueLaContrasena.equipoSinBiometria);

      case ResultadoSegundoFactor.bloqueadoTemporalmente:

        return _conLaContrasenaDelPropietario(sesion, accion, pedirContrasenaDelPropietario,
            porQue: _PorQueLaContrasena.biometriaBloqueada);
    }
  }

  Future<Permiso> _conLaContrasenaDelPropietario(
    Sesion sesion,
    Accion accion,
    PedirContrasena? pedirContrasena, {
    required _PorQueLaContrasena porQue,
  }) async {
    final Usuario? propietario = await _repositorioUsuarios.propietario();
    if (propietario == null) {
      return const Denegado('No hay propietario registrado en este equipo');
    }

    final DateTime ahora = _reloj.momentoActual;
    if (_autenticacion.bloqueado(propietario, ahora)) {
      await _asentar(
        AsientoDeSeguridad.accesoBloqueado,
        'Contraseña del propietario intentada durante la espera por intentos fallidos, '
        'para ${nombreDeAccion(accion)}',
        sesion.idUsuario,
      );
      return const Denegado('Demasiados intentos. Espere antes de volver a probar');
    }

    if (pedirContrasena == null) {
      return const Denegado('No se pudo pedir la contraseña del propietario');
    }

    final String? contrasena = await pedirContrasena();
    if (contrasena == null) {
      return const Denegado('No se confirmó la identidad');
    }

    final bool coincide =
        await _autenticacion.credencialCoincide(propietario.credencial, contrasena);

    if (!coincide) {
      final int fallos = propietario.intentosFallidos + 1;
      final Duration espera = Autenticacion.esperaPara(fallos);
      try {
        await _repositorioUsuarios.anotarIntentos(
          propietario.conIntentosFallidos(
            fallos,
            bloqueadoHasta: espera == Duration.zero ? null : ahora.add(espera),
          ),
        );
      } on CredencialQueCambio {
        return _yaNoEsLaLeida(sesion, accion);
      }
      await _asentar(
        AsientoDeSeguridad.intentoFallido,
        conLasSeguidas(
          'Contraseña del propietario incorrecta para ${nombreDeAccion(accion)}',
          fallos,
        ),
        sesion.idUsuario,
      );
      return const Denegado('La contraseña no es correcta');
    }

    try {
      await _repositorioUsuarios.anotarIntentos(propietario.conIntentosFallidos(0));
    } on CredencialQueCambio {
      return _yaNoEsLaLeida(sesion, accion);
    }

    await _asentar(
      porQue.tipoDeAsiento,
      '${porQue.texto}: se verificó con la contraseña del propietario para ${nombreDeAccion(accion)}',
      sesion.idUsuario,
    );

    return PermisoSensible._(
      idUsuario: sesion.idUsuario,
      accion: accion,
      medio: MedioDeVerificacion.contrasenaDelPropietario,
    );
  }

  /// La contraseña del propietario cambió mientras se comprobaba la escrita.
  Future<Permiso> _yaNoEsLaLeida(Sesion sesion, Accion accion) async {
    await _asentar(
      AsientoDeSeguridad.intentoFallido,
      'La contraseña del propietario cambió mientras se la comprobaba para ${nombreDeAccion(accion)}',
      sesion.idUsuario,
    );
    return const Denegado('La contraseña no es correcta');
  }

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
