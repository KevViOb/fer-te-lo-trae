import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/cliente/codigo_cliente.dart';
import '../../dominio/sincronizacion/avisos_de_fusion.dart';
import '../../dominio/sincronizacion/conjunto_de_registros.dart';
import '../../dominio/sincronizacion/equipo_presentado.dart';
import '../../dominio/sincronizacion/huella.dart';
import '../../dominio/sincronizacion/plan_de_fusion.dart';
import '../../dominio/sincronizacion/registro.dart';
import '../../dominio/sincronizacion/registro_de_cliente.dart';
import '../../dominio/sincronizacion/validar_recibido.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/almacen_de_sincronizacion.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/calculador_de_huella.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/trabajo_aparte.dart';
import '../puertos/salida/transporte_sincronizacion.dart';
import 'asientos_de_sincronizacion.dart';
import 'conversacion_de_sincronizacion.dart';
import 'copia_automatica.dart';
import 'resultados_de_sincronizacion.dart';

/// Pide la contraseña del propietario para aprobar al otro equipo, y devuelve lo que contestó el
/// control de acceso.
typedef PedirAprobacion = Future<Permiso> Function();

/// Pasarse las ventas con el equipo del otro lado del canal.
class SincronizarDatos {
  const SincronizarDatos({
    required AlmacenDeSincronizacion almacen,
    required CalculadorDeHuella huella,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
    required FechaDeMarca fechaDe,
    required TrabajoAparte aparte,
    required CopiaAutomatica copia,
    required Bitacora bitacora,
    Duration plazo = plazoDeSiempre,
    Duration paraAprobar = paraAprobarDeSiempre,
    Duration Function(DateTime) desfaseDe = _desfaseDe,
    int topeDeRegistros = 500000,
    int topeDeBytes = 256 * 1024 * 1024,
  })  : _almacen = almacen,
        _huella = huella,
        _reloj = reloj,
        _identificadores = identificadores,
        _fechaDe = fechaDe,
        _aparte = aparte,
        _copia = copia,
        _bitacora = bitacora,
        _plazo = plazo,
        _paraAprobar = paraAprobar,
        _desfaseDeEste = desfaseDe,
        _topeDeRegistros = topeDeRegistros,
        _topeDeBytes = topeDeBytes;

  static const Duration plazoDeSiempre = Duration(minutes: 5);
  static const Duration paraAprobarDeSiempre = Duration(minutes: 3);

  final AlmacenDeSincronizacion _almacen;
  final CalculadorDeHuella _huella;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;
  final FechaDeMarca _fechaDe;
  final TrabajoAparte _aparte;
  final CopiaAutomatica _copia;
  final Bitacora _bitacora;
  final Duration _plazo;

  /// Lo que se espera la contraseña.
  final Duration _paraAprobar;
  final Duration Function(DateTime) _desfaseDeEste;

  /// Diez años de ventas son mucho menos.
  final int _topeDeRegistros;
  final int _topeDeBytes;

  static Duration _desfaseDe(DateTime momento) => momento.timeZoneOffset;

  /// Sin el [permiso] de sincronizar lanza `PermisoInvalido` y no manda nada.
  SincronizacionEnCurso ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
    required CanalSeguro canal,
    required EquipoPresentado otro,
    required bool empiezo,
    required PedirAprobacion aprobar,
  }) {
    permiso.exigirPara(Accion.sincronizarDispositivos, idUsuario);
    return _EnCurso(this, idUsuario, canal, otro, empiezo, aprobar);
  }
}

/// La cancelaron.
final class _Cancelada implements Exception {
  const _Cancelada();
}

final class _NoAprobado implements Exception {
  const _NoAprobado(this.porQue);

  final String porQue;
}

class _EnCurso implements SincronizacionEnCurso {
  _EnCurso(this._caso, this._idUsuario, this._canal, this._otro, this._empiezo,
      this._pedirAprobacion)
      : _conversacion = Conversacion(_canal, plazo: _caso._plazo) {
    _resultado.future.ignore();
    unawaited(_correr());
  }

  /// Cuántos registros se trabajan antes de ceder el turno, para que la pantalla no se trabe y el
  /// latido del canal siga saliendo.
  static const int _porTanda = 100;

