import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../../../nucleo/aplicacion/puertos/salida/transporte_sincronizacion.dart';
import '../../../nucleo/seguridad/codigo_de_emparejamiento.dart';
import 'busqueda_en_la_red.dart';
import 'canal_cifrado.dart';
import 'rechazo.dart';
import 'red_local.dart';
import 'saludo.dart';
import 'tramas.dart';

/// El lado que muestra el código.
class EsperaPorRedLocal implements EsperaEnLaRed {
  EsperaPorRedLocal._({
    required CodigoDeEmparejamiento codigo,
    required PorteroDeLaEspera portero,
    required Saludo saludo,
    required RedLocal red,
    required TiemposDeRed tiempos,
    required List<ServerSocket> servidores,
    required ContestadorDeBusqueda? contestador,
    required this.direcciones,
  })  : _codigo = codigo,
        _portero = portero,
        _saludo = saludo,
        _red = red,
        _tiempos = tiempos,
        _servidores = servidores,
        _contestador = contestador {
    for (final ServerSocket servidor in _servidores) {
      servidor.listen(_atender, onError: (Object _) {});
    }
  }

  /// Escucha en [puerto], o en el que haya si está ocupado.
  static Future<EsperaPorRedLocal> abrir({
    required CodigoDeEmparejamiento codigo,
    required PorteroDeLaEspera portero,
    required Saludo saludo,
    required RedLocal red,
    required TiemposDeRed tiempos,
    required List<InternetAddress> direcciones,
    required int puerto,
    required int puertoDeBusqueda,
  }) async {
    final List<ServerSocket> servidores = await _escuchar(direcciones, puerto);
    final int elegido = servidores.first.port;
    return EsperaPorRedLocal._(
      codigo: codigo,
      portero: portero,
      saludo: saludo,
      red: red,
      tiempos: tiempos,
      servidores: servidores,
      contestador: await ContestadorDeBusqueda.abrir(
        red: red,
        puerto: puertoDeBusqueda,
        puertoDeConexion: elegido,
        escuchaEn: <InternetAddress>[
          for (final ServerSocket servidor in servidores) servidor.address,
        ],
        entrePreguntas: tiempos.entrePreguntas,
      ),
      direcciones: <String>[
        for (final ServerSocket servidor in servidores)
          elegido == puerto ? servidor.address.address : '${servidor.address.address}:$elegido',
      ],
    );
  }

  /// Un socket por cada una de las [direcciones], todos en el mismo puerto.
  static Future<List<ServerSocket>> _escuchar(List<InternetAddress> direcciones, int puerto) async {
    final List<ServerSocket> deSiempre = await _escucharEn(direcciones, puerto);
    if (deSiempre.isNotEmpty && deSiempre.length == direcciones.length) {
      return deSiempre;
    }

    for (final ServerSocket servidor in deSiempre) {
      await servidor.close();
    }
    final List<ServerSocket> otro = await _escucharEn(direcciones, 0);
    if (otro.isEmpty) {
      throw const NoSePudoEscuchar();
    }
    return otro;
  }

  /// Los que se pudieron abrir.
  static Future<List<ServerSocket>> _escucharEn(
      List<InternetAddress> direcciones, int puerto) async {
    final List<ServerSocket> abiertos = <ServerSocket>[];
    for (final InternetAddress direccion in direcciones) {
      try {
        abiertos.add(await ServerSocket.bind(
            direccion, puerto == 0 && abiertos.isNotEmpty ? abiertos.first.port : puerto));
      } on SocketException {
        // Un fallo acá no cambia el resultado.
      }
    }
    return abiertos;
  }

  static const int _maximoDeConexiones = 8;
  static const int _maximoPorDireccion = 2;

  /// Cada saludo hace derivar el código, que es lo caro.
  static const int _maximoDeSaludosSinPrueba = 3;

  @override
  final List<String> direcciones;

  final PorteroDeLaEspera _portero;
  final Saludo _saludo;
  final RedLocal _red;
  final TiemposDeRed _tiempos;
  final List<ServerSocket> _servidores;
  final ContestadorDeBusqueda? _contestador;

  /// Nulo desde que se cierra.
  CodigoDeEmparejamiento? _codigo;

  /// Con la dirección de donde viene cada una.
  final Map<ConexionDeTramas, String> _abiertas = <ConexionDeTramas, String>{};

  /// Cuántos saludos de cada dirección no llegaron a mandar su prueba.
  final Map<String, int> _sinPrueba = <String, int>{};

  bool _hayTurno = true;

  Future<void> _atender(Socket socket) async {
    final String? origen = _origenDe(socket);
    if (_codigo == null || origen == null || !_hayLugarPara(origen)) {
      socket.destroy();
      return;
    }
    final ConexionDeTramas conexion = ConexionDeTramas(socket);
    _abiertas[conexion] = origen;
    try {
      await _conversar(conexion, origen);
    } on ConexionDescartada {
      // Un fallo acá no cambia el resultado.
    }

    if (_abiertas.remove(conexion) != null) {
      conexion.cerrar();
    }
  }

