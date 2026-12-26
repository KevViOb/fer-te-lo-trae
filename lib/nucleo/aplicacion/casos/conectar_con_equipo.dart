import 'dart:async';

import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/sincronizacion/direccion_de_equipo.dart';
import '../../dominio/sincronizacion/equipo_presentado.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/codigo_de_emparejamiento.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/transporte_sincronizacion.dart';
import 'presentar_equipos.dart';
import 'resultados_de_emparejamiento.dart';

/// Escribir el código que muestra el otro equipo y conectarse con él.
class ConectarConEquipo {
  const ConectarConEquipo({
    required TransporteSincronizacion transporte,
    required PresentarEquipos presentar,
  })  : _transporte = transporte,
        _presentar = presentar;

  final TransporteSincronizacion _transporte;
  final PresentarEquipos _presentar;

  /// Si vale la pena pedir el código.
  Future<bool> hayRed() => _transporte.hayRed();

  /// Empieza a conectar.
  IntentoDeConexion ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
    required String nombre,
    required String codigo,
    String? direccion,
  }) {
    permiso.exigirPara(Accion.sincronizarDispositivos, idUsuario);
    return IntentoDeConexion._(this, idUsuario, nombre, codigo, direccion);
  }
}

/// Un código escrito, desde que se confirma hasta que se sale.
class IntentoDeConexion {
  IntentoDeConexion._(
      this._caso, this._idUsuario, this._nombre, String codigo, String? direccion) {
    _resultado.future.ignore();
    unawaited(_intentar(codigo, direccion));
  }

  final ConectarConEquipo _caso;
  final String _idUsuario;
  final String _nombre;
  final Completer<ResultadoDeConexion> _resultado = Completer<ResultadoDeConexion>();

  ConexionEnCurso? _enCurso;
  CanalSeguro? _canal;
  bool _soltado = false;

  /// Cómo terminó.
  Future<ResultadoDeConexion> get resultado => _resultado.future;

  Future<void> cerrar() async {
    _dar(const EmparejamientoCancelado());
    await _soltar();
  }

  Future<void> _intentar(String escrito, String? donde) async {
    try {
      final ResultadoDeConexion resultado = await _conectar(escrito, donde);
      if (resultado is! EquiposConectados) {
        await _soltar();
      }
      _dar(resultado);
    } catch (error, rastro) {
      await _soltar();
      if (!_resultado.isCompleted) {
        _resultado.completeError(error, rastro);
      }
    }
  }

  Future<ResultadoDeConexion> _conectar(String escrito, String? donde) async {
    final CodigoDeEmparejamiento? codigo = CodigoDeEmparejamiento.deTexto(escrito);
    if (codigo == null) {
      return const CodigoMalEscrito();
    }
    final DireccionDeEquipo? direccion = donde == null ? null : DireccionDeEquipo.deTexto(donde);
    if (donde != null && direccion == null) {
      return const DireccionMalEscrita();
    }
    if (!await _caso._transporte.hayRed()) {
      return const SinRed();
    }
    final EquipoPresentado propio = await _caso._presentar.propio(persona: _nombre);
    if (_soltado) {
      return const EmparejamientoCancelado();
    }

    final ConexionEnCurso enCurso =
        _caso._transporte.conectar(codigo: codigo, direccion: direccion);
    _enCurso = enCurso;
    final CanalSeguro canal;
    try {
      canal = await enCurso.canal;
    } on FalloDeConexion catch (fallo) {
      return _porElFallo(fallo);
    }
    _canal = canal;
    if (_soltado) {
      await canal.cerrar();
      return const EmparejamientoCancelado();
    }
    return _caso._presentar
        .hacer(canal: canal, propio: propio, empiezo: true, idUsuario: _idUsuario);
  }

  Future<ResultadoDeConexion> _porElFallo(FalloDeConexion fallo) async {
    switch (fallo) {
      case NadieContesto():
        return const EquipoNoEncontrado();
      case DireccionFueraDeLaRed():
        return const DireccionDeAfuera();
      case CodigoNoReconocido(:final bool quemado):
        if (quemado) {
          await _caso._presentar.asentar(
              AsientoDeSincronizacion.codigoQuemado,
              'Un equipo que no se pudo identificar avisó que el código para conectar ya no '
              'sirve, por intentos fallidos',
              _idUsuario);
        }
        return CodigoRechazado(quemado: quemado);
      case OtroSeAdelanto():
        return const EquipoOcupado();
      case OtraFormaDeSaludar(:final bool hayQueActualizarEste):
        return AplicacionesDistintas(hayQueActualizarEste: hayQueActualizarEste);
      case SeCortoAntesDeConectar():
        return const ConexionCortada();
      case ConexionCancelada():
        return const EmparejamientoCancelado();
    }
  }

  void _dar(ResultadoDeConexion resultado) {
    if (!_resultado.isCompleted) {
      _resultado.complete(resultado);
    }
  }

  /// La única que suelta todo, y la usan todos los finales.
  Future<void> _soltar() async {
    _soltado = true;
    await _enCurso?.cancelar();
    await _canal?.cerrar();
  }
}
