import 'dart:async';

import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/sincronizacion/equipo_presentado.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/codigo_de_emparejamiento.dart';
import '../../seguridad/control_de_acceso.dart';
import '../../seguridad/ventana_de_emparejamiento.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/transporte_sincronizacion.dart';
import 'presentar_equipos.dart';
import 'resultados_de_emparejamiento.dart';

/// Mostrar un código y esperar a que el otro equipo lo use.
class EsperarEquipo {
  const EsperarEquipo({
    required TransporteSincronizacion transporte,
    required PresentarEquipos presentar,
    required Reloj reloj,
    required List<int> Function(int bytes) generarAzar,
    Timer Function(Duration, void Function(Timer)) cadaTanto = Timer.periodic,
  })  : _transporte = transporte,
        _presentar = presentar,
        _reloj = reloj,
        _generarAzar = generarAzar,
        _cadaTanto = cadaTanto;

  final TransporteSincronizacion _transporte;
  final PresentarEquipos _presentar;
  final Reloj _reloj;
  final List<int> Function(int bytes) _generarAzar;
  final Timer Function(Duration, void Function(Timer)) _cadaTanto;

  /// Empieza a esperar.
  EsperaDeEquipo ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
    required String nombre,
  }) {
    permiso.exigirPara(Accion.sincronizarDispositivos, idUsuario);
    return EsperaDeEquipo._(this, idUsuario, nombre);
  }
}

/// Un código en pantalla, desde que se lo pide hasta que se sale.
class EsperaDeEquipo {
  EsperaDeEquipo._(this._caso, this._idUsuario, this._nombre) {
    _resultado.future.ignore();
    unawaited(_abrir());
  }

  final EsperarEquipo _caso;
  final String _idUsuario;
  final String _nombre;

  final Completer<bool> _lista = Completer<bool>();
  final Completer<ResultadoDeEspera> _resultado = Completer<ResultadoDeEspera>();

  CodigoDeEmparejamiento? _codigo;
  VentanaDeEmparejamiento? _ventana;
  Timer? _vigilancia;
  EsperaEnLaRed? _enLaRed;
  CanalSeguro? _canal;
  bool _soltada = false;

  /// `true` cuando ya hay código y dirección para mostrar; `false` si terminó sin llegar a eso, y
  /// entonces [resultado] dice por qué.
  Future<bool> get lista => _lista.future;

  /// El que hay que mostrar.
  CodigoDeEmparejamiento? get codigo => _codigo;

  /// Las que se le muestran a la persona para el plan B.
  List<String> get direcciones => _enLaRed?.direcciones ?? const <String>[];

  /// Lo que le queda al código.
  Duration get queda => _codigo == null
      ? Duration.zero
      : _ventana?.queda(_caso._reloj.momentoActual) ?? Duration.zero;

  /// Cómo terminó.
  Future<ResultadoDeEspera> get resultado => _resultado.future;

  Future<void> cerrar() async {
    _dar(const EmparejamientoCancelado());
    await _soltar();
  }

  Future<void> _abrir() async {
    try {
      if (!await _caso._transporte.hayRed()) {
        await _terminar(const SinRed());
        return;
      }
      final EquipoPresentado propio = await _caso._presentar.propio(persona: _nombre);
      if (_soltada) {
        return;
      }
      final CodigoDeEmparejamiento codigo = CodigoDeEmparejamiento.desdeBytes(
          _caso._generarAzar(CodigoDeEmparejamiento.bytes));
      final VentanaDeEmparejamiento ventana =
          VentanaDeEmparejamiento(abiertaEn: _caso._reloj.momentoActual);
      final EsperaEnLaRed enLaRed = await _caso._transporte
          .esperar(codigo: codigo, portero: _Portero(this, ventana, propio));
      _enLaRed = enLaRed;
      if (_soltada) {
        await enLaRed.cerrar();
        return;
      }
      _codigo = codigo;
      _ventana = ventana;
      _vigilancia = _caso._cadaTanto(_paso, (_) => _vigilar(ventana));
      _lista.complete(true);
    } on NoSePudoEscuchar {
      await _terminar(const EsperaImposible());
    } catch (error, rastro) {
      await _fallar(error, rastro);
    }
  }

  static const Duration _paso = Duration(seconds: 1);
  Duration _transcurrido = Duration.zero;

  /// Cierra al vencer, aunque nadie se conecte.
  void _vigilar(VentanaDeEmparejamiento ventana) {
    _transcurrido += _paso;
    if (_transcurrido >= VentanaDeEmparejamiento.vigencia ||
        ventana.estado(_caso._reloj.momentoActual) == EstadoDelCodigo.vencido) {
      _vigilancia?.cancel();
      unawaited(_terminar(const CodigoVencido()));
    }
  }

  Future<void> _seQuemo() async {
    await _soltar();
    try {
      await _caso._presentar.asentar(
          AsientoDeSincronizacion.codigoQuemado,
          'El código para conectar los equipos dejó de servir: hubo '
          '${VentanaDeEmparejamiento.intentosPermitidos} intentos fallidos',
          _idUsuario);
      _dar(const CodigoQuemado());
    } catch (error, rastro) {
      await _fallar(error, rastro);
    }
  }

  Future<void> _seConecto(CanalSeguro canal, EquipoPresentado propio) async {
    _canal = canal;
    _codigo = null;
    _vigilancia?.cancel();
    if (_soltada) {
      return canal.cerrar();
    }
    try {
      final ResultadoDePresentacion resultado = await _caso._presentar
          .hacer(canal: canal, propio: propio, empiezo: false, idUsuario: _idUsuario);
      if (resultado is EquiposConectados) {
        await _enLaRed?.cerrar();
        _dar(resultado);
      } else {
        await _terminar(resultado);
      }
    } catch (error, rastro) {
      await _fallar(error, rastro);
    }
  }

  Future<void> _terminar(ResultadoDeEspera resultado) async {
    await _soltar();
    _dar(resultado);
  }

  Future<void> _fallar(Object error, StackTrace rastro) async {
    await _soltar();
    if (!_resultado.isCompleted) {
      _resultado.completeError(error, rastro);
    }
  }

  void _dar(ResultadoDeEspera resultado) {
    if (!_resultado.isCompleted) {
      _resultado.complete(resultado);
    }
  }

  /// La única que suelta todo, y la usan todos los finales.
  Future<void> _soltar() async {
    _soltada = true;
    _codigo = null;
    _vigilancia?.cancel();
    if (!_lista.isCompleted) {
      _lista.complete(false);
    }
    await _enLaRed?.cerrar();
    await _canal?.cerrar();
  }
}

/// Le contesta al transporte con la ventana del código.
class _Portero implements PorteroDeLaEspera {
  const _Portero(this._espera, this._ventana, this._propio);

  final EsperaDeEquipo _espera;
  final VentanaDeEmparejamiento _ventana;
  final EquipoPresentado _propio;

  DateTime get _ahora => _espera._caso._reloj.momentoActual;

  @override
  bool get elCodigoSirve => _ventana.estado(_ahora) == EstadoDelCodigo.vigente;

  @override
  bool intentoFallido() {
    final bool quemado = _ventana.anotarFallo(_ahora) == EstadoDelCodigo.quemado;
    if (quemado) {
      unawaited(_espera._seQuemo());
    }
    return quemado;
  }

  @override
  bool codigoAcertado() => _ventana.usar(_ahora);

  @override
  void conectado(CanalSeguro canal) => unawaited(_espera._seConecto(canal, _propio));
}