  /// Nulo si no es de la red.
  String? _origenDe(Socket socket) {
    try {
      final InternetAddress origen = socket.remoteAddress;
      return _red.admite(origen) ? origen.address : null;
    } on SocketException {
      return null;
    }
  }

  bool _hayLugarPara(String origen) =>
      _abiertas.length < _maximoDeConexiones &&
      _abiertas.values.where((String otro) => otro == origen).length < _maximoPorDireccion;

  Future<void> _conversar(ConexionDeTramas conexion, String origen) async {
    final Trama hola =
        await conexion.leer(maximo: Saludo.maximoDeHola, plazo: _tiempos.mensaje);
    final int? version = Saludo.versionDe(hola);
    if (version == null) {
      throw const ConexionDescartada();
    }
    if (version != Saludo.version) {
      return _despedir(conexion, MotivoDeRechazo.otraVersion);
    }
    final CodigoDeEmparejamiento? codigo = _codigo;
    if (codigo == null || !_portero.elCodigoSirve) {
      return _despedir(conexion, MotivoDeRechazo.codigoNoReconocido);
    }
    if (!_hayTurno) {
      return _despedir(conexion, MotivoDeRechazo.ocupado);
    }
    final int antes = _sinPrueba[origen] ?? 0;
    if (antes >= _maximoDeSaludosSinPrueba) {
      throw const ConexionDescartada();
    }
    _hayTurno = false;

    _sinPrueba[origen] = antes + 1;
    try {
      await _probar(conexion, hola, codigo, alLlegarLaPrueba: () => _sinPrueba[origen] = antes);
    } finally {
      _hayTurno = true;
    }
  }

  Future<void> _probar(
      ConexionDeTramas conexion, Trama hola, CodigoDeEmparejamiento codigo,
      {required void Function() alLlegarLaPrueba}) async {
    final ParEfimero par = await _saludo.nuevoPar();
    final Trama respuesta = _saludo.respuesta(par);
    await conexion.enviar(respuesta);
    final ClavesDelSaludo claves = await _saludo.derivar(
      propio: par,
      soyElQueConecta: false,
      codigo: codigo,
      hola: hola,
      respuesta: respuesta,
    );
    try {
      final Trama esperada = await _saludo.pruebaDelQueConecta(claves);
      final Trama recibida =
          await conexion.leer(maximo: Saludo.maximoDeLoDemas, plazo: _tiempos.prueba);
      if (recibida.tipo != TipoDeTrama.pruebaDelQueConecta) {
        throw const ConexionDescartada();
      }
      alLlegarLaPrueba();
      final Trama propia = await _saludo.pruebaDelQueEspera(claves, recibida);
      if (_codigo == null) {
        throw const ConexionDescartada();
      }
      _decidir(conexion, claves, acerto: Saludo.coinciden(esperada, recibida), propia: propia);
    } finally {
      claves.destruir();
    }
  }

  /// Sin ninguna espera adentro.
  void _decidir(
    ConexionDeTramas conexion,
    ClavesDelSaludo claves, {
    required bool acerto,
    required Trama propia,
  }) {
    if (!acerto) {
      _abiertas.remove(conexion);
      _despedir(
          conexion,
          _portero.intentoFallido()
              ? MotivoDeRechazo.codigoQuemado
              : MotivoDeRechazo.codigoNoReconocido);
      return;
    }
    if (!_portero.codigoAcertado()) {
      _despedir(conexion, MotivoDeRechazo.codigoNoReconocido);
      return;
    }
    _abiertas.remove(conexion);

    conexion.enviar(propia).ignore();
    final CanalCifrado canal = CanalCifrado(
      conexion: conexion,
      claveDeSalida: Uint8List.fromList(claves.haciaElQueConecta),
      claveDeEntrada: Uint8List.fromList(claves.haciaElQueEspera),
      latido: _tiempos.latido,
      silencio: _tiempos.silencio,
    );

    unawaited(cerrar());
    _portero.conectado(canal);
  }

  /// Sale de las abiertas para que cerrar no la corte antes de que el motivo llegue.
  void _despedir(ConexionDeTramas conexion, MotivoDeRechazo motivo) {
    _abiertas.remove(conexion);
    unawaited(conexion.despedir(motivo.trama, plazo: _tiempos.mensaje));
  }

  /// La única función que cierra, y la llaman todos.
  @override
  Future<void> cerrar() async {
    _codigo = null;
    _contestador?.cerrar();
    for (final ConexionDeTramas conexion in _abiertas.keys.toList()) {
      conexion.cerrar();
    }
    for (final ServerSocket servidor in _servidores) {
      await servidor.close();
    }
  }
}
