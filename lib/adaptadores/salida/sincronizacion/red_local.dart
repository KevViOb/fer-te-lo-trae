import 'dart:io';
import 'dart:typed_data';

import '../../../nucleo/dominio/sincronizacion/direccion_de_equipo.dart';

/// Qué red es la del negocio, y qué queda afuera.
class RedLocal {
  /// [enAndroid] lo fijan las pruebas; si no, es donde está corriendo.
  const RedLocal({bool? enAndroid}) : _enAndroid = enAndroid;

  final bool? _enAndroid;

  /// Dónde se oyen las preguntas.
  InternetAddress get dondeSePregunta => InternetAddress.anyIPv4;

  /// El socket con que se pregunta o se contesta desde [direccion].
  Future<RawDatagramSocket> abrirBusqueda(InternetAddress direccion, int puerto) =>
      RawDatagramSocket.bind(direccion, puerto, reuseAddress: false);

  /// Las de este equipo en una red donde puede haber otro.
  Future<List<InternetAddress>> direcciones() async => enOrden(<(String, InternetAddress)>[
        for (final NetworkInterface interfaz
            in await NetworkInterface.list(type: InternetAddressType.IPv4))
          for (final InternetAddress direccion in interfaz.addresses) (interfaz.name, direccion),
      ]);

  /// [encontradas], con el nombre de su interfaz.
  List<InternetAddress> enOrden(List<(String, InternetAddress)> encontradas) {
    final List<(String, InternetAddress)> sirven = encontradas
        .where(((String, InternetAddress) e) => _esDelNegocio(e.$1) && admite(e.$2))
        .toList();
    return <InternetAddress>[
      for (final (String nombre, InternetAddress direccion) in sirven)
        if (!_virtual.hasMatch(nombre)) direccion,
      for (final (String nombre, InternetAddress direccion) in sirven)
        if (_virtual.hasMatch(nombre)) direccion,
    ];
  }

  static final RegExp _virtual =
      RegExp(r'vmware|virtualbox|vethernet|hyper-v|wsl|docker', caseSensitive: false);

  /// Si esa interfaz puede ser la red del negocio.
  bool _esDelNegocio(String interfaz) => (_enAndroid ?? Platform.isAndroid)
      ? _sirveEnAndroid.hasMatch(interfaz)
      : !_noSirveEnWindows.hasMatch(interfaz);

  /// Es la lista de las que sí, porque cada fabricante les pone un nombre distinto a las de la
  /// línea.
  static final RegExp _sirveEnAndroid = RegExp(
      r'^((ap_br_)?(wlan|swlan|ap|softap|eth|rndis|usb|ncm|bt-pan)\d*'
      r'|s?wlan\d*[_-][a-z0-9]+|br\d+)$');

  /// En Windows no puede ser la lista de las que sí.
  static final RegExp _noSirveEnWindows = RegExp(
      r'vpn|wireguard|wintun|nordlynx|tailscale|zerotier|hamachi|anyconnect|forticlient|'
      r'\btun|\btap|^wg\d|^ppp|celular|cellular|wwan|broadband|banda ancha|datos m[oó]viles',
      caseSensitive: false);

  /// Si se puede hablar con [direccion].
  bool admite(InternetAddress direccion) =>
      DireccionDeEquipo.deTexto(direccion.address)?.esDeRedPrivada ?? false;

  /// Si [ajena] está en la misma red que alguna de las [propias], que son donde se escucha.
  bool comparteRed(InternetAddress ajena, Iterable<InternetAddress> propias) =>
      propias.any((InternetAddress propia) => _tramoDe(propia) == _tramoDe(ajena));

  static int _tramoDe(InternetAddress direccion) {
    final Uint8List octetos = direccion.rawAddress;
    return (octetos[0] << 16 | octetos[1] << 8 | octetos[2]) >> 2;
  }

  /// A dónde se manda la pregunta que sale por [propia].
  List<InternetAddress> destinosDesde(InternetAddress propia) {
    final String red = propia.address.substring(0, propia.address.lastIndexOf('.'));
    return <InternetAddress>[
      InternetAddress('255.255.255.255'),
      InternetAddress('$red.255'),
    ];
  }
}

/// Cuánto se espera cada cosa.
class TiemposDeRed {
  const TiemposDeRed({
    this.busqueda = const Duration(seconds: 15),
    this.entrePreguntas = const Duration(seconds: 1),
    this.respiro = const Duration(milliseconds: 700),
    this.conexion = const Duration(seconds: 5),
    this.mensaje = const Duration(seconds: 5),
    this.prueba = const Duration(seconds: 10),
    this.latido = const Duration(seconds: 3),
    this.silencio = const Duration(seconds: 10),
  });

  /// Lo que se busca antes de ofrecer el plan B.
  final Duration busqueda;

  final Duration entrePreguntas;

  /// Cuánto más se espera a que conteste otro cuando el primero no reconoció el código.
  final Duration respiro;

  /// Lo que tarda el otro equipo en aceptar la conexión.
  final Duration conexion;

  /// Lo que tarda un mensaje que el otro manda enseguida.
  final Duration mensaje;

  /// Lo que tarda una prueba.
  final Duration prueba;

  final Duration latido;

  /// Sin recibir nada durante este tiempo, el otro ya no está.
  final Duration silencio;
}
