import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/creador_de_credenciales.dart';
import '../../seguridad/credencial.dart';
import '../../seguridad/politica_contrasena.dart';
import '../../seguridad/usuario.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_usuarios.dart';
import '../puertos/salida/transacciones.dart';
import 'comprobar_contrasena.dart';

/// Alguien que ya entró cambia su propia contraseña, en este equipo.
class CambiarMiContrasena {
  const CambiarMiContrasena({
    required RepositorioUsuarios usuarios,
    required ComprobarContrasena comprobar,
    required CreadorDeCredenciales credenciales,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _usuarios = usuarios,
        _comprobar = comprobar,
        _credenciales = credenciales,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioUsuarios _usuarios;
  final ComprobarContrasena _comprobar;
  final CreadorDeCredenciales _credenciales;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Devuelve lo que dio comprobar [actual]; solo si era se cambió algo.
  Future<ResultadoDeComprobar> ejecutar({
    required String idUsuario,
    required String actual,
    required String nueva,
  }) async {
    PoliticaContrasena.exigir(nueva);
    final Usuario? quien = await _usuarios.porId(idUsuario);
    if (quien == null || quien.esDeSoporte) {
      throw UsuarioInexistente(idUsuario);
    }
    final ResultadoDeComprobar resultado = await _comprobar.ejecutar(quien, actual);
    if (resultado is! ContrasenaCorrecta) {
      return resultado;
    }

    final Credencial credencial = await _credenciales.desde(nueva);
    try {
      await _guardar(resultado.usuario, credencial);
    } on CredencialQueCambio {
      return const ContrasenaIncorrecta();
    }
    return resultado;
  }

  Future<void> _guardar(Usuario quien, Credencial credencial) => _ejecutor.en((UnidadDeTrabajo uow) async {
        await _usuarios.cambiarCredencial(quien.conCredencial(credencial), uow, hashLeido: quien.credencial.hash);
        await _bitacora.asentar(
          AsientoBitacora(
            id: _identificadores.nuevo(),
            momento: _reloj.momentoActual,
            tipo: AsientoDeUsuarios.contrasenaCambiada,
            detalle: '${quien.nombre} cambió su contraseña',
            idAutor: quien.id,
          ),
          uow: uow,
        );
      });
}