  static const Duration _diferenciaMaxima = Duration(minutes: 5);
  static final RegExp _entradaDelIndice = RegExp(r'^([A-Za-z0-9_-]{1,64}) ([0-9a-f]{64})$');

  final SincronizarDatos _caso;
  final String _idUsuario;
  final CanalSeguro _canal;
  final EquipoPresentado _otro;
  final bool _empiezo;
  final PedirAprobacion _pedirAprobacion;
  final Conversacion _conversacion;

  final Completer<ResultadoDeSincronizacion> _resultado = Completer<ResultadoDeSincronizacion>();
  final StreamController<AvanceDeSincronizacion> _cambios =
      StreamController<AvanceDeSincronizacion>.broadcast();

  AvanceDeSincronizacion _ahora = const AvanceDeSincronizacion(PasoDeSincronizacion.hora);
  bool _cancelada = false;
  bool _guardando = false;

  /// Que se está esperando la contraseña del propietario.
  bool _aprobando = false;

  /// El identificador del otro, si al guardar hay que recordarlo.
  String? _recordar;

  @override
  Future<ResultadoDeSincronizacion> get resultado => _resultado.future;

  @override
  AvanceDeSincronizacion get avanceActual => _ahora;

  @override
  Stream<AvanceDeSincronizacion> get avance => _cambios.stream;

  @override
  bool get sePuedeCancelar => !_guardando && !_resultado.isCompleted;

  @override
  Future<void> cancelar() async {
    if (!sePuedeCancelar) {
      return;
    }
    _cancelada = true;

    _resultado.complete(const SincronizacionCancelada());

    final MotivoDeAborto? motivo = _aprobando
        ? MotivoDeAborto.noAprobado
        : _ahora.paso == PasoDeSincronizacion.esperandoAprobacion
            ? MotivoDeAborto.cancelado
            : null;
    await (motivo == null ? _canal.cerrar() : _conversacion.abortar(motivo));
  }

  void _poner(PasoDeSincronizacion paso, {int hecho = 0, int total = 0}) {
    _seguir();
    _ahora = AvanceDeSincronizacion(paso, hecho: hecho, total: total);
    _cambios.add(_ahora);
  }

  void _seguir() {
    if (_cancelada) {
      throw const _Cancelada();
    }
  }

  Future<void> _ceder(int hechos) async {
    if (hechos % _porTanda == 0) {
      await Future<void>.delayed(Duration.zero);
    }
    _seguir();
  }

  Future<void> _correr() async {
    try {
      ResultadoDeSincronizacion fin = await _hastaElFinal();

      if (fin case final SincronizacionGuardada guardada) {
        fin = guardada.conCopia(await _caso._copia.ejecutar(
            idUsuario: _idUsuario, alCopiar: () => _poner(PasoDeSincronizacion.copiando)));
      }
      if (!_resultado.isCompleted) {
        _resultado.complete(fin);
      }
    } catch (error, rastro) {
      if (!_resultado.isCompleted) {
        _resultado.completeError(error, rastro);
      }
    }
    await _cambios.close();
  }

  /// Los finales en que acá no se guardó nada.
  Future<ResultadoDeSincronizacion> _hastaElFinal() async {
    try {
      return await _conversar();
    } on _Cancelada {
      return const SincronizacionCancelada();
    } on ElOtroAborto catch (aborto) {
      await _canal.cerrar();
      return switch (aborto.motivo) {
        MotivoDeAborto.ilegible => const ElOtroNoPudoLeer(),
        MotivoDeAborto.numeros => HayNumerosRepetidos(aborto.numeros),
        MotivoDeAborto.noCoincide => const NoQuedarianIguales(),
        MotivoDeAborto.cambio || MotivoDeAborto.fallo => const ElOtroNoGuardo(),
        MotivoDeAborto.noAprobado => const ElOtroNoAprobo(),
        MotivoDeAborto.cancelado => const ElOtroCancelo(),
      };
    } on _NoAprobado catch (no) {
      await _conversacion.abortar(MotivoDeAborto.noAprobado);
      return NoSeAproboAqui(no.porQue);
    } on RegistroIlegible {
      await _conversacion.abortar(MotivoDeAborto.ilegible);
      return const LoRecibidoIlegible();
    } on CanalCerrado {
      await _canal.cerrar();
      return const SeCortoLaSincronizacion();
    } on TimeoutException {
      await _canal.cerrar();
      return const SeCortoLaSincronizacion();
    } catch (_) {
      await _conversacion.abortar(MotivoDeAborto.fallo);
      rethrow;
    }
  }

