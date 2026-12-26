import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/creador_de_credenciales.dart';
import '../../seguridad/credencial.dart';
import '../../seguridad/persona_del_negocio.dart';
import '../../seguridad/politica_contrasena.dart';
import '../../seguridad/usuario.dart';
import '../../seguridad/usuario_inicial.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_usuarios.dart';
import '../puertos/salida/transacciones.dart';
import 'fallos_de_usuarios.dart';
import 'revisar_usuario_inicial.dart';

/// La colaboradora entra por primera vez en este equipo y pone su contraseña.
class EstrenarColaboradora {
  const EstrenarColaboradora({
    required RevisarUsuarioInicial revisar,
    required RepositorioUsuarios usuarios,
    required CreadorDeCredenciales credenciales,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _revisar = revisar,
        _usuarios = usuarios,
        _credenciales = credenciales,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RevisarUsuarioInicial _revisar;
  final RepositorioUsuarios _usuarios;
  final CreadorDeCredenciales _credenciales;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Lanza [ContrasenaCorta], [ContrasenaInicial] o [LaInicialNoSirve], sin escribir nada.
  Future<void> ejecutar({required String inicial, required String contrasena}) async {
    PoliticaContrasena.exigir(contrasena);
    const PersonaDelNegocio persona = PersonaDelNegocio.colaboradora;
    final String nombre = UsuarioInicial.colaboradora.nombre;
    if (await _revisar.ejecutar(nombre: nombre, contrasena: inicial) is! TocaPonerLaSuya) {
      throw const LaInicialNoSirve();
    }

    final Credencial credencial = await _credenciales.desde(contrasena);
    try {
      await _ejecutor.en((UnidadDeTrabajo uow) async {
        await _usuarios.crear(
          Usuario(id: persona.id, nombre: nombre, rol: persona.rol, credencial: credencial),
          uow,
        );
        await _bitacora.asentar(
          AsientoBitacora(
            id: _identificadores.nuevo(),
            momento: _reloj.momentoActual,
            tipo: AsientoDeUsuarios.creado,
            detalle: '$nombre entró por primera vez y puso su contraseña',
            idAutor: persona.id,
          ),
          uow: uow,
        );
      });
    } on UsuarioRepetido {
      throw const LaInicialNoSirve();
    }
  }
}
