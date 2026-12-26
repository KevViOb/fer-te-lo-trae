import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/creador_de_credenciales.dart';
import '../../seguridad/credencial.dart';
import '../../seguridad/persona_del_negocio.dart';
import '../../seguridad/politica_contrasena.dart';
import '../../seguridad/recuperacion.dart';
import '../../seguridad/usuario.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_recuperacion.dart';
import '../puertos/salida/repositorio_usuarios.dart';
import '../puertos/salida/transacciones.dart';
import 'fallos_de_usuarios.dart';
import 'preparar_recuperacion.dart';

/// Crea al propietario en un equipo recién instalado.
class CrearPropietario {
  const CrearPropietario({
    required RepositorioUsuarios usuarios,
    required RepositorioRecuperacion recuperaciones,
    required CreadorDeCredenciales credenciales,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _usuarios = usuarios,
        _recuperaciones = recuperaciones,
        _credenciales = credenciales,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioUsuarios _usuarios;
  final RepositorioRecuperacion _recuperaciones;
  final CreadorDeCredenciales _credenciales;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Lanza [NombreDeUsuarioVacio], [ContrasenaCorta], [ContrasenaInicial] o [YaHayUsuarios], sin
  /// escribir nada.
  Future<void> ejecutar({
    required String nombre,
    required String contrasena,
    required RecuperacionPreparada recuperacion,
  }) async {
    final String limpio = nombre.trim();
    if (limpio.isEmpty) {
      throw const NombreDeUsuarioVacio();
    }
    PoliticaContrasena.exigir(contrasena);
    if (await _usuarios.cantidad() > 0) {
      throw const YaHayUsuarios();
    }

    final Credencial credencial = await _credenciales.desde(contrasena);
    const PersonaDelNegocio persona = PersonaDelNegocio.propietario;
    final DateTime ahora = _reloj.momentoActual;

    try {
      await _ejecutor.en((UnidadDeTrabajo uow) async {
        await _usuarios.crear(
          Usuario(id: persona.id, nombre: limpio, rol: persona.rol, credencial: credencial),
          uow,
        );
        await _recuperaciones.iniciar(
          Recuperacion(credencial: recuperacion.credencial, creadaEn: ahora),
          uow,
        );

        await _bitacora.asentar(
          AsientoBitacora(
            id: _identificadores.nuevo(),
            momento: ahora,
            tipo: AsientoDeUsuarios.creado,
            detalle: 'Se creó al propietario, $limpio',
            idAutor: persona.id,
          ),
          uow: uow,
        );
      });
    } on UsuarioRepetido {
      throw const YaHayUsuarios();
    }
  }
}