  Future<ResultadoDeSincronizacion> _conversar() async {
    _poner(PasoDeSincronizacion.hora);
    final RelojesDistintos? relojes = await _compararLaHora();
    if (relojes != null) {
      return relojes;
    }

    await _aprobarse();

    _poner(PasoDeSincronizacion.comparando);
    final ConjuntoDeRegistros propio = await _caso._almacen.foto();
    final Indice mio = await _resumir(propio);
    final Indice suyo;
    if (_empiezo) {
      await _mandarIndice(mio);
      suyo = await _recibirIndice();
    } else {
      suyo = await _recibirIndice();
      await _mandarIndice(mio);
    }

    final ConjuntoDeRegistros recibido;
    if (_empiezo) {
      await _mandarRegistros(propio, mio, suyo);
      recibido = await _recibirRegistros(mio, suyo);
    } else {
      recibido = await _recibirRegistros(mio, suyo);
      await _mandarRegistros(propio, mio, suyo);
    }

    _poner(PasoDeSincronizacion.comprobando);
    await _ceder(0);
    final PlanDeFusion plan = await _caso._aparte.hacer(_armarPlan(
      propio,
      mio,
      recibido,
      _caso._huella,
      topeDeRegistros: _caso._topeDeRegistros,
      topeDeBytes: _caso._topeDeBytes,
    ));
    _seguir();
    if (plan.numerosRepetidos.isNotEmpty) {
      await _conversacion.abortar(MotivoDeAborto.numeros, numeros: plan.numerosRepetidos);
      return HayNumerosRepetidos(plan.numerosRepetidos);
    }
    if (!await _coinciden(plan.huellaFinal)) {
      await _conversacion.abortar(MotivoDeAborto.noCoincide);
      return const NoQuedarianIguales();
    }
    return _empiezo ? _guardarPrimero(plan) : _guardarDespues(plan);
  }

  /// Hasta que termina no sale ningún registro, ni de acá ni del otro.
  Future<void> _aprobarse() async {
    final bool meFalta = !await _caso._almacen.conoce(_otro.id);
    await _conversacion.mandar(Mensaje.situacion, <int>[meFalta ? 1 : 0]);
    final bool leFalta = _leFaltaSegun(await _conversacion.recibir(Mensaje.situacion));

    final Future<void> meAprobo =
        leFalta ? _conversacion.recibir(Mensaje.aprobado) : Future<void>.value();
    meAprobo.ignore();
    if (meFalta) {
      await _aprobarAlOtro(meAprobo);
      await _conversacion.mandar(Mensaje.aprobado);
      _recordar = _otro.id;
    }
    if (leFalta) {
      _poner(PasoDeSincronizacion.esperandoAprobacion);
      await meAprobo;
    }
  }

  static bool _leFaltaSegun(Uint8List cuerpo) =>
      cuerpo.length == 1 && cuerpo.first <= 1 ? cuerpo.first == 1 : throw const RegistroIlegible(null);

