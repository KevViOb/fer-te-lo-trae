import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/autenticacion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../../seguridad/usuario.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/cierre_de_respaldo.dart';
import '../puertos/salida/contenido_de_respaldo.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/guardador_de_archivo.dart';
import '../puertos/salida/lector_de_la_base.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_usuarios.dart';
import '../puertos/salida/restaurador_de_la_base.dart';
import 'exportar_ventas.dart' show GuardadoFallido;

export '../puertos/salida/cierre_de_respaldo.dart' show RespaldoSinComprobar;

/// La contraseña con que se iba a cerrar el archivo no es la del propietario.
final class ContrasenaNoVerificada implements Exception {
  const ContrasenaNoVerificada();
}

/// Sacar un respaldo cifrado a donde el propietario elija.
class SacarRespaldo {
  const SacarRespaldo({
    required RepositorioUsuarios usuarios,
    required Autenticacion autenticacion,
    required LectorDeLaBase lector,
    required CierreDeRespaldo cierre,
    required RestauradorDeLaBase restaurador,
    required GuardadorDeArchivo guardador,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _usuarios = usuarios,
        _autenticacion = autenticacion,
        _lector = lector,
        _cierre = cierre,
        _restaurador = restaurador,
        _guardador = guardador,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioUsuarios _usuarios;
  final Autenticacion _autenticacion;
  final LectorDeLaBase _lector;
  final CierreDeRespaldo _cierre;
  final RestauradorDeLaBase _restaurador;
  final GuardadorDeArchivo _guardador;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  static String nombreDelArchivo(DateTime momento) {
    String dos(int n) => n.toString().padLeft(2, '0');
    final DateTime m = momento.toLocal();
    return 'respaldo-fertelotrae-${m.year}-${dos(m.month)}-${dos(m.day)}'
        '-${dos(m.hour)}${dos(m.minute)}.respaldo';
  }

  /// [contrasena] es la que se escribió para el [permiso].
  Future<ResultadoDeGuardado> ejecutar({
    required PermisoSensible permiso,
    required String idUsuario,
    required String contrasena,
  }) async {
    permiso.exigirPara(Accion.exportarRespaldo, idUsuario);

    final Usuario? propietario = await _usuarios.propietario();
    if (propietario == null ||
        !await _autenticacion.credencialCoincide(propietario.credencial, contrasena)) {
      throw const ContrasenaNoVerificada();
    }

    final ContenidoDeRespaldo contenido = await _lector.todo(conAcceso: false);
    final RespaldoCerrado cerrado = await _cierre.cerrar(contenido, contrasena);
    await _comprobar(cerrado.leido, contenido);

    await _asentar(AsientoDeRespaldo.sacado, 'Se preparó un respaldo de la información', idUsuario);

    final ResultadoDeGuardado resultado;
    try {
      resultado = await _guardador.guardar(cerrado.archivo, nombreDelArchivo(_reloj.momentoActual));
    } catch (_) {
      try {
        await _asentar(AsientoDeRespaldo.sinGuardar, 'El guardado del respaldo falló', idUsuario);
      } catch (_) {
        // Un fallo acá no cambia el resultado.
      }
      throw const GuardadoFallido();
    }

    if (resultado == ResultadoDeGuardado.cancelado) {
      await _asentar(
          AsientoDeRespaldo.sinGuardar, 'Se canceló el guardado del respaldo', idUsuario);
    } else {
      try {
        await _asentar(AsientoDeRespaldo.guardado, 'El respaldo quedó guardado', idUsuario);
      } catch (_) {
        // Un fallo acá no cambia el resultado.
      }
    }
    return resultado;
  }

  Future<void> _comprobar(ContenidoDeRespaldo leido, ContenidoDeRespaldo contenido) async {
    final Map<String, int> escritas = contenido.filasPorTabla;
    final Map<String, int> leidas = leido.filasPorTabla;
    if (leido.esquema != contenido.esquema ||
        leidas.length != escritas.length ||
        escritas.entries.any((MapEntry<String, int> t) => leidas[t.key] != t.value)) {
      throw const RespaldoSinComprobar();
    }
    try {
      await _restaurador.comprobar(leido);
    } on RespaldoRechazado {
      throw const RespaldoSinComprobar();
    } on RestauracionSinTerminar {
      throw const RespaldoSinComprobar();
    }
  }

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
