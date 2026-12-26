import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show DebugPrintCallback;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/entrada/pantalla_de_sincronizacion.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/red_local.dart';
import 'package:fertelotrae/adaptadores/salida/sistema/pantalla_encendida.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/conectar_con_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/esperar_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/presentar_equipos.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/sincronizar_datos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transporte_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/dispositivo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/avisos_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/direccion_de_equipo.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/equipo_presentado.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cobro.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/codigo_de_emparejamiento.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/emparejamiento_de_prueba.dart';
import '../aplicacion/equipo_de_prueba.dart';
import '../aplicacion/sincronizacion/equipos_que_sincronizan.dart' show Lado, arrancar;
import '../dominio/sincronizacion/registros_de_prueba.dart';

const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'Rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'Gabriela', rol: Rol.colaboradora);
const Sesion _soporte = Sesion(idUsuario: 'id-soporte', nombre: 'Soporte', rol: Rol.soporte);

const String _letraDeLaAplicacion = 'Noto Sans';
const String _ayuda = 'Si el otro equipo es la computadora y Windows preguntó si permite '
    'la aplicación en la red, tiene que permitirla.';
const String _sinVentas = 'Todavía no se pasó';
const String _conGabriela = 'Sincronizando con Celular de Gabriela, donde está Gabriela.';

/// Un transporte que puede demorar en decir si hay red, y que busca los quince segundos de verdad.
class _Transporte extends TransporteDePrueba {
  Completer<void>? demoraDeRed;
  bool buscaComoElDeVerdad = false;
  List<String>? misDirecciones;

  @override
  List<String> get direcciones => misDirecciones ?? super.direcciones;
  final List<DireccionDeEquipo?> direccionesPedidas = <DireccionDeEquipo?>[];

  @override
  Future<bool> hayRed() async {
    await demoraDeRed?.future;
    return super.hayRed();
  }

  @override
  ConexionEnCurso conectar({
    required CodigoDeEmparejamiento codigo,
    DireccionDeEquipo? direccion,
  }) {
    direccionesPedidas.add(direccion);
    final ConexionEnCurso enCurso = super.conectar(codigo: codigo, direccion: direccion);
    if (buscaComoElDeVerdad && direccion == null) {
      Timer(const TiemposDeRed().busqueda, () => fallo(const NadieContesto()));
    }
    return enCurso;
  }
}

/// Una sincronización que avanza y termina cuando la prueba lo dice.
class _Sincronizacion implements SincronizacionEnCurso {
  final Completer<ResultadoDeSincronizacion> fin = Completer<ResultadoDeSincronizacion>();
  final StreamController<AvanceDeSincronizacion> cambios =
      StreamController<AvanceDeSincronizacion>.broadcast();
  AvanceDeSincronizacion ahora = const AvanceDeSincronizacion(PasoDeSincronizacion.hora);
  bool guardando = false;
  int canceladas = 0;

  void pasa(PasoDeSincronizacion paso, {int hecho = 0, int total = 0}) {
    ahora = AvanceDeSincronizacion(paso, hecho: hecho, total: total);
    cambios.add(ahora);
  }

  @override
  Future<ResultadoDeSincronizacion> get resultado => fin.future;

  @override
  AvanceDeSincronizacion get avanceActual => ahora;

  @override
  Stream<AvanceDeSincronizacion> get avance => cambios.stream;

  @override
  bool get sePuedeCancelar => !guardando && !fin.isCompleted;

  @override
  Future<void> cancelar() async {
    if (!sePuedeCancelar) {
      return;
    }
    canceladas++;
    fin.complete(const SincronizacionCancelada());
  }
}

typedef _Pedido = ({String idUsuario, bool empiezo, CanalSeguro canal, EquipoPresentado otro});

class _SincronizarFalso implements SincronizarDatos {
  final List<_Pedido> pedidos = <_Pedido>[];
  late PedirAprobacion aprobar;
  _Sincronizacion enCurso = _Sincronizacion();
  Object? falla;

  @override
  SincronizacionEnCurso ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
    required CanalSeguro canal,
    required EquipoPresentado otro,
    required bool empiezo,
    required PedirAprobacion aprobar,
  }) {
    this.aprobar = aprobar;
    permiso.exigirPara(Accion.sincronizarDispositivos, idUsuario);
    final Object? error = falla;
    if (error != null) {
      throw error;
    }
    pedidos.add((idUsuario: idUsuario, empiezo: empiezo, canal: canal, otro: otro));
    return enCurso = _Sincronizacion();
  }
}

/// Una pantalla armada, con sus puertos a la vista.
class _Montaje {
  _Montaje({this.sesion = _rafael, EquipoDelNegocio? equipo = EquipoDelNegocio.computadora})
      : dispositivos = DispositivoEnMemoria(equipo == null
            ? null
            : Dispositivo.recienInstalado(id: 'instalacion-propia', equipo: equipo));

  final Sesion sesion;
  final RepositorioUsuariosEnMemoria usuarios = RepositorioUsuariosEnMemoria(<Usuario>[
    Usuario(
      id: 'id-rafael',
      nombre: 'Rafael',
      rol: Rol.propietario,
      credencial: Credencial(
        parametros: PoliticaContrasena.vigentes,
        sal: const <int>[1],

        hash: <int>[
          ...contrasenaDeRafael.codeUnits,
          1,
          PoliticaContrasena.vigentes.iteraciones % 251,
        ],
      ),
    ),
  ]);
  final DispositivoEnMemoria dispositivos;
  final _Transporte transporte = _Transporte();
  final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
  final RelojFijo reloj = RelojFijo(momentoDePrueba);
  int armadas = 0;
  final _SincronizarFalso falso = _SincronizarFalso();

  /// Si se pone, se usa en lugar del falso.
  SincronizarDatos? sincronizarDeVerdad;

  /// Lo que se le fue pidiendo al sistema sobre la pantalla, en orden.
  final List<bool> encendida = <bool>[];
  bool sistemaQueFalla = false;

  Future<void> mantener(bool valor) async {
    encendida.add(valor);
    if (sistemaQueFalla) {
      throw PlatformException(code: 'sin-ventana');
    }
  }
  int _azar = 0;

  PresentarEquipos get _presentar => PresentarEquipos(
        dispositivos: dispositivos,
        bitacora: bitacora,
        reloj: reloj,
        identificadores: GeneradorEnSecuencia(),
        versionDeLaBase: 15,
      );

  CasosDeSincronizacion armar() {
    armadas++;
    return (
      esperar: EsperarEquipo(
        transporte: transporte,
        presentar: _presentar,
        reloj: reloj,
        generarAzar: (int bytes) => List<int>.filled(bytes, ++_azar),
      ),
      conectar: ConectarConEquipo(transporte: transporte, presentar: _presentar),
      sincronizar: sincronizarDeVerdad ?? falso,
    );
  }

  Widget pantalla() => PantallaDeSincronizacion(
        sesion: sesion,
        controlDeAcceso: ControlDeAcceso(
          repositorioUsuarios: usuarios,
          segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.negado),
          bitacora: bitacora,
          reloj: reloj,
          identificadores: GeneradorEnSecuencia(),
          autenticacion: Autenticacion(DerivadorFalso()),
        ),
        armar: armar,
        mantenerEncendida: mantener,
      );

  /// Se entra desde otra pantalla, para que «atrás» tenga a dónde volver.
  Future<void> montar(WidgetTester t, {TextScaler? letra}) async {
    await t.pumpWidget(MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1F3A5F)),
        fontFamily: _letraDeLaAplicacion,
        useMaterial3: true,
      ),
      builder: letra == null
          ? null
          : (BuildContext context, Widget? hijo) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: letra),
                child: hijo!,
              ),
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => pantalla())),
            child: const Text('entrar'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('entrar'));
    await t.pumpAndSettle();
  }
}

Future<void> _tocar(WidgetTester t, String texto) async {
  final Finder donde = find.text(texto);
  expect(donde, findsOneWidget, reason: 'No está «$texto»');
  await t.ensureVisible(donde);
  await t.pump();
  await t.tap(donde);
  await t.pump();
  await t.pump();
}