  Future<void> _aprobarAlOtro(Future<void> meAprobo) async {
    final Completer<Permiso> respuesta = Completer<Permiso>();
    void noVaASer(Object error, [StackTrace? rastro]) {
      if (!respuesta.isCompleted) {
        respuesta.completeError(error, rastro);
      }
    }

    _poner(PasoDeSincronizacion.aprobando);
    _aprobando = true;
    unawaited(Future<Permiso>.sync(_pedirAprobacion).then((Permiso permiso) {
      if (!respuesta.isCompleted) {
        respuesta.complete(permiso);
      }
    }, onError: noVaASer));
    unawaited(_escucharAlOtro(meAprobo).then((_) {}, onError: noVaASer));

    final Permiso permiso;
    try {
      permiso = await respuesta.future.timeout(_caso._paraAprobar);
      _seguir();
    } on TimeoutException {
      await _noSeAprobo('Nadie contestó a tiempo');
    } catch (error) {
      await _asentarQueNo(switch (error) {
        _ when _cancelada => 'Se canceló',
        CanalCerrado() => 'Se cortó la conexión',
        ElOtroAborto(motivo: MotivoDeAborto.cancelado) => 'Se canceló en el otro equipo',
        ElOtroAborto(motivo: MotivoDeAborto.noAprobado) => 'El otro equipo no aprobó éste',
        _ => 'Algo falló',
      });
      rethrow;
    } finally {
      _aprobando = false;
    }
    if (permiso is! PermisoSensible) {
      await _noSeAprobo(permiso is Denegado ? permiso.motivo : 'No se confirmó la identidad');
    }
    permiso.exigirPara(Accion.aprobarEquipo, _idUsuario);
    await _asentar(AsientoDeSincronizacion.equipoAprobado, 'Se aprobó $_conQuien');
  }

  /// Mientras se espera a la persona de acá.
  Future<void> _escucharAlOtro(Future<void> meAprobo) async {
    await meAprobo;
    await _conversacion.escuchar();
    throw const RegistroIlegible(null);
  }

  Future<Never> _noSeAprobo(String porQue) async {
    await _asentarQueNo(porQue);
    throw _NoAprobado(porQue);
  }

  Future<void> _asentarQueNo(String porQue) =>
      _asentar(AsientoDeSincronizacion.equipoNoAprobado, 'No se aprobó $_conQuien. $porQue');

  String get _conQuien => '${_otro.equipo}, donde estaba ${_otro.persona}';

  Future<void> _asentar(String tipo, String detalle) => _caso._bitacora.asentar(AsientoBitacora(
        id: _caso._identificadores.nuevo(),
        momento: _caso._reloj.momentoActual,
        tipo: tipo,
        detalle: detalle,
        idAutor: _idUsuario,
      ));

  /// Estático a propósito.
  static PlanDeFusion Function() _armarPlan(
    ConjuntoDeRegistros propio,
    Indice indicePropio,
    ConjuntoDeRegistros recibido,
    CalculadorDeHuella huella, {
    required int topeDeRegistros,
    required int topeDeBytes,
  }) =>
      () {
        final PlanDeFusion plan = PlanDeFusion.entre(
          propio: propio,
          indicePropio: indicePropio,
          recibido: recibido,
          resumen: huella.sha256,
        );
        final Iterable<Registro> quedaria = plan.quedaria.todos;
        if (quedaria.length > topeDeRegistros ||
            Conversacion.loQueOcupan(quedaria) > topeDeBytes) {
          throw const RegistroIlegible(null);
        }
        return plan;
      };

  /// El que empieza avisa que está y recién ahí el otro mira su reloj.
  Future<RelojesDistintos?> _compararLaHora() async {
    final HoraDeEquipo aqui;
    final HoraDeEquipo alla;
    if (_empiezo) {
      await _conversacion.mandar(Mensaje.listo);
      alla = _horaLeida(await _conversacion.recibir(Mensaje.hora));
      aqui = _miHora();
      await _conversacion.mandar(Mensaje.hora, _horaEscrita(aqui));
    } else {
      await _conversacion.recibir(Mensaje.listo);
      aqui = _miHora();
      await _conversacion.mandar(Mensaje.hora, _horaEscrita(aqui));
      alla = _horaLeida(await _conversacion.recibir(Mensaje.hora));
    }
    final bool sirven = aqui.desfaseConUtc == alla.desfaseConUtc &&
        aqui.instante.difference(alla.instante).abs() <= _diferenciaMaxima;
    try {
      if (_empiezo) {
        await _conversacion.recibir(Mensaje.entendido);
      } else {
        await _conversacion.mandar(Mensaje.entendido);
      }
    } on CanalCerrado {
      if (sirven) {
        rethrow;
      }
    }
    return sirven ? null : RelojesDistintos(aqui: aqui, alla: alla);
  }

  HoraDeEquipo _miHora() {
    final DateTime momento = _caso._reloj.momentoActual;
    return HoraDeEquipo(momento.toUtc(), _caso._desfaseDeEste(momento));
  }

