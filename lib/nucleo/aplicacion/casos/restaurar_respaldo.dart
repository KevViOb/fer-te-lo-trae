import 'dart:typed_data';

import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/abridor_de_archivo.dart';
import '../puertos/salida/cierre_de_respaldo.dart';
import '../puertos/salida/contenido_de_respaldo.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_usuarios.dart';
import '../puertos/salida/restaurador_de_la_base.dart';
import 'fecha_de_respaldo.dart';

export '../puertos/salida/restaurador_de_la_base.dart' show HayUsuarios;

/// Poner un respaldo en un equipo que no tiene nada que perder.
class RestaurarRespaldo {
  const RestaurarRespaldo({
    required AbridorDeArchivo abridor,
    required CierreDeRespaldo cierre,
    required RestauradorDeLaBase restaurador,
    required RepositorioUsuarios usuarios,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _abridor = abridor,
        _cierre = cierre,
        _restaurador = restaurador,
        _usuarios = usuarios,
        _reloj = reloj,
        _identificadores = identificadores;

  final AbridorDeArchivo _abridor;
  final CierreDeRespaldo _cierre;
  final RestauradorDeLaBase _restaurador;
  final RepositorioUsuarios _usuarios;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Si no, hay que decir que use la sincronización.
  Future<bool> estaVacio() => _restaurador.estaVacia();

  /// Nulo si canceló.
  Future<Uint8List?> elegirArchivo() => _abridor.abrir();

  /// Lanza un [RespaldoRechazado] si no se puede usar.
  Future<ContenidoDeRespaldo> abrir(Uint8List archivo, String contrasena) =>
      _cierre.abrir(archivo, contrasena);

  /// Sin permiso, porque antes del primer usuario no hay a quién pedírselo.
  Future<void> enEquipoNuevo(ContenidoDeRespaldo contenido) async {
    if (await _usuarios.cantidad() > 0) {
      throw const HayUsuarios();
    }
    await _poner(contenido, null);
  }

  Future<void> conPermiso(
    ContenidoDeRespaldo contenido, {
    required PermisoSensible permiso,
    required String idUsuario,
  }) async {
    permiso.exigirPara(Accion.restaurarRespaldo, idUsuario);
    await _poner(contenido, idUsuario);
  }

  Future<void> _poner(ContenidoDeRespaldo contenido, String? idAutor) =>
      _restaurador.ponerEnBaseVacia(
        contenido,
        sinUsuarios: idAutor == null,
        asiento: AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: _reloj.momentoActual,
          tipo: AsientoDeRespaldo.restaurado,
          detalle: 'Se restauró un respaldo del ${fechaDeRespaldo(contenido.momento)}'
              '${contenido.equipo == null ? '' : ', de ${contenido.equipo!.nombre}'}',
          idAutor: idAutor,
        ),
      );
}
