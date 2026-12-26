import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/autenticacion.dart';
import '../../seguridad/credencial.dart';
import '../../seguridad/politica_contrasena.dart';
import '../../seguridad/usuario.dart';
import '../../seguridad/veces_seguidas.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/derivador_de_clave.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_usuarios.dart';

sealed class ResultadoDeComprobar {
  const ResultadoDeComprobar();
}

class ContrasenaCorrecta extends ResultadoDeComprobar {
  const ContrasenaCorrecta(this.usuario);

  /// Como quedó guardado.
  final Usuario usuario;
}

class ContrasenaIncorrecta extends ResultadoDeComprobar {
  const ContrasenaIncorrecta();
}

class ContrasenaEnEspera extends ResultadoDeComprobar {
  const ContrasenaEnEspera(this.restante);

  final Duration restante;
}

/// Comprueba la contraseña de alguien, cuenta los fallos y hace esperar.
class ComprobarContrasena {
  const ComprobarContrasena({
    required RepositorioUsuarios usuarios,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
    required Autenticacion autenticacion,
    required DerivadorDeClave derivador,
    required List<int> Function(int) generarSal,
  })  : _usuarios = usuarios,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores,
        _autenticacion = autenticacion,
        _derivador = derivador,
        _generarSal = generarSal;

  final RepositorioUsuarios _usuarios;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;
  final Autenticacion _autenticacion;
  final DerivadorDeClave _derivador;
  final List<int> Function(int) _generarSal;

  Future<ResultadoDeComprobar> ejecutar(Usuario usuario, String contrasena) async {
    final DateTime ahora = _reloj.momentoActual;

    if (_autenticacion.bloqueado(usuario, ahora)) {
      await _asentar(AsientoDeSeguridad.accesoBloqueado,
          'Intento durante la espera por intentos fallidos', usuario.id);

      return ContrasenaEnEspera(usuario.bloqueadoHasta!.difference(ahora));
    }

    final bool coincide =
        await _autenticacion.credencialCoincide(usuario.credencial, contrasena);

    if (!coincide) {
      final int fallos = usuario.intentosFallidos + 1;
      final Duration espera = Autenticacion.esperaPara(fallos);
      try {
        await _usuarios.anotarIntentos(
          usuario.conIntentosFallidos(
            fallos,
            bloqueadoHasta: espera == Duration.zero ? null : ahora.add(espera),
          ),
        );
      } on CredencialQueCambio {
        return _yaNoEsLaLeida(usuario);
      }
      await _asentar(
          AsientoDeSeguridad.intentoFallido, conLasSeguidas('Contraseña incorrecta', fallos),
          usuario.id);
      return const ContrasenaIncorrecta();
    }

    final Usuario sinFallos = usuario.conIntentosFallidos(0);

    Credencial? vigente;
    if (PoliticaContrasena.necesitaReparametrizar(usuario.credencial.parametros)) {
      final List<int> sal = _generarSal(PoliticaContrasena.bytesDeSal);
      final List<int> hash = await _derivador.derivar(
        contrasena: contrasena,
        sal: sal,
        parametros: PoliticaContrasena.vigentes,
      );
      vigente = Credencial(parametros: PoliticaContrasena.vigentes, sal: sal, hash: hash);
    }

    Usuario alDia = sinFallos;
    try {
      if (vigente == null) {
        await _usuarios.anotarIntentos(sinFallos);
      } else {
        alDia = sinFallos.conCredencial(vigente);
        await _usuarios.reparametrizar(alDia, hashLeido: usuario.credencial.hash);
      }
    } on CredencialQueCambio {
      return _yaNoEsLaLeida(usuario);
    }
    return ContrasenaCorrecta(alDia);
  }

  /// La contraseña cambió mientras se derivaba la escrita.
  Future<ResultadoDeComprobar> _yaNoEsLaLeida(Usuario usuario) async {
    await _asentar(AsientoDeSeguridad.intentoFallido,
        'La contraseña cambió mientras se la comprobaba', usuario.id);
    return const ContrasenaIncorrecta();
  }

  /// Si la bitácora no puede escribir, el fallo se propaga.
  Future<void> _asentar(String tipo, String detalle, String idAutor) => _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: _reloj.momentoActual,
          tipo: tipo,
          detalle: detalle,
          idAutor: idAutor,
        ),
      );
}