  static List<int> _horaEscrita(HoraDeEquipo hora) =>
      utf8.encode(jsonEncode(<String, Object>{
        'instante': hora.instante.toIso8601String(),
        'desfase': hora.desfaseConUtc.inMinutes,
      }));

  static HoraDeEquipo _horaLeida(Uint8List bytes) {
    final Object? json = _json(bytes);
    if (json case {'instante': final String texto, 'desfase': final int minutos}
        when minutos.abs() <= 24 * 60) {
      final DateTime? instante = DateTime.tryParse(texto);
      if (instante != null && instante.isUtc && instante.year >= 1970 && instante.year <= 9999) {
        return HoraDeEquipo(instante, Duration(minutes: minutos));
      }
    }
    throw const RegistroIlegible(null);
  }

  static Object? _json(Uint8List bytes) {
    try {
      return jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const RegistroIlegible(null);
    }
  }

  Future<Indice> _resumir(ConjuntoDeRegistros propio) async {
    final Indice indice = <ClaveDeRegistro, String>{};
    int hechos = 0;
    for (final Registro registro in propio.todos) {
      await _ceder(hechos);
      indice[registro.clave] = huellaDe(registro, _caso._huella.sha256);
      hechos++;
    }
    return indice;
  }

  Future<void> _mandarIndice(Indice indice) {
    int hechos = 0;
    return _conversacion.mandarSecuencia(
      <Elemento>[
        for (final MapEntry<ClaveDeRegistro, String> uno in indice.entries)
          (tipo: uno.key.tipo.index, bytes: utf8.encode('${uno.key.id} ${uno.value}')),
      ],
      trasCada: () => _ceder(++hechos),
    );
  }

  Future<Indice> _recibirIndice() async {
    final Indice indice = <ClaveDeRegistro, String>{};
    await _conversacion.recibirSecuencia(
      topeDe: (int tipo) => tipo < TipoDeRegistro.values.length ? 64 + 1 + 64 : -1,
      topeTotal: _caso._topeDeBytes,
      alElemento: (int tipo, Uint8List bytes) async {
        final RegExpMatch? entrada = _entradaDelIndice.firstMatch(String.fromCharCodes(bytes));
        if (entrada == null || indice.length >= _caso._topeDeRegistros) {
          throw const RegistroIlegible(null);
        }
        final ClaveDeRegistro clave = (tipo: TipoDeRegistro.values[tipo], id: entrada[1]!);
        if (indice.containsKey(clave)) {
          throw RegistroIlegible(clave.tipo);
        }
        indice[clave] = entrada[2]!;
        await _ceder(indice.length);
      },
    );
    return indice;
  }

  /// Lo que al otro le falta o tiene distinto, sin que lo pida.
  Future<void> _mandarRegistros(ConjuntoDeRegistros propio, Indice mio, Indice suyo) async {
    final List<ClaveDeRegistro> claves = <ClaveDeRegistro>[
      for (final MapEntry<ClaveDeRegistro, String> uno in mio.entries)
        if (suyo[uno.key] != uno.value) uno.key,
    ];
    int hechos = 0;
    _poner(PasoDeSincronizacion.enviando, total: claves.length);
    await _conversacion.mandarSecuencia(
      claves.map((ClaveDeRegistro clave) =>
          (tipo: clave.tipo.index, bytes: utf8.encode(propio.buscar(clave)!.escritura))),
      trasCada: () {
        _poner(PasoDeSincronizacion.enviando, hecho: ++hechos, total: claves.length);
        return _ceder(hechos);
      },
    );
  }