/// Deja pasar lo que esté en cola sin usar pumpAndSettle.
Future<void> _asentar(WidgetTester t) async {
  for (int i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// La transición de salida dura más que [_asentar], y recién al terminarla se destruye la pantalla.
Future<void> _salio(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(seconds: 1));
  await _asentar(t);
}

Future<void> _atras(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await _salio(t);
}

/// Pasa por los estados intermedios, como el sistema.
Future<void> _vida(WidgetTester t, AppLifecycleState estado) async {
  const List<AppLifecycleState> orden = <AppLifecycleState>[
    AppLifecycleState.resumed,
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  int actual = orden.indexOf(t.binding.lifecycleState ?? AppLifecycleState.resumed);
  final int destino = orden.indexOf(estado);
  while (actual != destino) {
    actual += destino > actual ? 1 : -1;
    t.binding.handleAppLifecycleStateChanged(orden[actual]);
  }
  await _asentar(t);
}

Future<void> _escribirCodigo(WidgetTester t, [String codigo = '1111-1111']) async {
  await t.enterText(find.byKey(const Key('codigo')), codigo);
}

Future<void> _mostrarCodigo(WidgetTester t) async {
  await _tocar(t, 'Mostrar un código');
  await _asentar(t);
}

Future<void> _irAEscribir(WidgetTester t) async {
  await _tocar(t, 'Escribir un código');
  await _asentar(t);
}

Future<void> _conectar(WidgetTester t) async {
  await _tocar(t, 'Conectar');
  await _asentar(t);
}

/// El código que la pantalla está mostrando, tal como está escrito en ella.
String _codigoEnPantalla(WidgetTester t) =>
    t.widget<Text>(find.byKey(const Key('codigo-mostrado'))).data!;

Uint8List _presentacion({
  String id = 'instalacion-ajena',
  String equipo = 'Celular de Gabriela',
  int desde = 5000,
  int hasta = 7999,
  int version = 15,
  String persona = 'Gabriela',
}) =>
    Uint8List.fromList(utf8.encode(jsonEncode(<String, Object>{
      'id': id,
      'equipo': equipo,
      'desde': desde,
      'hasta': hasta,
      'version': version,
      'persona': persona,
    })));

/// Hace de «el otro equipo» cuando el de la pantalla es el que escribe el código.
Future<CanalEnMemoria> _otroQueEspera(_Montaje m, Uint8List suya, {bool acepta = true}) async {
  final (CanalEnMemoria mio, CanalEnMemoria suyo) = CanalEnMemoria.par();
  unawaited(() async {
    await suyo.recibir();
    await suyo.enviar(suya);
    await suyo.enviar(Uint8List.fromList(<int>[acepta ? 1 : 0]));
  }());
  m.transporte.llego(mio);
  return mio;
}

/// Hace de «el otro equipo» cuando el de la pantalla muestra el código.
Future<CanalEnMemoria> _otroQueSeConecta(_Montaje m, Uint8List suya) async {
  final (CanalEnMemoria suyo, CanalEnMemoria mio) = CanalEnMemoria.par();
  expect(m.transporte.portero!.codigoAcertado(), isTrue);
  m.transporte.portero!.conectado(mio);
  unawaited(() async {
    await suyo.enviar(suya);
    await suyo.enviar(Uint8List.fromList(<int>[1]));
  }());
  return mio;
}

/// Una escala no lineal como la de Android 14 al 200 %.
class _EscalaDeAndroid14 extends TextScaler {
  const _EscalaDeAndroid14();

  static const List<(double, double)> _tabla = <(double, double)>[
    (0, 0), (8, 16), (12, 24), (14, 28), (18, 36), (24, 40), (30, 44), (100, 100),
  ];

  @override
  double scale(double fontSize) {
    for (int i = 1; i < _tabla.length; i++) {
      final (double sp, double dp) = _tabla[i];
      if (fontSize <= sp) {
        final (double antes, double dpAntes) = _tabla[i - 1];
        return dpAntes + (fontSize - antes) * (dp - dpAntes) / (sp - antes);
      }
    }
    return fontSize;
  }

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => 2;
}

void main() {
  setUpAll(() => (FontLoader(_letraDeLaAplicacion)
        ..addFont(rootBundle.load('assets/tipografias/NotoSans-Regular.ttf'))
        ..addFont(rootBundle.load('assets/tipografias/NotoSans-Bold.ttf')))
      .load());

  group('la puerta', () {
    testWidgets('ofrece las dos opciones y no arma nada de red hasta que se elige',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);

      expect(find.text('Mostrar un código'), findsOneWidget);
      expect(find.text('Escribir un código'), findsOneWidget);
      expect(m.armadas, 0);
      expect(m.transporte.vecesQueSeLlamo, 0);
    });

    testWidgets('la colaboradora también puede', (WidgetTester t) async {
      final _Montaje m = _Montaje(sesion: _gabriela);
      await m.montar(t);
      await _mostrarCodigo(t);

      expect(m.transporte.escuchando, isTrue);
      expect(find.byKey(const Key('codigo-mostrado')), findsOneWidget);
    });

    testWidgets('soporte no puede, y no se abre nada', (WidgetTester t) async {
      final _Montaje m = _Montaje(sesion: _soporte);
      await m.montar(t);
      await _mostrarCodigo(t);

      expect(find.text('Su rol no permite esta operación'), findsOneWidget);
      expect(m.transporte.vecesQueSeLlamo, 0);
      await _irAEscribir(t);
      expect(find.byKey(const Key('codigo')), findsNothing);
    });
  });

  group('mostrar el código', () {
    testWidgets('el código, lo que le queda y la dirección', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);

      expect(_codigoEnPantalla(t), m.transporte.codigo!.presentado);
      expect(find.text('Vence en 5:00'), findsOneWidget);
      expect(find.textContaining('192.168.1.20'), findsOneWidget);

      m.reloj.ahora = momentoDePrueba.add(const Duration(seconds: 61));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Vence en 3:59'), findsOneWidget);
    });

    testWidgets('el código no queda en la bitácora ni se copia', (WidgetTester t) async {
      final List<MethodCall> alPortapapeles = <MethodCall>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform,
          (MethodCall llamada) async {
        if (llamada.method == 'Clipboard.setData') {
          alPortapapeles.add(llamada);
        }
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      final String codigo = _codigoEnPantalla(t);
      await t.longPress(find.byKey(const Key('codigo-mostrado')));
      for (int i = 0; i < 5; i++) {
        m.transporte.portero!.intentoFallido();
      }
      await _asentar(t);

      expect(find.textContaining(codigo), findsNothing);
      expect(m.bitacora.asientos, isNotEmpty);
      expect(m.bitacora.asientos.map((a) => a.detalle).join(), isNot(contains(codigo)));
      expect(alPortapapeles, isEmpty);
    });

    testWidgets('al vencer lo dice y ofrece otro', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      final String primero = _codigoEnPantalla(t);

      await t.pump(const Duration(minutes: 5));
      await _asentar(t);

      expect(find.text('El código venció. Dura cinco minutos: muestre otro.'), findsOneWidget);
      expect(find.byKey(const Key('codigo-mostrado')), findsNothing);
      expect(m.transporte.escuchando, isFalse);

      await _tocar(t, 'Mostrar otro código');
      await _asentar(t);
      expect(_codigoEnPantalla(t), isNot(primero));
      expect(m.transporte.escuchando, isTrue);
    });

    testWidgets('al quemarse lo dice y ofrece otro', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      for (int i = 0; i < 5; i++) {
        m.transporte.portero!.intentoFallido();
      }
      await _asentar(t);

      expect(find.text('El código ya no sirve: se escribió mal cinco veces. Muestre otro.'),
          findsOneWidget);
      expect(find.text('Mostrar otro código'), findsOneWidget);
    });

    testWidgets('sin red lo dice y no muestra ningún código', (WidgetTester t) async {
      final _Montaje m = _Montaje()..transporte.conRed = false;
      await m.montar(t);
      await _mostrarCodigo(t);

      expect(find.textContaining('no está en ninguna red'), findsOneWidget);
      expect(find.byKey(const Key('codigo-mostrado')), findsNothing);
      expect(find.text('Intentar de nuevo'), findsOneWidget);
    });

    testWidgets('si no se puede escuchar, lo dice', (WidgetTester t) async {
      final _Montaje m = _Montaje()..transporte.sinPuerto = true;
      await m.montar(t);
      await _mostrarCodigo(t);

      expect(
          find.text(
              'No se pudo abrir la conexión. Cierre la aplicación, ábrala de nuevo e intente otra vez.'),
          findsOneWidget);
    });

    testWidgets('sin equipo registrado, lo dice', (WidgetTester t) async {
      final _Montaje m = _Montaje(equipo: null);
      await m.montar(t);
      await _mostrarCodigo(t);

      expect(
          find.text(
              'Este equipo todavía no eligió cuál es. Termine la instalación antes de sincronizar.'),
          findsOneWidget);
    });

    testWidgets('si la bitácora falla, lo dice sin detalles', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      m.bitacora.falla = true;
      for (int i = 0; i < 5; i++) {
        m.transporte.portero!.intentoFallido();
      }
      await _asentar(t);

      expect(find.text('No se pudo sincronizar. Intente de nuevo.'), findsOneWidget);
      expect(find.textContaining('bitácora'), findsNothing);
    });

    testWidgets('al conectarse sigue sola a pasar los datos, sin empezar ella',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      final CanalEnMemoria canal = await _otroQueSeConecta(m, _presentacion());
      await _asentar(t);

      expect(find.text(_conGabriela), findsOneWidget);
      expect(find.textContaining(_sinVentas), findsNothing);
      expect(find.byKey(const Key('codigo-mostrado')), findsNothing);
      expect(canal.estaCerrado, isFalse);
      final _Pedido pedido = m.falso.pedidos.single;
      expect(pedido.empiezo, isFalse);
      expect(pedido.idUsuario, _rafael.idUsuario);
      expect(pedido.canal, same(canal));
      expect(pedido.otro.equipo, 'Celular de Gabriela');
    });
  });

  group('escribir el código', () {
    testWidgets('sin red lo dice antes de pedir el código', (WidgetTester t) async {
      final _Montaje m = _Montaje()..transporte.conRed = false;
      await m.montar(t);
      await _irAEscribir(t);

      expect(find.textContaining('no está en ninguna red'), findsOneWidget);
      expect(find.byKey(const Key('codigo')), findsNothing);

      m.transporte.conRed = true;
      await _tocar(t, 'Revisar de nuevo');
      await _asentar(t);
      expect(find.byKey(const Key('codigo')), findsOneWidget);
    });

    testWidgets('busca sola, sin pedir la dirección', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      expect(find.byKey(const Key('direccion')), findsNothing);

      await _escribirCodigo(t, 'abcd efgh');
      await _conectar(t);

      expect(m.transporte.direccionesPedidas, <DireccionDeEquipo?>[null]);
      expect(m.transporte.codigo!.paraDerivar, 'ABCDEFGH');
      expect(find.text('Buscando el otro equipo…'), findsOneWidget);
    });

    testWidgets('el campo de la dirección aparece a los quince segundos y no antes',
        (WidgetTester t) async {
      final _Montaje m = _Montaje()..transporte.buscaComoElDeVerdad = true;
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _tocar(t, 'Conectar');

      await t.pump(const Duration(seconds: 14));
      expect(find.byKey(const Key('direccion')), findsNothing);
      await t.pump(const Duration(seconds: 1));
      await _asentar(t);

      expect(find.byKey(const Key('direccion')), findsOneWidget);
      expect(find.text('No se encontró el otro equipo. Revise la Wi-Fi o escriba su dirección.'),
          findsOneWidget);
      expect(find.textContaining('Windows'), findsOneWidget);
      expect(t.widget<TextField>(find.byKey(const Key('codigo'))).controller!.text, '1111-1111');

      await t.enterText(find.byKey(const Key('direccion')), ' 192.168.1.20 ');
      await _conectar(t);
      expect(m.transporte.direccionesPedidas.last.toString(), '192.168.1.20');

      m.transporte.fallo(const NadieContesto());
      await _asentar(t);
      expect(find.text('En esa dirección no contestó nadie. Revísela, y revise la Wi-Fi.'),
          findsOneWidget);
    });

    testWidgets('con el campo de la dirección vacío vuelve a buscar sola', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      m.transporte.fallo(const NadieContesto());
      await _asentar(t);
      await _conectar(t);

      expect(m.transporte.direccionesPedidas, <DireccionDeEquipo?>[null, null]);
    });

    testWidgets('un código mal escrito no sale a buscar', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t, '123');
      await _conectar(t);

      expect(find.text('El código tiene ocho letras y números. Revíselo.'), findsOneWidget);
      expect(m.transporte.direccionesPedidas, isEmpty);
    });

    testWidgets('una dirección mal escrita no sale a buscar', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      m.transporte.fallo(const NadieContesto());
      await _asentar(t);
      await t.enterText(find.byKey(const Key('direccion')), 'la computadora');
      await _conectar(t);

      expect(
          find.text('Eso no es una dirección. Cópiela como la muestra el otro equipo, '
              'por ejemplo 192.168.1.20.'),
          findsOneWidget);
      expect(m.transporte.direccionesPedidas, hasLength(1));
    });

    final Map<FalloDeConexion, String> fallos = <FalloDeConexion, String>{
      const DireccionFueraDeLaRed():
          'Esa dirección no es de su red. Escriba la que muestra el otro equipo.',
      const CodigoNoReconocido(quemado: false):
          'El código no coincide o ya no sirve. Revíselo, o pida uno nuevo en el otro equipo.',
      const CodigoNoReconocido(quemado: true):
          'Ese código ya no sirve: se acabaron los intentos. Pida uno nuevo en el otro equipo.',
      const OtroSeAdelanto():
          'El otro equipo está ocupado con otro. Espere un momento y pida un código nuevo.',
      const OtraFormaDeSaludar(hayQueActualizarEste: true):
          'La aplicación de este equipo es más vieja. Actualícela y vuelva a intentarlo.',
      const OtraFormaDeSaludar(hayQueActualizarEste: false):
          'La aplicación del otro equipo es más vieja. Actualícela allá y vuelva a intentarlo.',
      const SeCortoAntesDeConectar():
          'Se cortó la conexión. Revise la Wi-Fi de los dos y pida un código nuevo.',
      const ConexionCancelada(): 'Se canceló. No quedó nada conectado.',
    };
    for (final MapEntry<FalloDeConexion, String> caso in fallos.entries) {
      testWidgets('el fallo ${caso.key.runtimeType} dice «${caso.value}»', (WidgetTester t) async {
        final _Montaje m = _Montaje();
        await m.montar(t);
        await _irAEscribir(t);
        await _escribirCodigo(t);
        await _conectar(t);
        m.transporte.fallo(caso.key);
        await _asentar(t);

        expect(find.text(caso.value), findsOneWidget);
        expect(find.text('Buscando el otro equipo…'), findsNothing);
        final bool quemado = caso.key is CodigoNoReconocido &&
            (caso.key as CodigoNoReconocido).quemado;
        expect(find.textContaining('1111-1111'), quemado ? findsNothing : findsOneWidget,
            reason: 'El código solo está en su campo, no en el mensaje.');
      });
    }

    testWidgets('quemado: el campo del código se vacía', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      m.transporte.fallo(const CodigoNoReconocido(quemado: true));
      await _asentar(t);

      expect(t.widget<TextField>(find.byKey(const Key('codigo'))).controller!.text, isEmpty);
    });

    testWidgets('el que escribe también sigue solo, y empieza él', (WidgetTester t) async {
      final _Montaje m = _Montaje(equipo: EquipoDelNegocio.celularGabriela, sesion: _gabriela);
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      final CanalEnMemoria canal = await _otroQueEspera(
          m, _presentacion(equipo: 'Computadora', desde: 8000, hasta: 9999, persona: 'Rafael'));
      await _asentar(t);

      expect(find.text('Sincronizando con Computadora, donde está Rafael.'), findsOneWidget);
      expect(m.falso.pedidos.single.empiezo, isTrue);
      expect(m.falso.pedidos.single.idUsuario, _gabriela.idUsuario);
      expect(canal.estaCerrado, isFalse);
    });

    const String con = 'No se conectó con Celular de Gabriela, donde está Gabriela.';
    final Map<String, (Uint8List, bool, String)> motivos = <String, (Uint8List, bool, String)>{
      'es este mismo equipo': (
        _presentacion(id: 'instalacion-propia'),
        true,
        'Los dos figuran como el mismo equipo. Avise antes de seguir.'
      ),
      'mismo bloque': (
        _presentacion(desde: 8000, hasta: 9999),
        true,
        'Los dos usan los mismos números de factura. No use este equipo para vender y avise.'
      ),
      'este es más viejo': (
        _presentacion(version: 16),
        true,
        'La aplicación de este equipo es más vieja. Actualícela y vuelva a intentarlo.'
      ),
      'el otro es más viejo': (
        _presentacion(version: 14),
        true,
        'La aplicación del otro equipo es más vieja. Actualícela allá y vuelva a intentarlo.'
      ),
      'el otro no aceptó': (
        _presentacion(),
        false,
        'El otro equipo no aceptó. Mire el mensaje que muestra.'
      ),
    };
    for (final MapEntry<String, (Uint8List, bool, String)> caso in motivos.entries) {
      testWidgets('pareja rechazada: ${caso.key}', (WidgetTester t) async {
        final (Uint8List suya, bool acepta, String porQue) = caso.value;
        final _Montaje m = _Montaje();
        await m.montar(t);
        await _irAEscribir(t);
        await _escribirCodigo(t);
        await _conectar(t);
        final CanalEnMemoria canal = await _otroQueEspera(m, suya, acepta: acepta);
        await _asentar(t);

        expect(find.text('$con $porQue'), findsOneWidget);
        expect(m.falso.pedidos, isEmpty);
        expect(canal.estaCerrado, isTrue);
      });
    }

    testWidgets('si se corta presentándose, lo dice', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      final (CanalEnMemoria mio, _) = CanalEnMemoria.par();
      await mio.cerrar();
      m.transporte.llego(mio);
      await _asentar(t);

      expect(find.text('Se cortó la conexión. Revise la Wi-Fi de los dos y pida un código nuevo.'),
          findsOneWidget);
    });

    testWidgets('el que espera dice lo suyo al cortarse', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      final (_, CanalEnMemoria mio) = CanalEnMemoria.par();
      await mio.cerrar();
      expect(m.transporte.portero!.codigoAcertado(), isTrue);
      m.transporte.portero!.conectado(mio);
      await _asentar(t);

      expect(
          find.text('Se cortó la conexión. Revise la Wi-Fi de los dos y muestre un código nuevo.'),
          findsOneWidget);
    });
  });

  group('cerrar', () {
    testWidgets('volver atrás mientras se espera cierra el puerto', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      await _atras(t);

      expect(find.text('entrar'), findsOneWidget);
      expect(m.transporte.escuchando, isFalse);
    });

    testWidgets('volver atrás a mitad de una búsqueda la corta', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      await _atras(t);

      expect(m.transporte.cancelaciones, greaterThan(0));
    });

    testWidgets('volver atrás mientras se pasan los datos cierra el canal', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      final CanalEnMemoria canal = await _otroQueSeConecta(m, _presentacion());
      await _asentar(t);
      await _atras(t);

      expect(canal.estaCerrado, isTrue);
    });

    for (final AppLifecycleState estado in <AppLifecycleState>[
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      testWidgets('pasar a segundo plano ($estado) mientras se espera cierra el puerto',
          (WidgetTester t) async {
        final _Montaje m = _Montaje();
        await m.montar(t);
        await _mostrarCodigo(t);
        await _vida(t, estado);

        expect(m.transporte.escuchando, isFalse);

        await _vida(t, AppLifecycleState.resumed);
        expect(find.byKey(const Key('codigo-mostrado')), findsNothing);
        expect(find.text('Se cerró porque salió de la aplicación. Empiece de nuevo.'),
            findsOneWidget);
        expect(find.text('Mostrar un código'), findsOneWidget);
      });
    }

    testWidgets('pasar a segundo plano a mitad de una búsqueda la corta', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      await _vida(t, AppLifecycleState.paused);

      expect(m.transporte.cancelaciones, greaterThan(0));
      await _vida(t, AppLifecycleState.resumed);
      expect(find.text('Mostrar un código'), findsOneWidget);
    });

    testWidgets('pasar a segundo plano mientras se pasan los datos cierra el canal', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      final CanalEnMemoria canal = await _otroQueSeConecta(m, _presentacion());
      await _asentar(t);
      await _vida(t, AppLifecycleState.paused);

      expect(canal.estaCerrado, isTrue);
      await _vida(t, AppLifecycleState.resumed);
    });

    testWidgets('perder el foco (otra ventana, en Windows) no cierra nada',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      await _vida(t, AppLifecycleState.inactive);

      expect(m.transporte.escuchando, isTrue);
      expect(find.byKey(const Key('codigo-mostrado')), findsOneWidget);
      await _vida(t, AppLifecycleState.resumed);
    });

    testWidgets('sin nada abierto, ir a segundo plano no borra lo escrito',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _vida(t, AppLifecycleState.paused);
      await _vida(t, AppLifecycleState.resumed);

      expect(t.widget<TextField>(find.byKey(const Key('codigo'))).controller!.text, '1111-1111');
    });

    testWidgets('un resultado que llega después de salir no toca nada', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      await _atras(t);

      expect(m.transporte.cancelaciones, greaterThan(0));
      expect(t.takeException(), isNull);
    });

    testWidgets('salir antes de saber si hay red no toca una pantalla que ya no está',
        (WidgetTester t) async {
      final _Montaje m = _Montaje()..transporte.demoraDeRed = Completer<void>();
      await m.montar(t);
      await _irAEscribir(t);
      await _atras(t);
      m.transporte.demoraDeRed!.complete();
      await _asentar(t);

      expect(t.takeException(), isNull);
    });

    testWidgets('ir a segundo plano antes de saber si hay red no abre el formulario',
        (WidgetTester t) async {
      final _Montaje m = _Montaje()..transporte.demoraDeRed = Completer<void>();
      await m.montar(t);
      await _irAEscribir(t);
      await _vida(t, AppLifecycleState.paused);
      m.transporte.demoraDeRed!.complete();
      await _asentar(t);
      await _vida(t, AppLifecycleState.resumed);

      expect(find.byKey(const Key('codigo')), findsNothing);
    });

    testWidgets('salir mientras se abre el puerto lo cierra igual', (WidgetTester t) async {
      final _Montaje m = _Montaje()..transporte.demora = Completer<void>();
      await m.montar(t);
      await _mostrarCodigo(t);
      await _atras(t);
      m.transporte.demora!.complete();
      await _asentar(t);

      expect(m.transporte.escuchando, isFalse);
      expect(t.takeException(), isNull);
    });
  });

  group('se puede seguir', () {
    testWidgets('después de un error al mostrar, se muestra otro', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      m.bitacora.falla = true;
      for (int i = 0; i < 5; i++) {
        m.transporte.portero!.intentoFallido();
      }
      await _asentar(t);
      m.bitacora.falla = false;
      await _tocar(t, 'Mostrar otro código');
      await _asentar(t);

      expect(find.byKey(const Key('codigo-mostrado')), findsOneWidget);
      expect(m.transporte.escuchando, isTrue);
    });

    testWidgets('después de un error al conectar, se conecta otra vez', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      final Dispositivo? propio = m.dispositivos.actual;
      m.dispositivos.actual = null;
      await _conectar(t);
      expect(find.textContaining('todavía no eligió cuál es'), findsOneWidget);

      m.dispositivos.actual = propio;
      await _conectar(t);
      expect(m.transporte.direccionesPedidas, hasLength(1));
    });

    testWidgets('después de un resultado, el que mostraba vuelve a mostrar',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      final String primero = _codigoEnPantalla(t);
      await _otroQueSeConecta(m, _presentacion());
      await _asentar(t);
      m.falso.enCurso.fin.complete(const SeCortoLaSincronizacion());
      await _asentar(t);

      await _tocar(t, 'Volver a sincronizar');
      await _mostrarCodigo(t);
      expect(_codigoEnPantalla(t), isNot(primero));
      expect(m.transporte.escuchando, isTrue);
    });

    testWidgets('después de un resultado, el que escribió vuelve a escribir',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      await _otroQueEspera(m, _presentacion());
      await _asentar(t);
      m.falso.enCurso.fin.complete(const SeCortoLaSincronizacion());
      await _asentar(t);

      await _tocar(t, 'Volver a sincronizar');
      await _irAEscribir(t);
      expect(t.widget<TextField>(find.byKey(const Key('codigo'))).controller!.text, isEmpty);
      await _escribirCodigo(t);
      await _conectar(t);
      expect(m.transporte.direccionesPedidas, hasLength(2));
    });
  });

  group('cancelar la búsqueda', () {
    testWidgets('corta y vuelve al formulario como estaba', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      expect(find.text('Cancelar'), findsNothing);
      await _conectar(t);
      m.transporte.fallo(const NadieContesto());
      await _asentar(t);
      await t.enterText(find.byKey(const Key('direccion')), '192.168.1.30');
      await _conectar(t);

      final int antes = m.transporte.cancelaciones;
      await _tocar(t, 'Cancelar');
      await _asentar(t);

      expect(m.transporte.cancelaciones, greaterThan(antes));
      expect(find.text('Buscando el otro equipo…'), findsNothing);
      expect(find.textContaining('Se canceló'), findsNothing);
      final TextField codigo = t.widget<TextField>(find.byKey(const Key('codigo')));
      final TextField direccion = t.widget<TextField>(find.byKey(const Key('direccion')));
      expect(codigo.controller!.text, '1111-1111');
      expect(codigo.enabled, isTrue);
      expect(direccion.controller!.text, '192.168.1.30');

      await _conectar(t);
      expect(m.transporte.direccionesPedidas, hasLength(3));
    });
  });

  group('detalles', () {
    testWidgets('al quemarse, el que escribe conserva la dirección y el plan B',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      m.transporte.fallo(const NadieContesto());
      await _asentar(t);
      await t.enterText(find.byKey(const Key('direccion')), '192.168.1.30');
      await _conectar(t);
      m.transporte.fallo(const CodigoNoReconocido(quemado: true));
      await _asentar(t);

      expect(t.widget<TextField>(find.byKey(const Key('direccion'))).controller!.text,
          '192.168.1.30');
    });

    testWidgets('al empezar de nuevo, el código y la dirección están vacíos',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      m.transporte.fallo(const NadieContesto());
      await _asentar(t);
      await t.enterText(find.byKey(const Key('direccion')), '192.168.1.30');
      await _conectar(t);
      await _vida(t, AppLifecycleState.paused);
      await _vida(t, AppLifecycleState.resumed);
      await _irAEscribir(t);

      expect(t.widget<TextField>(find.byKey(const Key('codigo'))).controller!.text, isEmpty);
      expect(find.byKey(const Key('direccion')), findsNothing);
      await _escribirCodigo(t);
      await _conectar(t);
      m.transporte.fallo(const NadieContesto());
      await _asentar(t);
      expect(t.widget<TextField>(find.byKey(const Key('direccion'))).controller!.text, isEmpty);
    });

    testWidgets('cuando el sistema suelta la aplicación (detached), se cierra',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);

      (t.state(find.byType(PantallaDeSincronizacion)) as WidgetsBindingObserver)
          .didChangeAppLifecycleState(AppLifecycleState.detached);
      await _asentar(t);

      expect(m.transporte.escuchando, isFalse);
    });

    testWidgets('el teclado no sugiere ni aprende el código', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      final TextField codigo = t.widget<TextField>(find.byKey(const Key('codigo')));

      expect(codigo.autocorrect, isFalse);
      expect(codigo.enableSuggestions, isFalse);
      expect(codigo.enableIMEPersonalizedLearning, isFalse);
      expect(codigo.autofillHints, isNull);
    });

    testWidgets('mientras busca, el código y la dirección no se editan', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      expect(t.widget<TextField>(find.byKey(const Key('codigo'))).enabled, isFalse);
      m.transporte.fallo(const NadieContesto());
      await _asentar(t);
      await _conectar(t);

      expect(t.widget<TextField>(find.byKey(const Key('direccion'))).enabled, isFalse);
    });

    testWidgets('al reintentar se borra el mensaje anterior', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      m.transporte.fallo(const NadieContesto());
      await _asentar(t);
      await _conectar(t);

      expect(find.textContaining('No se encontró'), findsNothing);
      expect(find.textContaining('Windows'), findsNothing);
    });

    testWidgets('«Enter» conecta, desde el código y desde la dirección', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await _asentar(t);
      expect(m.transporte.direccionesPedidas, hasLength(1));

      m.transporte.fallo(const NadieContesto());
      await _asentar(t);
      await t.enterText(find.byKey(const Key('direccion')), '192.168.1.30');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await _asentar(t);
      expect(m.transporte.direccionesPedidas.last.toString(), '192.168.1.30');
    });

    testWidgets('al quemarse no queda código, plazo ni dirección', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      for (int i = 0; i < 5; i++) {
        m.transporte.portero!.intentoFallido();
      }
      await _asentar(t);

      expect(find.byKey(const Key('codigo-mostrado')), findsNothing);
      expect(find.textContaining('Vence en'), findsNothing);
      expect(find.textContaining('192.168.1.20'), findsNothing);
      expect(find.text('Mostrar otro código'), findsOneWidget);
    });

    testWidgets('después de probar con la dirección, la ayuda de Windows sigue',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      m.transporte.fallo(const NadieContesto());
      await _asentar(t);
      await t.enterText(find.byKey(const Key('direccion')), '192.168.1.30');
      await _conectar(t);
      m.transporte.fallo(const NadieContesto());
      await _asentar(t);

      expect(find.textContaining('En esa dirección'), findsOneWidget);
      expect(find.textContaining('Windows'), findsOneWidget);
    });

    testWidgets('con dos redes muestra también la segunda dirección', (WidgetTester t) async {
      final _Montaje m = _Montaje()
        ..transporte.misDirecciones = <String>['192.168.1.20', '10.0.0.5'];
      await m.montar(t);
      await _mostrarCodigo(t);

      expect(find.text('Si no sirve, pruebe: 10.0.0.5'), findsOneWidget);
    });

    testWidgets('lo que queda se redondea hacia arriba', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      m.reloj.ahora = momentoDePrueba.add(const Duration(milliseconds: 500));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Vence en 5:00'), findsOneWidget);
      m.reloj.ahora = momentoDePrueba.add(const Duration(milliseconds: 1001));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Vence en 4:59'), findsOneWidget);
    });

    final Map<String, Future<void> Function(WidgetTester, _Montaje)> finales =
        <String, Future<void> Function(WidgetTester, _Montaje)>{
      'vencer': (WidgetTester t, _Montaje m) => t.pump(const Duration(minutes: 5)),
      'sincronizar': (WidgetTester t, _Montaje m) async {
        await _otroQueSeConecta(m, _presentacion());
        await _asentar(t);
        m.falso.enCurso.fin.complete(const ElOtroNoGuardo());
      },
    };
    for (final MapEntry<String, Future<void> Function(WidgetTester, _Montaje)> fin
        in finales.entries) {
      testWidgets('al ${fin.key}, el reloj de un segundo se detiene', (WidgetTester t) async {
        final _Montaje m = _Montaje();
        await m.montar(t);
        await _mostrarCodigo(t);
        await fin.value(t, m);
        await _asentar(t);
        await t.pump(const Duration(seconds: 2));

        await t.binding.delayed(const Duration(seconds: 2));

        expect(t.binding.hasScheduledFrame, isFalse);
      });
    }

    testWidgets('lo que termina tarde no vuelve a encender los botones de lo nuevo',
        (WidgetTester t) async {
      final Completer<void> vieja = Completer<void>();
      final _Montaje m = _Montaje()..transporte.demoraDeRed = vieja;
      await m.montar(t);
      await _irAEscribir(t);
      await _vida(t, AppLifecycleState.paused);
      await _vida(t, AppLifecycleState.resumed);
      m.transporte.demoraDeRed = Completer<void>();
      await _irAEscribir(t);
      vieja.complete();
      await _asentar(t);

      expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
      m.transporte.demoraDeRed!.complete();
      await _asentar(t);
    });
  });

  group('la pantalla encendida', () {
    testWidgets('se pide al mostrar el código, una vez', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      expect(m.encendida, isEmpty);
      await _mostrarCodigo(t);
      await t.pump(const Duration(seconds: 3));

      expect(m.encendida, <bool>[true]);
    });

    final Map<String, Future<void> Function(WidgetTester, _Montaje)> salidas =
        <String, Future<void> Function(WidgetTester, _Montaje)>{
      'una pareja rechazada': (WidgetTester t, _Montaje m) =>
          _otroQueSeConecta(m, _presentacion(desde: 8000, hasta: 9999)),
      'vencer': (WidgetTester t, _Montaje m) => t.pump(const Duration(minutes: 5)),
      'quemarse': (WidgetTester t, _Montaje m) async {
        for (int i = 0; i < 5; i++) {
          m.transporte.portero!.intentoFallido();
        }
      },
      'un error': (WidgetTester t, _Montaje m) async {
        m.bitacora.falla = true;
        for (int i = 0; i < 5; i++) {
          m.transporte.portero!.intentoFallido();
        }
      },
      'volver atrás': (WidgetTester t, _Montaje m) => _atras(t),
      'quedar oculta': (WidgetTester t, _Montaje m) => _vida(t, AppLifecycleState.hidden),
      'pasar a segundo plano': (WidgetTester t, _Montaje m) => _vida(t, AppLifecycleState.paused),
    };
    for (final MapEntry<String, Future<void> Function(WidgetTester, _Montaje)> salida
        in salidas.entries) {
      testWidgets('se suelta al ${salida.key}, una sola vez', (WidgetTester t) async {
        final _Montaje m = _Montaje();
        await m.montar(t);
        await _mostrarCodigo(t);
        await salida.value(t, m);
        await _asentar(t);

        expect(m.encendida, <bool>[true, false]);
        await _vida(t, AppLifecycleState.resumed);
      });
    }

    testWidgets('sigue encendida mientras los dos equipos se presentan', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);

      final (_, CanalEnMemoria mio) = CanalEnMemoria.par();
      expect(m.transporte.portero!.codigoAcertado(), isTrue);
      m.transporte.portero!.conectado(mio);
      await t.pump(const Duration(seconds: 1));

      expect(find.text('Conectando…'), findsOneWidget);
      expect(m.encendida, <bool>[true]);
      await _atras(t);
      expect(m.encendida, <bool>[true, false]);
      await t.pump(const Duration(seconds: 15));
    });

    testWidgets('no se pide al escribir el código, y sí al empezar a pasar los datos',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await _conectar(t);
      expect(m.encendida, isEmpty);
      await _otroQueEspera(m, _presentacion());
      await _asentar(t);

      expect(m.encendida, <bool>[true]);
    });

    testWidgets('sin código que mostrar no se pide', (WidgetTester t) async {
      final _Montaje m = _Montaje()..transporte.conRed = false;
      await m.montar(t);
      await _mostrarCodigo(t);

      expect(m.encendida, isEmpty);
    });

    testWidgets('si el sistema falla, se empareja igual y no se dice nada',
        (WidgetTester t) async {
      final _Montaje m = _Montaje()..sistemaQueFalla = true;
      await m.montar(t);
      await _mostrarCodigo(t);
      expect(find.byKey(const Key('codigo-mostrado')), findsOneWidget);
      await _otroQueSeConecta(m, _presentacion());
      await _asentar(t);

      expect(find.text(_conGabriela), findsOneWidget);
      expect(find.textContaining('No se pudo'), findsNothing);
      expect(t.takeException(), isNull);
      expect(m.encendida, <bool>[true]);
    });

    Future<List<String>> pedidosAlSistema(WidgetTester t) async {
      final List<String> pedidos = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(PantallaEncendida.canal,
          (MethodCall llamada) async {
        pedidos.add(llamada.method);
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(PantallaEncendida.canal, null));
      await PantallaEncendida().pedir(true);
      await PantallaEncendida().pedir(false);
      return pedidos;
    }

    testWidgets('en Android se le pide a la ventana', (WidgetTester t) async {
      expect(await pedidosAlSistema(t), <String>['mantener', 'soltar']);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('en Windows no se pide nada', (WidgetTester t) async {
      expect(await pedidosAlSistema(t), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  });

  group('dos toques', () {
    testWidgets('en «Mostrar un código» no abren dos esperas', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await t.tap(find.text('Mostrar un código'));
      await t.tap(find.text('Mostrar un código'));
      await _asentar(t);

      expect(m.transporte.vecesQueSeLlamo, 1);
    });

    testWidgets('mientras se mira la red, otro toque no abre nada más', (WidgetTester t) async {
      final _Montaje m = _Montaje()..transporte.demoraDeRed = Completer<void>();
      await m.montar(t);

      await t.tap(find.text('Escribir un código'));
      await t.tap(find.text('Mostrar un código'));
      await _asentar(t);
      m.transporte.demoraDeRed!.complete();
      await _asentar(t);

      expect(m.transporte.vecesQueSeLlamo, 0);
      expect(find.byKey(const Key('codigo')), findsOneWidget);
    });

    testWidgets('en «Conectar» no abren dos búsquedas', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _irAEscribir(t);
      await _escribirCodigo(t);
      await t.tap(find.text('Conectar'));
      await t.tap(find.text('Conectar'), warnIfMissed: false);
      await _asentar(t);

      expect(m.transporte.direccionesPedidas, hasLength(1));
    });
  });

  group('la ayuda del permiso de Windows', () {
    testWidgets('en la computadora que espera, se ve', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);

      expect(find.textContaining('Windows'), findsOneWidget);
      expect(find.textContaining('Permitir'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('en un teléfono que espera, no', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);

      expect(find.textContaining('Windows'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });

  group('en un teléfono', () {
    const Map<String, TextScaler> letras = <String, TextScaler>{
      'normal': TextScaler.noScaling,
      'al doble': TextScaler.linear(2),
      'al doble como Android 14': _EscalaDeAndroid14(),
    };
    const Size derecho = Size(320, 568);
    const Size apaisado = Size(568, 320);

    void telefono(WidgetTester t, [Size tamano = derecho]) {
      t.view.physicalSize = tamano;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    /// Entero dentro de lo que se ve, sin haber desplazado nada.
    void aLaVista(WidgetTester t, Finder donde) {
      expect(donde, findsOneWidget);
      final Rect caja = t.getRect(donde);
      final double arriba = t.getRect(find.byType(AppBar).last).bottom;
      final Size pantalla = t.view.physicalSize;
      expect(caja.top, greaterThanOrEqualTo(arriba - 0.5), reason: '$donde arriba');
      expect(caja.bottom, lessThanOrEqualTo(pantalla.height - t.view.viewInsets.bottom + 0.5),
          reason: '$donde abajo');
      expect(caja.left, greaterThanOrEqualTo(-0.5), reason: '$donde izquierda');
      expect(caja.right, lessThanOrEqualTo(pantalla.width + 0.5), reason: '$donde derecha');
    }

    Future<void> alcanzable(WidgetTester t, String texto) async {
      await t.ensureVisible(find.text(texto));
      await t.pump();
      expect(find.text(texto).hitTestable(), findsOneWidget, reason: texto);
    }

    final Map<String, (Size, double)> apretadas = <String, (Size, double)>{
      'apaisado': (apaisado, 0),
      'con el teclado abierto': (derecho, 250),
    };
    for (final MapEntry<String, (Size, double)> caso in apretadas.entries) {
      testWidgets('letra al doble, ${caso.key}: al reintentar, la búsqueda y después el mensaje '
          'quedan a la vista', (WidgetTester t) async {
        final (Size tamano, double teclado) = caso.value;
        telefono(t, tamano);
        final _Montaje m = _Montaje();
        await m.montar(t, letra: const TextScaler.linear(2));
        await _irAEscribir(t);
        await _escribirCodigo(t);
        await _conectar(t);
        m.transporte.fallo(const NadieContesto());
        await _asentar(t);
        t.view.viewInsets = FakeViewPadding(bottom: teclado);
        await _asentar(t);

        await _conectar(t);
        aLaVista(t, find.text('Buscando el otro equipo…'));
        aLaVista(t, find.widgetWithText(OutlinedButton, 'Cancelar'));

        await t.drag(find.byType(SingleChildScrollView).last, const Offset(0, -2000));
        await _asentar(t);
        m.transporte.fallo(const NadieContesto());
        await _asentar(t);
        aLaVista(t, find.textContaining('No se encontró el otro equipo'));
        expect(t.takeException(), isNull);
      });
    }

    for (final MapEntry<String, TextScaler> letra in letras.entries) {
      testWidgets('letra ${letra.key}: la elección', (WidgetTester t) async {
        telefono(t);
        final _Montaje m = _Montaje();
        await m.montar(t, letra: letra.value);
        await alcanzable(t, 'Mostrar un código');
        await alcanzable(t, 'Escribir un código');
        expect(t.takeException(), isNull);
      });

      testWidgets('letra ${letra.key}: el código y lo que le queda se ven', (WidgetTester t) async {
        telefono(t);
        final _Montaje m = _Montaje();
        await m.montar(t, letra: letra.value);
        await _mostrarCodigo(t);
        aLaVista(t, find.byKey(const Key('codigo-mostrado')));
        aLaVista(t, find.textContaining('Vence en'));
        expect(t.takeException(), isNull);
      });

      testWidgets('letra ${letra.key}: el plan B, el mensaje y lo que sigue',
          (WidgetTester t) async {
        telefono(t);
        final _Montaje m = _Montaje();
        await m.montar(t, letra: letra.value);
        await _irAEscribir(t);
        await _escribirCodigo(t);
        await _conectar(t);
        m.transporte.fallo(const NadieContesto());
        await _asentar(t);

        aLaVista(t, find.textContaining('No se encontró el otro equipo'));
        aLaVista(t, find.byKey(const Key('direccion')));
        aLaVista(t, find.widgetWithText(FilledButton, 'Conectar'));
        await alcanzable(t, _ayuda);
        expect(t.takeException(), isNull);
      });

      testWidgets('letra ${letra.key}: apaisado, el plan B', (WidgetTester t) async {
        telefono(t, apaisado);
        final _Montaje m = _Montaje();
        await m.montar(t, letra: letra.value);
        await _irAEscribir(t);
        await _escribirCodigo(t);
        await _conectar(t);
        m.transporte.fallo(const NadieContesto());
        await _asentar(t);

        aLaVista(t, find.textContaining('No se encontró el otro equipo'));
        aLaVista(t, find.byKey(const Key('direccion')));
        await alcanzable(t, 'Conectar');
        expect(t.takeException(), isNull);
      });

      testWidgets('letra ${letra.key}: apaisado, el código, el plazo y la dirección',
          (WidgetTester t) async {
        telefono(t, apaisado);
        final _Montaje m = _Montaje();
        await m.montar(t, letra: letra.value);
        await _mostrarCodigo(t);

        aLaVista(t, find.byKey(const Key('codigo-mostrado')));
        aLaVista(t, find.textContaining('Vence en'));
        aLaVista(t, find.textContaining('192.168.1.20'));
        expect(t.takeException(), isNull);
      });

      for (final Size tamano in const <Size>[derecho, apaisado]) {
        testWidgets('letra ${letra.key}: ${tamano.width.toInt()} de ancho, buscando y «Cancelar»',
            (WidgetTester t) async {
          telefono(t, tamano);
          final _Montaje m = _Montaje();
          await m.montar(t, letra: letra.value);
          await _irAEscribir(t);
          await _escribirCodigo(t);
          await _conectar(t);

          aLaVista(t, find.text('Buscando el otro equipo…'));
          aLaVista(t, find.widgetWithText(OutlinedButton, 'Cancelar'));
          expect(t.takeException(), isNull);
        });
      }

      testWidgets('letra ${letra.key}: el rechazo más largo y el botón', (WidgetTester t) async {
        telefono(t);
        final _Montaje m = _Montaje();
        await m.montar(t, letra: letra.value);
        await _mostrarCodigo(t);
        await _otroQueSeConecta(m, _presentacion(desde: 8000, hasta: 9999));
        await _asentar(t);

        aLaVista(t, find.textContaining('No se conectó con'));
        await alcanzable(t, 'Mostrar otro código');
        expect(t.takeException(), isNull);
      });
    }
  });

  group('mientras pasa', () {
    Future<CanalEnMemoria> sincronizando(WidgetTester t, _Montaje m) async {
      await m.montar(t);
      await _mostrarCodigo(t);
      final CanalEnMemoria canal = await _otroQueSeConecta(m, _presentacion());
      await _asentar(t);
      return canal;
    }

    Future<_Montaje> empezada(WidgetTester t) async {
      final _Montaje m = _Montaje();
      await sincronizando(t, m);
      return m;
    }

    LinearProgressIndicator barra(WidgetTester t) =>
        t.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));

    testWidgets('dice el paso, y cuánto va solo cuando se cuenta', (WidgetTester t) async {
      final _Montaje m = await empezada(t);
      expect(find.text('Comprobando la hora de los dos equipos…'), findsOneWidget);
      expect(barra(t).value, isNull);
      expect(find.textContaining(' de 40'), findsNothing);

      m.falso.enCurso.pasa(PasoDeSincronizacion.recibiendo, hecho: 10, total: 40);
      await _asentar(t);

      expect(find.text('Recibiendo…'), findsOneWidget);
      expect(find.text('10 de 40'), findsOneWidget);
      expect(barra(t).value, 0.25);
      expect(find.widgetWithText(OutlinedButton, 'Cancelar'), findsOneWidget);
    });

    testWidgets('«Cancelar» cancela, lo dice, cierra y suelta la pantalla',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      final CanalEnMemoria canal = await sincronizando(t, m);
      await _tocar(t, 'Cancelar');
      await _asentar(t);

      expect(m.falso.enCurso.canceladas, 1);
      expect(find.text('Se canceló.'), findsOneWidget);
      expect(find.text('En este equipo no cambió nada.'), findsOneWidget);
      expect(canal.estaCerrado, isTrue);
      expect(m.encendida.last, isFalse);
    });

    for (final PasoDeSincronizacion paso in <PasoDeSincronizacion>[
      PasoDeSincronizacion.guardando,
      PasoDeSincronizacion.confirmando,
      PasoDeSincronizacion.copiando,
    ]) {
      testWidgets('en ${paso.name} ya no se ofrece cancelar', (WidgetTester t) async {
        final _Montaje m = await empezada(t);
        m.falso.enCurso.pasa(paso);
        await _asentar(t);

        expect(find.text('Cancelar'), findsNothing);
        expect(find.text('No cierre la aplicación.'), findsOneWidget);
      });
    }

    testWidgets('si el caso de uso ya no deja cancelar, no se ofrece', (WidgetTester t) async {
      final _Montaje m = await empezada(t);
      m.falso.enCurso.guardando = true;
      m.falso.enCurso.pasa(PasoDeSincronizacion.comprobando);
      await _asentar(t);

      expect(find.text('Cancelar'), findsNothing);
    });

    testWidgets('atrás, si se puede cancelar, cancela y sale', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      final CanalEnMemoria canal = await sincronizando(t, m);
      await _atras(t);

      expect(find.text('entrar'), findsOneWidget);
      expect(m.falso.enCurso.canceladas, 1);
      expect(canal.estaCerrado, isTrue);
      expect(m.encendida.last, isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('atrás, si ya está guardando, no sale ni corta nada', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      final CanalEnMemoria canal = await sincronizando(t, m);
      m.falso.enCurso.guardando = true;
      m.falso.enCurso.pasa(PasoDeSincronizacion.guardando);
      await _asentar(t);
      await _atras(t);

      expect(find.text('entrar'), findsNothing);
      expect(find.text('Se está guardando: espere a que termine.'), findsOneWidget);
      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Se está sincronizando: cancele o espere a que termine.'), findsOneWidget);
      expect(find.text('entrar'), findsNothing);
      expect(canal.estaCerrado, isFalse);
      expect(m.encendida.last, isTrue);
    });

    testWidgets('el botón de atrás de la barra también espera', (WidgetTester t) async {
      final _Montaje m = await empezada(t);
      m.falso.enCurso.guardando = true;
      m.falso.enCurso.pasa(PasoDeSincronizacion.guardando);
      await _asentar(t);
      await t.tap(find.byType(BackButton));
      await _salio(t);

      expect(find.text('entrar'), findsNothing);
      expect(find.text('Se está guardando: espere a que termine.'), findsOneWidget);
    });

    for (final AppLifecycleState estado in <AppLifecycleState>[
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      testWidgets('a segundo plano ($estado), si se puede, cancela y lo dice al volver',
          (WidgetTester t) async {
        final _Montaje m = _Montaje();
        final CanalEnMemoria canal = await sincronizando(t, m);
        await _vida(t, estado);

        expect(m.falso.enCurso.canceladas, 1);
        expect(canal.estaCerrado, isTrue);
        expect(m.encendida.last, isFalse);
        await _vida(t, AppLifecycleState.resumed);
        expect(
            find.text('Se cerró porque salió de la aplicación. En este equipo no cambió nada. '
                'Empiece de nuevo.'),
            findsOneWidget);
        expect(find.text('Mostrar un código'), findsOneWidget);
      });
    }

    for (final PasoDeSincronizacion paso in <PasoDeSincronizacion>[
      PasoDeSincronizacion.guardando,
      PasoDeSincronizacion.confirmando,
    ]) {
      testWidgets('a segundo plano en ${paso.name}, no interrumpe y espera el final',
          (WidgetTester t) async {
        final _Montaje m = _Montaje();
        final CanalEnMemoria canal = await sincronizando(t, m);
        m.falso.enCurso.guardando = true;
        m.falso.enCurso.pasa(paso);
        await _asentar(t);
        await _vida(t, AppLifecycleState.paused);

        expect(m.falso.enCurso.canceladas, 0);
        expect(canal.estaCerrado, isFalse);
        expect(m.encendida.last, isTrue);

        m.falso.enCurso.fin.complete(const SeCortoLaSincronizacion());
        await _asentar(t);
        await _vida(t, AppLifecycleState.resumed);
        await _asentar(t);

        expect(find.text('Se cortó la conexión.'), findsOneWidget);
        expect(canal.estaCerrado, isTrue);
        expect(m.encendida.last, isFalse);
      });
    }

    testWidgets('si la pantalla desaparece guardando, no corta y suelta al terminar',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      final CanalEnMemoria canal = await sincronizando(t, m);
      final _Sincronizacion enCurso = m.falso.enCurso;
      enCurso.guardando = true;

      await t.pumpWidget(const SizedBox());
      await _asentar(t);

      expect(canal.estaCerrado, isFalse);
      expect(m.encendida.last, isTrue);
      enCurso.fin.completeError(StateError('base'));
      await _asentar(t);
      expect(canal.estaCerrado, isTrue);
      expect(m.encendida.last, isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('si la pantalla desaparece antes de guardar, cancela', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      final CanalEnMemoria canal = await sincronizando(t, m);
      final _Sincronizacion enCurso = m.falso.enCurso;
      await t.pumpWidget(const SizedBox());
      await _asentar(t);

      expect(enCurso.canceladas, 1);
      expect(canal.estaCerrado, isTrue);
      expect(m.encendida.last, isFalse);
      enCurso.pasa(PasoDeSincronizacion.enviando);
      await _asentar(t);
      expect(t.takeException(), isNull);
    });

    testWidgets('el final suelta la pantalla y cierra el canal', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      final CanalEnMemoria canal = await sincronizando(t, m);
      expect(m.encendida.last, isTrue);
      m.falso.enCurso.fin.complete(const ElOtroNoGuardo());
      await _asentar(t);

      expect(m.encendida.last, isFalse);
      expect(canal.estaCerrado, isTrue);
      await _vida(t, AppLifecycleState.paused);
      await _vida(t, AppLifecycleState.resumed);
      expect(find.text('El otro equipo no pudo guardar.'), findsOneWidget,
          reason: 'Salir de la aplicación no borra el resultado.');
    });

    for (final PasoDeSincronizacion paso in <PasoDeSincronizacion>[
      PasoDeSincronizacion.comprobando,
      PasoDeSincronizacion.confirmando,
    ]) {
      testWidgets('un error en ${paso.name} tiene su texto y suelta todo',
          (WidgetTester t) async {
        final _Montaje m = _Montaje();
        final CanalEnMemoria canal = await sincronizando(t, m);
        m.falso.enCurso.pasa(paso);
        await _asentar(t);
        final List<String> rastro = <String>[];
        final DebugPrintCallback original = debugPrint;
        debugPrint = (String? mensaje, {int? wrapWidth}) => rastro.add(mensaje ?? '');
        m.falso.enCurso.fin.completeError(StateError('secreto de la base'));
        await _asentar(t);
        debugPrint = original;

        expect(rastro.join(), contains('StateError'));
        expect(rastro.join(), isNot(contains('secreto')));

        expect(find.textContaining('Algo falló'), findsOneWidget);
        expect(find.textContaining('ya había guardado'),
            paso == PasoDeSincronizacion.confirmando ? findsOneWidget : findsNothing);
        expect(find.textContaining('secreto'), findsNothing);
        expect(find.text('Volver a sincronizar'), findsOneWidget);
        expect(canal.estaCerrado, isTrue);
        expect(m.encendida.last, isFalse);
      });
    }

    testWidgets('si no se puede ni empezar, lo dice y no deja nada abierto',
        (WidgetTester t) async {
      final _Montaje m = _Montaje()..falso.falla = StateError('x');
      final CanalEnMemoria canal = await sincronizando(t, m);

      expect(find.text('No se pudo sincronizar. Intente de nuevo.'), findsOneWidget);
      expect(canal.estaCerrado, isTrue);
      expect(m.encendida.last, isFalse);
      await _tocar(t, 'Mostrar otro código');
      await _asentar(t);
      expect(find.byKey(const Key('codigo-mostrado')), findsOneWidget);
    });
  });

  group('aprobar un equipo nuevo', () {
    final Finder campo = find.byType(TextField);

    Future<(_Montaje, Future<Permiso>, CanalEnMemoria)> pidiendo(WidgetTester t,
        {Sesion sesion = _rafael, TextScaler? letra}) async {
      final _Montaje m = _Montaje(sesion: sesion);
      await m.montar(t, letra: letra);
      await _mostrarCodigo(t);
      final CanalEnMemoria canal = await _otroQueSeConecta(m, _presentacion());
      await _asentar(t);
      m.falso.enCurso.pasa(PasoDeSincronizacion.aprobando);
      final Future<Permiso> permiso = m.falso.aprobar();
      await _asentar(t);
      return (m, permiso, canal);
    }

    testWidgets('dice qué equipo es, quién lo usa y qué van a compartir',
        (WidgetTester t) async {
      await pidiendo(t);

      expect(find.text('¿Aprobar el otro equipo?'), findsOneWidget);
      expect(
          find.text('Dice ser Celular de Gabriela, y que lo usa Gabriela. Si lo aprueba, los '
              'dos van a compartir todas las ventas y los clientes.'),
          findsOneWidget);
      expect(find.textContaining('ya entra ahí con su propia contraseña'), findsOneWidget);
      expect(t.widget<TextField>(campo).obscureText, isTrue);
    });

    for (final Sesion sesion in <Sesion>[_rafael, _gabriela]) {
      testWidgets('con ${sesion.nombre} adentro, la contraseña de Rafael aprueba',
          (WidgetTester t) async {
        final (_Montaje m, Future<Permiso> permiso, _) = await pidiendo(t, sesion: sesion);
        await t.enterText(campo, contrasenaDeRafael);
        await _tocar(t, 'Aprobar');

        final PermisoSensible dado = await permiso as PermisoSensible;
        expect((dado.accion, dado.idUsuario, dado.medio), (
          Accion.aprobarEquipo,
          sesion.idUsuario,
          MedioDeVerificacion.contrasenaDelPropietario
        ));
        expect(campo, findsNothing);
        m.falso.enCurso.pasa(PasoDeSincronizacion.comparando);
        await _asentar(t);
        expect(find.text('Comparando lo que tiene cada uno…'), findsOneWidget);
      });
    }

    testWidgets('mientras se comprueba no se puede contestar otra vez', (WidgetTester t) async {
      final (_, Future<Permiso> permiso, _) = await pidiendo(t);
      await t.enterText(campo, contrasenaDeRafael);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await _asentar(t);

      expect(await permiso, isA<PermisoSensible>());
      expect(find.text('Comprobando la contraseña…'), findsOneWidget);
      expect(find.text('Aprobar'), findsNothing);
    });

    testWidgets('la contraseña mal no aprueba', (WidgetTester t) async {
      final (_, Future<Permiso> permiso, _) = await pidiendo(t);
      await t.enterText(campo, 'otra cosa');
      await _tocar(t, 'Aprobar');

      expect((await permiso as Denegado).motivo, 'La contraseña no es correcta');
    });

    testWidgets('«No aprobar» no aprueba ni gasta un intento', (WidgetTester t) async {
      final (_Montaje m, Future<Permiso> permiso, _) = await pidiendo(t);
      await _tocar(t, 'No aprobar');

      expect(await permiso, isA<Denegado>());
      expect((await m.usuarios.propietario())!.intentosFallidos, 0);
      expect(find.text('Comprobando la contraseña…'), findsNothing);
    });

    testWidgets('vacía no se manda ni gasta un intento', (WidgetTester t) async {
      final (_Montaje m, _, _) = await pidiendo(t);
      await _tocar(t, 'Aprobar');

      expect(campo, findsOneWidget);
      expect(find.text('Escriba la contraseña'), findsOneWidget);
      await t.enterText(campo, 'x');
      await _asentar(t);
      expect(find.text('Escriba la contraseña'), findsNothing);
      expect((await m.usuarios.propietario())!.intentosFallidos, 0);
    });

    testWidgets('con la contraseña bloqueada no se pide, y se dice', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.usuarios.anotarIntentos((await m.usuarios.propietario())!.conIntentosFallidos(5,
          bloqueadoHasta: momentoDePrueba.add(const Duration(minutes: 5))));
      await m.montar(t);
      await _mostrarCodigo(t);
      await _otroQueSeConecta(m, _presentacion());
      await _asentar(t);
      m.falso.enCurso.pasa(PasoDeSincronizacion.aprobando);
      final Permiso permiso = await m.falso.aprobar();
      await _asentar(t);
      expect(campo, findsNothing);
      expect(find.text('Comprobando la contraseña…'), findsNothing);
      m.falso.enCurso.fin.complete(NoSeAproboAqui((permiso as Denegado).motivo));
      await _asentar(t);

      expect(
          find.text('No se aprobó el otro equipo: demasiados intentos. Espere antes de volver a '
              'probar.'),
          findsOneWidget);
    });

    testWidgets('si se corta mientras se pide, se deja de pedir', (WidgetTester t) async {
      final (_Montaje m, Future<Permiso> permiso, _) = await pidiendo(t);
      await t.enterText(campo, contrasenaDeRafael);
      m.falso.enCurso.fin.complete(const SeCortoLaSincronizacion());
      await _asentar(t);

      expect(await permiso, isA<Denegado>());
      expect(campo, findsNothing);
      expect(find.text('Se cortó la conexión.'), findsOneWidget);
    });

    for (final (String como, Future<void> Function(WidgetTester) salir)
        in <(String, Future<void> Function(WidgetTester))>[
      ('atrás', _atras),
      ('a segundo plano', (WidgetTester t) => _vida(t, AppLifecycleState.paused)),
    ]) {
      testWidgets('$como no aprueba, cancela y cierra', (WidgetTester t) async {
        final (_Montaje m, Future<Permiso> permiso, CanalEnMemoria canal) = await pidiendo(t);
        await t.enterText(campo, contrasenaDeRafael);
        await salir(t);

        expect(await permiso, isA<Denegado>());

        expect(await m.falso.aprobar(), isA<Denegado>());
        expect(m.falso.enCurso.canceladas, 1);
        expect(canal.estaCerrado, isTrue);
        expect(m.encendida.last, isFalse);
      });
    }

    testWidgets('el que espera lo dice y puede cancelar', (WidgetTester t) async {
      final _Montaje m = _Montaje();
      await m.montar(t);
      await _mostrarCodigo(t);
      await _otroQueSeConecta(m, _presentacion());
      await _asentar(t);
      m.falso.enCurso.pasa(PasoDeSincronizacion.esperandoAprobacion);
      await _asentar(t);

      expect(find.text(_conGabriela), findsOneWidget);
      expect(find.textContaining('Falta que el propietario apruebe este equipo'), findsOneWidget);
      await _tocar(t, 'Cancelar');
      await _asentar(t);
      expect(m.falso.enCurso.canceladas, 1);
    });

    for (final (String nombre, TextScaler letra) in <(String, TextScaler)>[
      ('normal', TextScaler.noScaling),
      ('al doble', const TextScaler.linear(2)),
    ]) {
      testWidgets('letra $nombre, 320x568: todo se alcanza', (WidgetTester t) async {
        t.view.physicalSize = const Size(320, 568);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await pidiendo(t, letra: letra);
        for (final String boton in <String>['Aprobar', 'No aprobar']) {
          await t.ensureVisible(find.text(boton));
          await t.pump();
          expect(find.text(boton).hitTestable(), findsOneWidget, reason: boton);
        }
        expect(t.takeException(), isNull);
      });
    }
  });

  group('el resultado', () {
    const Map<String, ClienteNombrado> clientes = <String, ClienteNombrado>{
      'ana': (codigo: '0001', nombre: 'Ana Mora'),
    };

    SincronizacionCompleta completa({
      CuentaDeRegistros recibido = const CuentaDeRegistros(ventas: 3, abonos: 1),
      CuentaDeRegistros enviado = const CuentaDeRegistros(ventas: 1),
      List<Conflicto>? conflictos,
      List<AvisoDeFusion>? avisos,
      List<DiaContable>? dias,
    }) =>
        SincronizacionCompleta(
          recibido: recibido,
          enviado: enviado,
          conflictos: conflictos ?? <Conflicto>[ConflictoDeVenta(gana: venta(), pierde: venta())],
          avisos: avisos ??
              <AvisoDeFusion>[
                SeCobroDeMas(
                  venta(con: version(fiado: 1000), abonos: <RegistroDeAbono>[abono(3000, id: 'a')]),
                  porCorreccion: false,
                ),
              ],
          diasQueCambian: dias ?? <DiaContable>[DiaContable.deTexto('2026-12-01')],
          clientes: clientes,
        );

    Future<_Montaje> con(WidgetTester t, ResultadoDeSincronizacion fin,
        {TextScaler? letra, _Montaje? montaje}) async {
      final _Montaje m = montaje ?? _Montaje();
      await m.montar(t, letra: letra);
      await _mostrarCodigo(t);
      await _otroQueSeConecta(m, _presentacion());
      await _asentar(t);
      m.falso.enCurso.fin.complete(fin);
      await _asentar(t);
      return m;
    }

    double arriba(WidgetTester t, String texto) => t.getTopLeft(find.textContaining(texto)).dy;

    testWidgets('con quién, lo que hay que atender antes que los números, y lo demás',
        (WidgetTester t) async {
      await con(t, completa());

      expect(find.text('Con Celular de Gabriela, donde está Gabriela.'), findsOneWidget);
      expect(find.text('Listo: los dos equipos guardaron.'), findsOneWidget);
      expect(find.text('Hay que revisar:'), findsOneWidget);
      expect(find.text('Se recibió: 3 ventas, 1 abono.'), findsOneWidget);
      expect(find.text('Se envió: 1 venta.'), findsOneWidget);
      expect(find.textContaining('1 conflicto, ya resuelto'), findsOneWidget);
      expect(find.textContaining('Factura F-0001: se cambió'), findsOneWidget);
      expect(find.text('Cambió el cierre de este día: 01/12/2026.'), findsOneWidget);
      expect(arriba(t, 'se cobró de más'), lessThan(arriba(t, 'Se recibió')));
      expect(arriba(t, 'Listo'), lessThan(arriba(t, 'se cobró de más')));
    });

    testWidgets('del cierre no se ve ningún monto', (WidgetTester t) async {
      await con(t, completa(avisos: <AvisoDeFusion>[]), montaje: _Montaje(sesion: _gabriela));

      expect(find.textContaining('Cambió el cierre'), findsOneWidget);
      expect(find.textContaining('₡'), findsNothing);
    });

    testWidgets('sin nada, dice que ya estaban iguales', (WidgetTester t) async {
      await con(
          t,
          completa(
              recibido: const CuentaDeRegistros(bitacora: 2),
              enviado: const CuentaDeRegistros(),
              conflictos: <Conflicto>[],
              avisos: <AvisoDeFusion>[],
              dias: <DiaContable>[]));

      expect(find.text('Los dos equipos ya estaban iguales.'), findsOneWidget);
      expect(find.textContaining('Se recibió'), findsNothing);
      expect(find.textContaining('Se envió'), findsNothing);
      expect(find.text('Hay que revisar:'), findsNothing);
    });

    testWidgets('si solo un lado recibió, el otro dice «nada nuevo»', (WidgetTester t) async {
      await con(t, completa(recibido: const CuentaDeRegistros(), avisos: <AvisoDeFusion>[]));

      expect(find.text('Se recibió: nada nuevo.'), findsOneWidget);
      expect(find.text('Hay que revisar:'), findsNothing);
    });

    final Map<String, SincronizacionGuardada> aMedias = <String, SincronizacionGuardada>{
      'no se sabe si el otro guardó': const GuardadoSinConfirmar(
        recibido: CuentaDeRegistros(ventas: 2),
        conflictos: <Conflicto>[],
        avisos: <AvisoDeFusion>[],
        diasQueCambian: <DiaContable>[],
        clientes: clientes,
      ),
      'el otro no pudo guardar': const GuardadoSoloAqui(
        recibido: CuentaDeRegistros(ventas: 2),
        conflictos: <Conflicto>[],
        avisos: <AvisoDeFusion>[],
        diasQueCambian: <DiaContable>[],
        clientes: clientes,
      ),
    };
    aMedias.forEach((String cual, SincronizacionGuardada fin) {
      testWidgets('$cual: dice lo que se recibió y nada de lo enviado', (WidgetTester t) async {
        await con(t, fin);

        expect(find.textContaining(cual), findsOneWidget);
        expect(find.textContaining('Sincronice otra vez'), findsOneWidget);
        expect(find.text('Se recibió: 2 ventas.'), findsOneWidget);
        expect(find.textContaining('Se envió'), findsNothing);
        expect(find.text('Sin conflictos.'), findsOneWidget);
        expect(find.text('Volver a sincronizar'), findsOneWidget);
      });
    });

    testWidgets('sin guardar no hay números, y los relojes se ven', (WidgetTester t) async {
      await con(
          t,
          RelojesDistintos(
            aqui: HoraDeEquipo(DateTime.utc(2026, 12, 23, 16), const Duration(hours: -6)),
            alla: HoraDeEquipo(DateTime.utc(2026, 12, 23, 17), const Duration(hours: -6)),
          ));

      expect(find.text('Celular de Gabriela: 23/12/2026 11:00'), findsOneWidget);
      expect(find.textContaining('Se recibió'), findsNothing);
      expect(find.text('Volver a sincronizar'), findsOneWidget);
    });

    testWidgets('«Volver a sincronizar» pide un código nuevo', (WidgetTester t) async {
      final _Montaje m = await con(t, completa());
      await _tocar(t, 'Volver a sincronizar');

      expect(find.text('Mostrar un código'), findsOneWidget);
      expect(find.text('Escribir un código'), findsOneWidget);
      expect(find.textContaining('Listo'), findsNothing);
      expect(m.falso.pedidos, hasLength(1));
    });

    testWidgets('«Terminar» sale', (WidgetTester t) async {
      await con(t, completa());
      await _tocar(t, 'Terminar');
      await _salio(t);

      expect(find.text('entrar'), findsOneWidget);
    });

    testWidgets('con el teclado se llega a los botones y se usan', (WidgetTester t) async {
      await con(t, completa());
      bool enElBoton() =>
          FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<FilledButton>() !=
          null;

      for (int i = 0; i < 6 && !enElBoton(); i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
      }
      expect(enElBoton(), isTrue);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await _asentar(t);

      expect(find.text('Mostrar un código'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    final SincronizacionCompleta muchos = SincronizacionCompleta(
      recibido: const CuentaDeRegistros(
          ventas: 5000, abonos: 1200, anulaciones: 30, cotizaciones: 400, clientes: 900),
      enviado: const CuentaDeRegistros(ventas: 4000),
      conflictos: <Conflicto>[
        for (int i = 0; i < 20; i++)
          ConflictoDeVenta(gana: venta(numero: i + 1), pierde: venta(numero: i + 1)),
      ],
      avisos: <AvisoDeFusion>[
        for (int i = 0; i < 20; i++)
          ClienteTalVezRepetido(
            cliente(nombre: 'María de los Ángeles Rodríguez Hernández de la Trinidad'),
            cliente(id: 'otra', codigo: 5000 + i, nombre: 'Maríadelosángelesrodríguezhernández'),
          ),
      ],
      diasQueCambian: <DiaContable>[
        for (int i = 1; i <= 28; i++)
          DiaContable.deTexto('2026-11-${i.toString().padLeft(2, '0')}'),
      ],
      clientes: clientes,
    );

    for (final (String nombre, TextScaler letra) in <(String, TextScaler)>[
      ('normal', TextScaler.noScaling),
      ('al doble', const TextScaler.linear(2)),
      ('al doble como Android 14', const _EscalaDeAndroid14()),
    ]) {
      testWidgets('letra $nombre, 320x568: la lista larga se desplaza hasta los botones',
          (WidgetTester t) async {
        t.view.physicalSize = const Size(320, 568);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await con(t, muchos, letra: letra);
        expect(t.takeException(), isNull);
        expect(find.text('Volver a sincronizar').hitTestable(), findsNothing);

        for (final String boton in <String>['Volver a sincronizar', 'Terminar']) {
          await t.ensureVisible(find.text(boton));
          await t.pump();
          expect(find.text(boton).hitTestable(), findsOneWidget, reason: boton);
        }
        expect(t.takeException(), isNull);
      });

      testWidgets('letra $nombre, 320x568: el avance entra', (WidgetTester t) async {
        t.view.physicalSize = const Size(320, 568);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final _Montaje m = _Montaje();
        await m.montar(t, letra: letra);
        await _mostrarCodigo(t);
        await _otroQueSeConecta(m, _presentacion());
        await _asentar(t);
        m.falso.enCurso.pasa(PasoDeSincronizacion.comprobando, hecho: 4999, total: 5000);
        await _asentar(t);

        expect(find.text('Cancelar').hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  });

  group('contra la conversación de verdad', () {
    /// El otro equipo se presenta y después sincroniza con su caso de uso.
    Future<void> correr(WidgetTester t, {required bool laPantallaEmpieza}) async {
      final EquipoDelNegocio deAqui = laPantallaEmpieza
          ? EquipoDelNegocio.celularGabriela
          : EquipoDelNegocio.computadora;
      final EquipoDelNegocio deAlla = laPantallaEmpieza
          ? EquipoDelNegocio.computadora
          : EquipoDelNegocio.celularGabriela;
      final _Montaje m = _Montaje(equipo: deAqui);
      final Lado aqui = Lado(deAqui, <Registro>[cliente(), venta()]);
      final Lado alla =
          Lado(deAlla, <Registro>[cliente(id: 'beto', codigo: 5000, nombre: 'Beto Solís')]);
      m.sincronizarDeVerdad = aqui.caso;
      await m.montar(t);
      final (CanalEnMemoria mio, CanalEnMemoria suyo) = CanalEnMemoria.par();
      final Uint8List presentacion = _presentacion(
          id: Lado.instalacionDe(deAlla),
          equipo: deAlla.nombre,
          desde: laPantallaEmpieza ? 8000 : 5000,
          hasta: laPantallaEmpieza ? 9999 : 7999);
      Future<void> elOtro() async {
        if (laPantallaEmpieza) {
          await suyo.recibir();
        }
        await suyo.enviar(presentacion);
        await suyo.enviar(Uint8List.fromList(<int>[1]));
        if (!laPantallaEmpieza) {
          await suyo.recibir();
        }

        await suyo.recibir();
        await (await arrancar(alla, suyo, aqui, empiezo: !laPantallaEmpieza)).resultado;
      }

      if (laPantallaEmpieza) {
        await _irAEscribir(t);
        await _escribirCodigo(t);
        await _conectar(t);
        unawaited(elOtro());
        m.transporte.llego(mio);
      } else {
        await _mostrarCodigo(t);
        expect(m.transporte.portero!.codigoAcertado(), isTrue);
        m.transporte.portero!.conectado(mio);
        unawaited(elOtro());
      }
      for (int i = 0; i < 100 && find.textContaining('Listo').evaluate().isEmpty; i++) {
        await t.pump(const Duration(milliseconds: 10));
      }

      expect(find.text('Listo: los dos equipos guardaron.'), findsOneWidget);
      expect(find.text('Se recibió: 1 cliente.'), findsOneWidget);
      expect(find.text('Se envió: 1 venta, 1 cliente.'), findsOneWidget);
      expect(aqui.almacen.huella, alla.almacen.huella);
    }

    testWidgets('el que escribe el código', (WidgetTester t) async {
      await correr(t, laPantallaEmpieza: true);
    });

    testWidgets('el que lo muestra', (WidgetTester t) async {
      await correr(t, laPantallaEmpieza: false);
    });

    testWidgets('atrás mientras se pide la contraseña se lo dice al otro',
        (WidgetTester t) async {
      final _Montaje m = _Montaje();
      final Lado aqui =
          Lado(EquipoDelNegocio.computadora, <Registro>[cliente()], conoceALosOtros: false);
      final Lado alla =
          Lado(EquipoDelNegocio.celularGabriela, const <Registro>[],
              conoceALosOtros: false, aprobar: () => permisoDe(Accion.aprobarEquipo));
      m.sincronizarDeVerdad = aqui.caso;
      await m.montar(t);
      await _mostrarCodigo(t);
      final (CanalEnMemoria mio, CanalEnMemoria suyo) = CanalEnMemoria.par();
      expect(m.transporte.portero!.codigoAcertado(), isTrue);
      m.transporte.portero!.conectado(mio);
      ResultadoDeSincronizacion? delOtro;
      unawaited(() async {
        await suyo.enviar(_presentacion());
        await suyo.enviar(Uint8List.fromList(<int>[1]));
        await suyo.recibir();
        await suyo.recibir();
        delOtro = await (await arrancar(alla, suyo, aqui, empiezo: true)).resultado;
      }());
      await _asentar(t);
      expect(find.text('¿Aprobar el otro equipo?'), findsOneWidget);

      await _atras(t);

      expect(delOtro, isA<ElOtroNoAprobo>());
      expect(aqui.bitacora.asientos.single.detalle, endsWith('. Se canceló'));
      expect(alla.almacen.incorporaciones, 0);
      expect(mio.estaCerrado, isTrue);
    });
  });
}
