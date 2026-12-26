import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/persona_del_negocio.dart';
import '../../seguridad/usuario_inicial.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_usuarios.dart';

sealed class ResultadoDeUsuarioInicial {
  const ResultadoDeUsuarioInicial();
}

/// No es alguien que entra por primera vez.
class NoEsLaInicial extends ResultadoDeUsuarioInicial {
  const NoEsLaInicial();
}

class TocaPonerLaSuya extends ResultadoDeUsuarioInicial {
  const TocaPonerLaSuya(this.quien);

  final UsuarioInicial quien;
}

/// La colaboradora llegó antes que el propietario.
class PrimeroElPropietario extends ResultadoDeUsuarioInicial {
  const PrimeroElPropietario();
}

/// Pasaron los días que servía la de la colaboradora.
class InicialVencida extends ResultadoDeUsuarioInicial {
  const InicialVencida();
}

/// Si lo escrito es el usuario y la contraseña con que se entra por primera vez.
class RevisarUsuarioInicial {
  const RevisarUsuarioInicial({
    required RepositorioUsuarios usuarios,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _usuarios = usuarios,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioUsuarios _usuarios;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  Future<ResultadoDeUsuarioInicial> ejecutar({
    required String nombre,
    required String contrasena,
  }) async {
    final UsuarioInicial? quien = UsuarioInicial.llamado(nombre);
    if (quien == null ||
        !quien.esSuContrasena(contrasena) ||
        await _usuarios.porId(quien.persona.id) != null ||
        await _usuarios.porNombre(nombre) != null) {
      return const NoEsLaInicial();
    }
    if (quien.persona == PersonaDelNegocio.propietario) {
      return TocaPonerLaSuya(quien);
    }

    if (await _usuarios.propietario() == null) {
      return const PrimeroElPropietario();
    }
    final DateTime ahora = _reloj.momentoActual;

    final DateTime? desde = await _usuarios.altaDelPropietario(hasta: ahora.add(const Duration(days: 1)));
    if (desde == null ||
        !ahora.isBefore(desde.add(UsuarioInicial.vigencia))) {
      await _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: ahora,
          tipo: AsientoDeSeguridad.intentoFallido,
          detalle: 'La contraseña inicial de ${quien.nombre} ya no sirve en este equipo',
        ),
      );
      return const InicialVencida();
    }
    return TocaPonerLaSuya(quien);
  }
}