  /// Tiene que llegar exactamente lo que el índice del otro anunció, ni más ni menos.
  Future<ConjuntoDeRegistros> _recibirRegistros(Indice mio, Indice suyo) async {
    final Set<ClaveDeRegistro> faltan = <ClaveDeRegistro>{
      for (final MapEntry<ClaveDeRegistro, String> uno in suyo.entries)
        if (mio[uno.key] != uno.value) uno.key,
    };
    final int total = faltan.length;
    final LectorDeRegistros lector = LectorDeRegistros(_caso._fechaDe);
    final List<Registro> llegados = <Registro>[];
    _poner(PasoDeSincronizacion.recibiendo, total: total);
    await _conversacion.recibirSecuencia(
      topeDe: (int tipo) =>
          tipo < TipoDeRegistro.values.length ? TipoDeRegistro.values[tipo].tope * 3 : -1,
      topeTotal: _caso._topeDeBytes,
      alElemento: (int tipo, Uint8List bytes) async {
        final Registro registro = lector.leer(_json(bytes));
        if (registro.tipo.index != tipo ||
            !faltan.remove(registro.clave) ||
            huellaDe(registro, _caso._huella.sha256) != suyo[registro.clave]) {
          throw RegistroIlegible(registro.tipo);
        }
        llegados.add(registro);
        _poner(PasoDeSincronizacion.recibiendo, hecho: llegados.length, total: total);
        await _ceder(llegados.length);
      },
    );
    if (faltan.isNotEmpty) {
      throw const RegistroIlegible(null);
    }
    return ConjuntoDeRegistros.de(llegados);
  }

  Future<bool> _coinciden(String mia) async {
    final List<int> escrita = utf8.encode(mia);
    if (_empiezo) {
      await _conversacion.mandar(Mensaje.huella, escrita);
    }
    final Uint8List suya = await _conversacion.recibir(Mensaje.huella);
    final bool iguales = String.fromCharCodes(suya) == mia;
    if (!_empiezo && iguales) {
      await _conversacion.mandar(Mensaje.huella, escrita);
    }
    return iguales;
  }

  List<AsientoBitacora> _asientos(PlanDeFusion plan, CuentaDeRegistros recibido) =>
      asientosDeSincronizacion(
        plan: plan,
        recibido: recibido,
        otro: _otro,
        idUsuario: _idUsuario,
        momento: _caso._reloj.momentoActual,
        identificadores: _caso._identificadores,
        fechaDe: _caso._fechaDe,
      );

  /// Desde acá no se cancela, y con la base abierta no se espera nada de la red.
  Future<void> _guardar(PlanDeFusion plan, CuentaDeRegistros recibido) async {
    _seguir();
    _guardando = true;
    _poner(PasoDeSincronizacion.guardando);

    await _ceder(0);
    await _caso._almacen.incorporar(plan,
        asientos: _asientos(plan, recibido), recordar: _recordar);
  }

  Future<ResultadoDeSincronizacion> _guardarPrimero(PlanDeFusion plan) async {
    final CuentaDeRegistros recibido = cuentaDe(plan);
    try {
      await _guardar(plan, recibido);
    } on LoPropioCambio {
      await _conversacion.abortar(MotivoDeAborto.cambio);
      return const CambioLoGuardado(elOtroGuardo: false);
    }
    return _confirmar(plan, recibido);
  }

  /// Ya se guardó.
  Future<ResultadoDeSincronizacion> _confirmar(PlanDeFusion plan, CuentaDeRegistros recibido) async {
    final ({
      List<Conflicto> conflictos,
      List<AvisoDeFusion> avisos,
      Map<String, ClienteNombrado> clientes,
    }) detalle = _detalle(plan);
    try {
      _ahora = const AvanceDeSincronizacion(PasoDeSincronizacion.confirmando);
      _cambios.add(_ahora);
      final (Mensaje que, Uint8List cuerpo) =
          await _conversacion.confirmar(_cuentaEscrita(recibido));
      if (que == Mensaje.noGuarde) {
        await _conversacion.despedirse(Mensaje.adios);
        return GuardadoSoloAqui(
          recibido: recibido,
          conflictos: detalle.conflictos,
          avisos: detalle.avisos,
          diasQueCambian: plan.diasQueCambian,
          clientes: detalle.clientes,
        );
      }
      if (que == Mensaje.guarde) {
        final CuentaDeRegistros enviado = _cuentaLeida(cuerpo);
        await _conversacion.despedirse(Mensaje.adios);
        return _completa(plan, recibido, enviado);
      }
    } on ElOtroAborto {
      await _canal.cerrar();
      return GuardadoSoloAqui(
        recibido: recibido,
        conflictos: detalle.conflictos,
        avisos: detalle.avisos,
        diasQueCambian: plan.diasQueCambian,
        clientes: detalle.clientes,
      );
    } on CanalCerrado {
      // Un fallo acá no cambia el resultado.
    } on TimeoutException {
      // Un fallo acá no cambia el resultado.
    } on RegistroIlegible {
      // Un fallo acá no cambia el resultado.
    }
    await _canal.cerrar();
    return GuardadoSinConfirmar(
      recibido: recibido,
      conflictos: detalle.conflictos,
      avisos: detalle.avisos,
      diasQueCambian: plan.diasQueCambian,
      clientes: detalle.clientes,
    );
  }

