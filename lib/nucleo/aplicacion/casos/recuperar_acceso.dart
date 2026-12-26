import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/creador_de_credenciales.dart';
import '../../seguridad/credencial.dart';
import '../../seguridad/politica_contrasena.dart';
import '../../seguridad/recuperacion.dart';
import '../../seguridad/usuario.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_recuperacion.dart';
import '../puertos/salida/repositorio_usuarios.dart';
import '../puertos/salida/transacciones.dart';
import 'preparar_recuperacion.dart';
import 'verificar_recuperacion.dart';

/// El propietario define otra contraseña después de escribir bien la de recuperación.
class RecuperarAcceso {
  const RecuperarAcceso({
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

  /// La contraseña, la de recuperación nueva y el asiento se escriben juntos o ninguno.
  Future<void> ejecutar({
    required RecuperacionVerificada verificada,
    required String contrasena,
    required RecuperacionPreparada nueva,
  }) async {
    PoliticaContrasena.exigir(contrasena);
    final Usuario? propietario = await _usuarios.porId(verificada.idPropietario);
    if (propietario == null) {
      throw UsuarioInexistente(verificada.idPropietario);
    }

    final Credencial credencial = await _credenciales.desde(contrasena);
    final DateTime ahora = _reloj.momentoActual;

    await _ejecutor.en((UnidadDeTrabajo uow) async {
      await _recuperaciones.reemplazar(
        hashLeido: verificada.hashLeido,
        nueva: Recuperacion(credencial: nueva.credencial, creadaEn: ahora),
        uow: uow,
      );

      await _usuarios.cambiarCredencial(
        propietario.conCredencial(credencial).conIntentosFallidos(0),
        uow,
      );
      await _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: ahora,
          tipo: AsientoDeUsuarios.recuperacionUsada,
          detalle: 'Se recuperó el acceso: contraseña del propietario y de recuperación nuevas',
          idAutor: propietario.id,
        ),
        uow: uow,
      );
    });
  }
}