  Future<ResultadoDeSincronizacion> _guardarDespues(PlanDeFusion plan) async {
    final CuentaDeRegistros enviado = _cuentaLeida(await _conversacion.recibir(Mensaje.guarde));
    final CuentaDeRegistros recibido = cuentaDe(plan);
    try {
      await _guardar(plan, recibido);
    } on LoPropioCambio {
      await _conversacion.despedirse(Mensaje.noGuarde, esperar: Mensaje.adios);
      return const CambioLoGuardado(elOtroGuardo: true);
    } on _Cancelada {
      rethrow;
    } catch (_) {
      await _conversacion.despedirse(Mensaje.noGuarde, esperar: Mensaje.adios);
      await _canal.cerrar();
      rethrow;
    }
    _ahora = const AvanceDeSincronizacion(PasoDeSincronizacion.confirmando);
    _cambios.add(_ahora);
    await _conversacion.despedirse(Mensaje.guarde, cuerpo: _cuentaEscrita(recibido), esperar: Mensaje.adios);
    return _completa(plan, recibido, enviado);
  }

  SincronizacionCompleta _completa(
    PlanDeFusion plan,
    CuentaDeRegistros recibido,
    CuentaDeRegistros enviado,
  ) {
    final detalle = _detalle(plan);
    return SincronizacionCompleta(
      recibido: recibido,
      enviado: enviado,
      conflictos: detalle.conflictos,
      avisos: detalle.avisos,
      diasQueCambian: plan.diasQueCambian,
      clientes: detalle.clientes,
    );
  }

  static ({
    List<Conflicto> conflictos,
    List<AvisoDeFusion> avisos,
    Map<String, ClienteNombrado> clientes,
  }) _detalle(PlanDeFusion plan) {
    final Set<String> nombrados = <String>{
      for (final Conflicto conflicto in plan.conflictos)
        if (conflicto is ConflictoDeCliente) conflicto.id,
      for (final AvisoDeFusion aviso in plan.avisos) ...aviso.nombrados,
    };
    return (
      conflictos: plan.conflictos,
      avisos: plan.avisos,
      clientes: <String, ClienteNombrado>{
        for (final String id in nombrados)
          if (plan.quedaria.clientes[id] case final RegistroDeCliente cliente)
            cliente.id: (
              codigo: CodigoCliente(cliente.codigo).presentado,
              nombre: cliente.nombre,
            ),
      },
    );
  }

  static List<int> _cuentaEscrita(CuentaDeRegistros cuenta) =>
      utf8.encode(jsonEncode(<String, int>{
        'clientes': cuenta.clientes,
        'cotizaciones': cuenta.cotizaciones,
        'ventas': cuenta.ventas,
        'abonos': cuenta.abonos,
        'anulaciones': cuenta.anulaciones,
        'bitacora': cuenta.bitacora,
      }));

  static CuentaDeRegistros _cuentaLeida(Uint8List bytes) {
    if (_json(bytes)
        case {
          'clientes': final int clientes,
          'cotizaciones': final int cotizaciones,
          'ventas': final int ventas,
          'abonos': final int abonos,
          'anulaciones': final int anulaciones,
          'bitacora': final int bitacora,
        }
        when <int>[clientes, cotizaciones, ventas, abonos, anulaciones, bitacora]
            .every((int n) => n >= 0)) {
      return CuentaDeRegistros(
        clientes: clientes,
        cotizaciones: cotizaciones,
        ventas: ventas,
        abonos: abonos,
        anulaciones: anulaciones,
        bitacora: bitacora,
      );
    }
    throw const RegistroIlegible(null);
  }
}
