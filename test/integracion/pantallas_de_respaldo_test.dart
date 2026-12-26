import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/entrada/aviso_de_instalacion.dart';
import 'package:fertelotrae/adaptadores/entrada/eleccion_de_instalacion.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_numeracion.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_respaldos.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_restauracion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/ajustar_numeracion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_estado_de_respaldos.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/marcar_equipo_nuevo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/restaurar_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/sacar_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/abridor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/estado_de_respaldos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/restaurador_de_la_base.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';
import 'package:fertelotrae/tema_de_la_aplicacion.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/dobles_de_respaldos.dart';
import 'deshacer.dart';

const String _contrasena = 'la-del-propietario';
const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);

class _Abridor implements AbridorDeArchivo {
  Uint8List? bytes;
  int veces = 0;

  @override
  Future<Uint8List?> abrir() async {
    veces++;
    return bytes;
  }
}

class _Restaurador implements RestauradorDeLaBase {
  bool vacia = true;
  Object? fallo;
  Completer<void>? espera;
  final List<ContenidoDeRespaldo> puestos = <ContenidoDeRespaldo>[];

  @override
  Future<bool> estaVacia() async => vacia;

  @override
  Future<void> comprobar(ContenidoDeRespaldo contenido) async {}

  @override
  Future<void> ponerEnBaseVacia(ContenidoDeRespaldo contenido,
      {required AsientoBitacora asiento, required bool sinUsuarios}) async {
    await espera?.future;
    if (fallo case final Object que) {
      throw que;
    }
    puestos.add(contenido);
  }
}

class _Estado implements EstadoDeRespaldos {
  DateTime? ultimo;
  bool pendiente = false;
  bool falla = false;
  int veces = 0;

  @override
  Future<ResumenDeRespaldos> resumen() async {
    veces++;
    if (falla) {
      throw StateError('C:/ruta/secreta');
    }
    return ResumenDeRespaldos(
        ultimoSacado: ultimo, avisoPendiente: pendiente, faltaElUltimoNumero: false);
  }
}

/// No consume al preguntar, que es lo que la transacción deshecha consigue en la base.
class _Secuencias implements SecuenciaDeDocumentos {
  Completer<void>? espera;
  final Map<SerieDeNumeracion, int> ultimo = <SerieDeNumeracion, int>{
    for (final SerieDeNumeracion s in SerieDeNumeracion.values) s: 8004,
  };

  @override
  Future<ResultadoDeNumeracion> siguiente(SerieDeNumeracion serie, UnidadDeTrabajo uow) async {
    await espera?.future;
    return NumeroAsignado(
      numero: NumeroDeDocumento(serie: serie, valor: ultimo[serie]! + 1),
      estado: const Holgado(100),
    );
  }

  @override
  Future<void> adelantarHasta(SerieDeNumeracion serie, int numero, UnidadDeTrabajo uow) async =>
      ultimo[serie] = numero;

  @override
  Future<EstadoDeTramo> estado(SerieDeNumeracion serie, {UnidadDeTrabajo? uow}) =>
      throw UnimplementedError();

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) =>
      throw UnimplementedError();
}

class _GuardadorLento extends GuardadorFalso {
  _GuardadorLento(super.pasos);

  Completer<void>? espera;
  int veces = 0;

  @override
  Future<ResultadoDeGuardado> guardar(Uint8List bytes, String nombre) async {
    veces++;
    await espera?.future;
    return super.guardar(bytes, nombre);
  }
}

/// Para detener la comprobación del permiso antes de que salga el diálogo.
class _Usuarios extends RepositorioUsuariosEnMemoria {
  _Usuarios(super.iniciales);

  Completer<void>? espera;

  @override
  Future<Usuario?> propietario() async {
    await espera?.future;
    return super.propietario();
  }
}

class _Derivador extends DerivadorFalso {
  Completer<void>? espera;

  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) async {
    await espera?.future;
    return super.derivar(contrasena: contrasena, sal: sal, parametros: parametros);
  }
}

class _Banco {
  final List<String> pasos = <String>[];
  final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
  final RelojFijo reloj = RelojFijo(DateTime.utc(2026, 12, 24, 15));
  final GeneradorEnSecuencia ids = GeneradorEnSecuencia();
  final _Abridor abridor = _Abridor();
  final _Restaurador restaurador = _Restaurador();
  final _Estado estado = _Estado();
  final _Secuencias secuencias = _Secuencias();
  late final CierreFalso cierre = CierreFalso(pasos);
  late final _GuardadorLento guardador = _GuardadorLento(pasos);
  late final _Usuarios usuarios;
  final List<bool> encendida = <bool>[];

  Future<void> preparar({bool conPropietario = true}) async {
    const List<int> sal = <int>[7, 7, 7, 7];
    final List<int> hash = await DerivadorFalso().derivar(
        contrasena: _contrasena, sal: sal, parametros: PoliticaContrasena.vigentes);
    usuarios = _Usuarios(<Usuario>[
      if (conPropietario)
        Usuario(
          id: 'id-rafael',
          nombre: 'rafael',
          rol: Rol.propietario,
          credencial:
              Credencial(parametros: PoliticaContrasena.vigentes, sal: sal, hash: hash),
        ),
    ]);
  }

  final _Derivador derivador = _Derivador();
  late final Autenticacion autenticacion = Autenticacion(derivador);

  late final ControlDeAcceso control = ControlDeAcceso(
    repositorioUsuarios: usuarios,
    segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
    bitacora: bitacora,
    reloj: reloj,
    identificadores: ids,
    autenticacion: autenticacion,
  );

  late final RestaurarRespaldo restaurar = RestaurarRespaldo(
    abridor: abridor,
    cierre: cierre,
    restaurador: restaurador,
    usuarios: usuarios,
    reloj: reloj,
    identificadores: ids,
  );

  late final SacarRespaldo sacar = SacarRespaldo(
    usuarios: usuarios,
    autenticacion: autenticacion,
    lector: LectorFijo(pasos),
    cierre: cierre,
    restaurador: restaurador,
    guardador: guardador,
    bitacora: bitacora,
    reloj: reloj,
    identificadores: ids,
  );

  final DispositivoFijo _dispositivos = DispositivoFijo(EquipoDelNegocio.computadora);

  late final AjustarNumeracion ajustar = AjustarNumeracion(
    dispositivos: _dispositivos,
    secuencias: secuencias,
    ejecutor: EjecutorDeTransacciones(MotorEnMemoria()),
    bitacora: bitacora,
    reloj: reloj,
    identificadores: ids,
  );

  Future<void> mantener(bool e) async => encendida.add(e);

  Widget respaldos([Sesion sesion = _rafael]) => PantallaDeRespaldos(
        sesion: sesion,
        controlDeAcceso: control,
        consultar: ConsultarEstadoDeRespaldos(estado),
        sacar: sacar,
        restaurar: restaurar,
        ajustar: ajustar,
        equipo: _dispositivos.registrado,
        mantenerEncendida: mantener,
      );

  /// Como en la instalación, sin usuarios ni sesión.
  Widget restauracion({VoidCallback? alRestaurar, bool enLaInstalacion = true}) => PantallaDeRestauracion(
        restaurar: restaurar,
        mantenerEncendida: mantener,
        preparar: (ContenidoDeRespaldo c) async =>
            (porQueNo: null, poner: () => restaurar.enEquipoNuevo(c)),
        alRestaurar: alRestaurar ?? () {},
        alSalir: () {},
        enLaInstalacion: enLaInstalacion,
      );

  Widget numeracion() => PantallaDeNumeracion(
      sesion: _rafael,
      controlDeAcceso: control,
      ajustar: ajustar,
      equipo: _dispositivos.registrado);

  Widget aviso({Sesion sesion = _rafael, VoidCallback? alSincronizar}) => Scaffold(
        body: SingleChildScrollView(
          child: AvisoDeInstalacion(
            sesion: sesion,
            controlDeAcceso: control,
            consultar: ConsultarEstadoDeRespaldos(estado),
            marcar: MarcarEquipoNuevo(bitacora: bitacora, reloj: reloj, identificadores: ids),
            alSincronizar: alSincronizar ?? () {},
            estaVacio: restaurador.estaVacia,
          ),
        ),
      );

  /// Un archivo que [CierreFalso] abre con [_contrasena].
  Future<void> ponerArchivo() async =>
      abridor.bytes = (await cierre.cerrar(contenidoFicticio(), _contrasena)).archivo;
}

Future<void> _abrirNumeracion(WidgetTester t, _Banco b) async {
  await _montar(
      t,
      Builder(
          builder: (BuildContext context) => TextButton(
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => b.numeracion())),
              child: const Text('abrir'))));
  await _tocar(t, 'abrir');
}

Future<_Banco> _banco({bool conPropietario = true}) async {
  final _Banco b = _Banco();
  await b.preparar(conPropietario: conPropietario);
  return b;
}

Future<void> _montar(WidgetTester t, Widget pantalla) async {
  await t.pumpWidget(MaterialApp(theme: temaDeLaAplicacion(), home: pantalla));
  await t.pumpAndSettle();
}

Future<void> _tocar(WidgetTester t, String texto) async {
  await t.ensureVisible(find.text(texto));
  await t.pumpAndSettle();
  await t.tap(find.text(texto));
  await t.pumpAndSettle();
}

Future<void> _confirmarContrasena(WidgetTester t, [String contrasena = _contrasena]) async {
  await t.enterText(find.widgetWithText(TextField, 'Contraseña'), contrasena);
  await _tocar(t, 'Confirmar');
}

Future<void> _hastaLaConfirmacion(WidgetTester t) async {
  await _tocar(t, 'Elegir el archivo');
  await t.enterText(find.byKey(const Key('contrasenaDelRespaldo')), _contrasena);
  await _tocar(t, 'Abrir el respaldo');
}

bool _apagado(WidgetTester t, String texto) =>
    t
        .widget<ButtonStyleButton>(find.ancestor(
            of: find.text(texto), matching: find.bySubtype<ButtonStyleButton>()))
        .onPressed ==
    null;

/// 320x568 con la letra al doble y, si se pide, el teclado abierto.
void _telefonoChico(WidgetTester t, {bool teclado = false}) {
  t.view.physicalSize = const Size(320, 568);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = 2;
  if (teclado) {
    t.view.viewInsets = const FakeViewPadding(bottom: 250);
  }
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  group('Respaldos', () {
    testWidgets('la colaboradora recibe el rechazo, queda asentado y no ve nada más',
        (WidgetTester t) async {
      final _Banco b = await _banco();
      await _montar(t, b.respaldos(_gabriela));

      expect(find.text('Su rol no permite esta operación'), findsOneWidget);
      expect(find.text('Sacar un respaldo'), findsNothing);
      expect(find.text('Restaurar un respaldo'), findsNothing);
      expect(b.bitacora.asientos, hasLength(1));
      expect(b.estado.veces, 0);
    });

    testWidgets('dice que nunca se sacó, o cuándo fue el último', (WidgetTester t) async {
      final _Banco b = await _banco();
      await _montar(t, b.respaldos());
      expect(find.textContaining('Todavía no se ha sacado ningún respaldo'), findsOneWidget);
      expect(find.textContaining('Si la olvida, no lo puede abrir nadie'), findsOneWidget);

      b.estado.ultimo = DateTime(2026, 12, 20, 9, 5).toUtc();
      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      await _montar(t, b.respaldos());
      expect(find.text('Último respaldo: 20/12/2026 a las 09:05.'), findsOneWidget);
    });

    testWidgets('si no se puede leer, no dice que nunca se sacó y deja reintentar',
        (WidgetTester t) async {
      final _Banco b = await _banco();
      b.estado.falla = true;
      await _montar(t, b.respaldos());

      expect(find.textContaining('Todavía no se ha sacado'), findsNothing);
      expect(find.textContaining('No se pudo revisar cuándo'), findsOneWidget);
      expect(find.textContaining('secreta'), findsNothing);

      b.estado.falla = false;
      await _tocar(t, 'Reintentar');
      expect(find.textContaining('Todavía no se ha sacado'), findsOneWidget);
    });

    testWidgets('sacar pide la contraseña una vez y cierra con ella',
        (WidgetTester t) async {
      final _Banco b = await _banco();
      await _montar(t, b.respaldos());
      await _tocar(t, 'Sacar un respaldo');
      await _confirmarContrasena(t);

      expect(find.text('Confirme su identidad'), findsNothing);
      expect(find.textContaining('El respaldo quedó guardado'), findsOneWidget);
      expect(b.estado.veces, 2, reason: 'vuelve a leer «Último respaldo»');
      expect(find.textContaining('memoria USB'), findsOneWidget);
      expect(String.fromCharCodes(b.guardador.bytes!), startsWith('$_contrasena#'));
      expect(b.encendida, <bool>[true, false]);
    });

    testWidgets('con la contraseña equivocada no se saca nada', (WidgetTester t) async {
      final _Banco b = await _banco();
      await _montar(t, b.respaldos());
      await _tocar(t, 'Sacar un respaldo');
      await _confirmarContrasena(t, 'otra');

      expect(find.text('La contraseña no es correcta'), findsOneWidget);
      expect(b.guardador.veces, 0);
    });

    testWidgets('cancelar el guardado no es un fallo', (WidgetTester t) async {
      final _Banco b = await _banco();
      b.guardador.resultado = ResultadoDeGuardado.cancelado;
      await _montar(t, b.respaldos());
      await _tocar(t, 'Sacar un respaldo');
      await _confirmarContrasena(t);

      expect(find.text('No se guardó ningún respaldo.'), findsOneWidget);
    });

    testWidgets('si sale demasiado grande dice que no se guardó y a quién avisar',
        (WidgetTester t) async {
      final _Banco b = await _banco();
      b.cierre.alCerrarLanzar = const RespaldoDemasiadoGrande();
      await _montar(t, b.respaldos());
      await _tocar(t, 'Sacar un respaldo');
      await _confirmarContrasena(t);

      expect(find.textContaining('no se guardó nada'), findsOneWidget);
      expect(find.textContaining('soporte'), findsOneWidget);
    });

    testWidgets('si el guardado falla lo dice, sin rutas', (WidgetTester t) async {
      final _Banco b = await _banco();
      b.guardador.fallo = StateError('C:/ruta/secreta');
      await _montar(t, b.respaldos());
      await _tocar(t, 'Sacar un respaldo');
      await _confirmarContrasena(t);

      expect(find.textContaining('puede haber quedado incompleto'), findsOneWidget);
      expect(find.textContaining('secreta'), findsNothing);
      expect(_apagado(t, 'Sacar un respaldo'), isFalse);
    });

    testWidgets('mientras se guarda: indicador, botones apagados, sin salir y sin doble toque',
        (WidgetTester t) async {
      final _Banco b = await _banco();
      b.guardador.espera = Completer<void>();
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => b.respaldos())),
            child: const Text('abrir'),
          ),
        ),
      ));
      await _tocar(t, 'abrir');
      await t.tap(find.text('Sacar un respaldo'));
      await t.tap(find.text('Sacar un respaldo'), warnIfMissed: false);
      await t.pumpAndSettle();
      await t.enterText(
          find.widgetWithText(TextField, 'Contraseña'), _contrasena);
      await t.tap(find.text('Confirmar'));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(_apagado(t, 'Sacar un respaldo'), isTrue);
      expect(_apagado(t, 'Restaurar un respaldo'), isTrue);
      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Hay un respaldo en curso: espere a que termine.'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Sacar un respaldo'), findsOneWidget);

      b.guardador.espera!.complete();
      await t.pumpAndSettle();
      expect(b.guardador.veces, 1);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('mientras se comprueba la contraseña hay indicador y no se sale',
        (WidgetTester t) async {
      final _Banco b = await _banco();
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => b.respaldos())),
            child: const Text('abrir'),
          ),
        ),
      ));
      await _tocar(t, 'abrir');
      await _tocar(t, 'Sacar un respaldo');
      b.derivador.espera = Completer<void>();
      await t.enterText(find.widgetWithText(TextField, 'Contraseña'), _contrasena);
      await t.tap(find.text('Confirmar'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));

      expect(find.text('Comprobando…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Hay un respaldo en curso: espere a que termine.'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Sacar un respaldo'), findsOneWidget);

      b.derivador.espera!.complete();
      await t.pumpAndSettle();
      expect(find.textContaining('El respaldo quedó guardado'), findsOneWidget);
    });

    testWidgets('dos toques antes del diálogo no abren dos', (WidgetTester t) async {
      final _Banco b = await _banco();
      await _montar(t, b.respaldos());
      b.usuarios.espera = Completer<void>();
      await t.tap(find.text('Sacar un respaldo'));
      await t.tap(find.text('Sacar un respaldo'));
      b.usuarios.espera!.complete();
      await t.pumpAndSettle();

      expect(find.text('Confirme su identidad'), findsOneWidget);
    });

    testWidgets('desde la restauración, el botón de inicio sale también de «Respaldos»',
        (WidgetTester t) async {
      final _Banco b = await _banco();
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => b.respaldos())),
            child: const Text('abrir'),
          ),
        ),
      ));
      await _tocar(t, 'abrir');
      await _tocar(t, 'Restaurar un respaldo');

      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pumpAndSettle();

      expect(find.byType(PantallaDeRespaldos), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('con datos en el equipo no restaura y manda a sincronizar',
        (WidgetTester t) async {
      final _Banco b = await _banco();
      b.restaurador.vacia = false;
      await _montar(t, b.respaldos());
      await _tocar(t, 'Restaurar un respaldo');

      expect(find.textContaining('use «Sincronizar»'), findsOneWidget);
      expect(find.text('Elegir el archivo'), findsNothing);
    });

    testWidgets('restaurar desde adentro pide la contraseña y ofrece el último número',
        (WidgetTester t) async {
      final _Banco b = await _banco();
      await b.ponerArchivo();
      await _montar(t, b.respaldos());
      await _tocar(t, 'Restaurar un respaldo');
      await _hastaLaConfirmacion(t);

      expect(find.textContaining('20/12/2026'), findsOneWidget);
      expect(find.textContaining('de Computadora'), findsOneWidget);
      expect(find.textContaining('después de esa hora no viene'), findsOneWidget);
      expect(b.restaurador.puestos, isEmpty);

      await _tocar(t, 'Sí, restaurar');
      expect(b.restaurador.puestos, isEmpty);
      await _confirmarContrasena(t);
      expect(b.restaurador.puestos, hasLength(1));

      expect(b.encendida, <bool>[true, false, true, false], reason: 'abrir y restaurar');
      expect(find.textContaining('póngalos en la pantalla que sigue'), findsOneWidget);
      await _tocar(t, 'Continuar');
      expect(find.text('Último número'), findsOneWidget);
    });

    testWidgets('sin la contraseña del propietario no restaura', (WidgetTester t) async {
      final _Banco b = await _banco();
      await b.ponerArchivo();
      await _montar(t, b.respaldos());
      await _tocar(t, 'Restaurar un respaldo');
      await _hastaLaConfirmacion(t);
      await _tocar(t, 'Sí, restaurar');
      await _tocar(t, 'Cancelar');

      expect(b.restaurador.puestos, isEmpty);
      expect(find.text('No se confirmó la identidad'), findsOneWidget);
    });
  });

  group('Restaurar', () {
    testWidgets('con la contraseña equivocada, deshacer no la devuelve', (WidgetTester t) async {
      final _Banco b = await _banco();
      await b.ponerArchivo();
      b.cierre.alAbrirLanzar = const ContrasenaDeOtroRespaldo();
      await _montar(t, b.restauracion());
      await _tocar(t, 'Elegir el archivo');
      final Finder campo = find.byKey(const Key('contrasenaDelRespaldo'));
      await escribirSecreto(t, campo, _contrasena);
      await _tocar(t, 'Abrir el respaldo');

      await sinNadaQueDeshacer(t, campo);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('la contraseña no queda escrita si no abre el archivo', (WidgetTester t) async {
      final _Banco b = await _banco();
      await b.ponerArchivo();
      b.cierre.alAbrirLanzar = const ContrasenaDeOtroRespaldo();
      await _montar(t, b.restauracion());
      await _hastaLaConfirmacion(t);

      expect(escritoEn(t, find.byKey(const Key('contrasenaDelRespaldo'))), isEmpty);
    });

    const Map<RespaldoRechazado, String> rechazos = <RespaldoRechazado, String>{
      RespaldoDanado(): 'dañado o incompleto',
      NoEsUnRespaldo(): 'no es un respaldo de esta aplicación',
      ContrasenaDeOtroRespaldo(): 'puede no ser la de hoy',
      RespaldoMasNuevo(): 'versión más reciente',
      RespaldoDemasiadoGrande(): 'demasiado grande',
    };
    for (final MapEntry<RespaldoRechazado, String> caso in rechazos.entries) {
      testWidgets('${caso.key.runtimeType} tiene su propio mensaje', (WidgetTester t) async {
        final _Banco b = await _banco(conPropietario: false);
        await b.ponerArchivo();
        b.cierre.alAbrirLanzar = caso.key;
        await _montar(t, b.restauracion());
        await _hastaLaConfirmacion(t);

        expect(find.textContaining(caso.value), findsOneWidget);
        expect(find.text('Sí, restaurar'), findsNothing);
      });
    }

    testWidgets('cancelar la elección del archivo no es un fallo', (WidgetTester t) async {
      final _Banco b = await _banco(conPropietario: false);
      await _montar(t, b.restauracion());
      await _tocar(t, 'Elegir el archivo');

      expect(b.abridor.veces, 1);
      expect(find.text('Elegir el archivo'), findsOneWidget);
    });

    testWidgets('en la instalación restaura sin pedir contraseña del equipo', (WidgetTester t) async {
      final _Banco b = await _banco(conPropietario: false);
      await b.ponerArchivo();
      bool siguio = false;
      await _montar(t, b.restauracion(alRestaurar: () => siguio = true));
      await _hastaLaConfirmacion(t);
      await _tocar(t, 'Sí, restaurar');
      expect(find.textContaining('Entre ahora mismo con la contraseña inicial'),
          findsOneWidget);
      await _tocar(t, 'Continuar');

      expect(b.restaurador.puestos, hasLength(1));
      expect(siguio, isTrue);
    });

    const Map<Object, String> fallos = <Object, String>{
      EquipoConDatos(): 'use «Sincronizar»',
      RestauracionSinTerminar(): 'no cambió nada: puede intentarlo de nuevo',
    };
    for (final MapEntry<Object, String> caso in fallos.entries) {
      testWidgets('${caso.key.runtimeType} tiene su propio mensaje', (WidgetTester t) async {
        final _Banco b = await _banco(conPropietario: false);
        await b.ponerArchivo();
        b.restaurador.fallo = caso.key;
        await _montar(t, b.restauracion());
        await _hastaLaConfirmacion(t);
        await _tocar(t, 'Sí, restaurar');

        expect(find.textContaining(caso.value), findsOneWidget);
        expect(find.text('Listo: se restauró el respaldo.'), findsNothing);
      });
    }

    testWidgets('si ya hay usuarios manda a entrar', (WidgetTester t) async {
      final _Banco b = await _banco();
      await b.ponerArchivo();
      await _montar(t, b.restauracion());
      await _hastaLaConfirmacion(t);
      await _tocar(t, 'Sí, restaurar');

      expect(find.textContaining('ya tiene usuarios'), findsOneWidget);
    });

    testWidgets('mientras restaura no se puede salir ni tocar dos veces', (WidgetTester t) async {
      final _Banco b = await _banco(conPropietario: false);
      await b.ponerArchivo();
      b.restaurador.espera = Completer<void>();
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => b.restauracion(enLaInstalacion: false))),
            child: const Text('abrir'),
          ),
        ),
      ));
      await _tocar(t, 'abrir');
      await _hastaLaConfirmacion(t);
      await t.tap(find.text('Sí, restaurar'));
      await t.tap(find.text('Sí, restaurar'), warnIfMissed: false);
      await t.pump(const Duration(seconds: 1));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(_apagado(t, 'Sí, restaurar'), isTrue);
      expect(_apagado(t, 'Elegir otro archivo'), isTrue);
      expect(find.byType(BackButton), findsNothing);
      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Se está restaurando el respaldo: espere a que termine.'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Restaurar'), findsOneWidget);

      b.restaurador.espera!.complete();
      await t.pumpAndSettle();
      expect(b.restaurador.puestos, hasLength(1));
    });
  });

  testWidgets('restaurando en la instalación no hay inicio al que ir',
      (WidgetTester t) async {
    final _Banco b = await _banco(conPropietario: false);
    await _montar(t, b.restauracion());

    expect(find.byTooltip('Ir al inicio'), findsNothing);
  });

  group('Último número entregado', () {
    testWidgets('mientras guarda no se puede salir', (WidgetTester t) async {
      final _Banco b = await _banco();
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => b.numeracion())),
            child: const Text('abrir'),
          ),
        ),
      ));
      await _tocar(t, 'abrir');
      await t.enterText(find.byKey(const Key('ultimo_factura')), '8010');
      await _tocar(t, 'Guardar');
      b.secuencias.espera = Completer<void>();
      await t.enterText(find.widgetWithText(TextField, 'Contraseña'), _contrasena);
      await t.tap(find.text('Confirmar'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Se está guardando: espere a que termine.'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump(const Duration(seconds: 1));

      expect(find.byKey(const Key('ultimo_factura')), findsOneWidget);
      b.secuencias.espera!.complete();
      await t.pumpAndSettle();
    });

    Future<void> guardar(WidgetTester t, {String factura = '', String cotizacion = ''}) async {
      await t.enterText(find.byKey(const Key('ultimo_factura')), factura);
      await t.enterText(find.byKey(const Key('ultimo_cotizacion')), cotizacion);
      await _tocar(t, 'Guardar');
    }

    testWidgets('guarda las dos con una sola contraseña', (WidgetTester t) async {
      final _Banco b = await _banco();
      await _montar(t, b.numeracion());
      await guardar(t, factura: '8010', cotizacion: '8006');
      await _confirmarContrasena(t);

      expect(b.secuencias.ultimo.values, <int>[8010, 8006]);
      expect(find.textContaining('F-8010'), findsOneWidget);
      expect(find.textContaining('C-8006'), findsOneWidget);
    });

    testWidgets('un salto grande se confirma, y decir que no lo deja igual',
        (WidgetTester t) async {
      final _Banco b = await _banco();
      await _montar(t, b.numeracion());
      await guardar(t, factura: '8500');
      await _confirmarContrasena(t);
      expect(find.textContaining('se saltan 496 números'), findsOneWidget);
      await _tocar(t, 'No, revisar');
      expect(b.secuencias.ultimo[SerieDeNumeracion.facturas], 8004);

      await guardar(t, factura: '8500');
      await _confirmarContrasena(t);
      await _tocar(t, 'Sí, es correcto');
      expect(b.secuencias.ultimo[SerieDeNumeracion.facturas], 8500);
    });

    testWidgets('nunca vuelve atrás, ni acepta el número de otro equipo', (WidgetTester t) async {
      final _Banco b = await _banco();
      await _montar(t, b.numeracion());
      await guardar(t, factura: '8001', cotizacion: '12');
      await _confirmarContrasena(t);

      expect(find.textContaining('Nunca se vuelve atrás'), findsOneWidget);
      expect(find.textContaining('no es de los de este equipo'), findsOneWidget);
      expect(find.textContaining(RegExp(r'van de \S*8000 a \S*9999')), findsOneWidget);
      expect(b.secuencias.ultimo.values, <int>[8004, 8004]);
    });

    testWidgets('sin ningún número no pide la contraseña', (WidgetTester t) async {
      final _Banco b = await _banco();
      await _montar(t, b.numeracion());
      await guardar(t);

      expect(find.text('Escriba al menos un número.'), findsOneWidget);
      expect(find.text('Confirme su identidad'), findsNothing);
    });
  });

  group('El aviso del inicio', () {
    for (final bool vacio in <bool>[true, false]) {
      testWidgets('${vacio ? 'sin' : 'con'} información ${vacio ? '' : 'no '}sugiere restaurar',
          (WidgetTester t) async {
        final _Banco b = await _banco();
        b.estado.pendiente = true;
        b.restaurador.vacia = vacio;
        await _montar(t, b.aviso());

        expect(find.textContaining('restaurar un respaldo'), vacio ? findsOneWidget : findsNothing);
        expect(find.textContaining('puede que este equipo no tenga'), findsOneWidget);
      });
    }

    testWidgets('sin nada pendiente no se ve', (WidgetTester t) async {
      final _Banco b = await _banco();
      await _montar(t, b.aviso());

      expect(find.textContaining('Conviene sincronizar primero'), findsNothing);
    });

    testWidgets('lo ven los dos; a la colaboradora no se le ofrece quitarlo', (WidgetTester t) async {
      final _Banco b = await _banco();
      b.estado.pendiente = true;
      int sincronizar = 0;
      await _montar(t, b.aviso(sesion: _gabriela, alSincronizar: () => sincronizar++));

      expect(find.textContaining('Conviene sincronizar primero'), findsOneWidget);
      expect(find.textContaining('Puede vender'), findsOneWidget);
      expect(find.text('Este equipo nunca se había usado'), findsNothing);
      await _tocar(t, 'Ir a sincronizar');
      expect(sincronizar, 1);
    });

    testWidgets('el propietario lo quita con su contraseña', (WidgetTester t) async {
      final _Banco b = await _banco();
      b.estado.pendiente = true;
      await _montar(t, b.aviso());
      await _tocar(t, 'Este equipo nunca se había usado');
      b.estado.pendiente = false;
      await _confirmarContrasena(t);

      expect(b.bitacora.asientos.map((AsientoBitacora a) => a.tipo),
          contains('instalacion.equipo_nuevo'));
      expect(find.textContaining('Conviene sincronizar primero'), findsNothing);
    });

    testWidgets('se vuelve a revisar al regresar a la pantalla', (WidgetTester t) async {
      final _Banco b = await _banco();
      b.estado.pendiente = true;
      await _montar(t, b.aviso());
      final NavigatorState navegador = t.state(find.byType(Navigator));
      unawaited(navegador
          .push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('otra')))));
      await t.pumpAndSettle();
      b.estado.pendiente = false;
      navegador.pop();
      await t.pumpAndSettle();

      expect(find.textContaining('Conviene sincronizar primero'), findsNothing);
    });

    testWidgets('si no se puede revisar, lo dice y deja reintentar', (WidgetTester t) async {
      final _Banco b = await _banco();
      b.estado.falla = true;
      await _montar(t, b.aviso());
      expect(find.textContaining('No se pudo revisar si falta sincronizar'), findsOneWidget);

      b.estado
        ..falla = false
        ..pendiente = true;
      await _tocar(t, 'Reintentar');
      expect(find.textContaining('Conviene sincronizar primero'), findsOneWidget);
    });
  });

  testWidgets('la instalación ofrece restaurar o seguir como equipo nuevo', (WidgetTester t) async {
    final List<String> elegido = <String>[];
    await _montar(
        t,
        EleccionDeInstalacion(
          alRestaurar: () => elegido.add('restaurar'),
          alSerNuevo: () => elegido.add('nuevo'),
        ));
    await _tocar(t, 'Restaurar un respaldo');
    await _tocar(t, 'Es un equipo nuevo');

    expect(elegido, <String>['restaurar', 'nuevo']);
  });

  group('en 320x568, con la letra al doble', () {
    testWidgets('Respaldos entra y todo se puede tocar', (WidgetTester t) async {
      _telefonoChico(t);
      final _Banco b = await _banco();
      await _montar(t, b.respaldos());
      await _tocar(t, 'Poner el último número entregado');

      expect(find.text('Último número'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('sacar un respaldo, con el teclado abierto', (WidgetTester t) async {
      _telefonoChico(t, teclado: true);
      final _Banco b = await _banco();
      await _montar(t, b.respaldos());
      await _tocar(t, 'Sacar un respaldo');
      await _confirmarContrasena(t);

      expect(find.textContaining('El respaldo quedó guardado'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('restaurar, con el teclado abierto', (WidgetTester t) async {
      _telefonoChico(t, teclado: true);
      final _Banco b = await _banco(conPropietario: false);
      await b.ponerArchivo();
      await _montar(t, b.restauracion());
      await _hastaLaConfirmacion(t);
      await _tocar(t, 'Sí, restaurar');
      await _tocar(t, 'Continuar');

      expect(b.restaurador.puestos, hasLength(1));
      expect(t.takeException(), isNull);
    });

    testWidgets('el último número y su confirmación, con el teclado abierto',
        (WidgetTester t) async {
      _telefonoChico(t, teclado: true);
      final _Banco b = await _banco();
      await _montar(t, b.numeracion());
      await t.ensureVisible(find.byKey(const Key('ultimo_factura')));
      await t.enterText(find.byKey(const Key('ultimo_factura')), '8500');
      await _tocar(t, 'Guardar');
      await _confirmarContrasena(t);
      await _tocar(t, 'Sí, es correcto');

      expect(b.secuencias.ultimo[SerieDeNumeracion.facturas], 8500);
      expect(t.takeException(), isNull);
    });

    testWidgets('el aviso del inicio', (WidgetTester t) async {
      _telefonoChico(t);
      final _Banco b = await _banco();
      b.estado.pendiente = true;
      await _montar(t, b.aviso());
      await t.ensureVisible(find.text('Este equipo nunca se había usado'));

      expect(t.takeException(), isNull);
    });
  });

  for (final String como in <String>['volver', 'el botón de inicio', '«Terminar»']) {
    testWidgets('numeración: con un número escrito, $como pregunta antes',
        (WidgetTester t) async {
      final _Banco b = await _banco();
      await _abrirNumeracion(t, b);
      final Finder campo = find.byKey(Key('ultimo_${SerieDeNumeracion.facturas.clave}'));
      await t.enterText(campo, '8100');
      await t.pump();
      Future<void> salir() async {
        switch (como) {
          case 'volver':
            await t.binding.handlePopRoute();
          case 'el botón de inicio':
            await t.tap(find.byTooltip('Ir al inicio'));
          default:
            await t.ensureVisible(find.text('Terminar'));
            await t.tap(find.text('Terminar'));
        }
        await t.pumpAndSettle();
      }

      await salir();
      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
      await _tocar(t, 'Seguir aquí');
      expect(t.widget<TextField>(campo).controller!.text, '8100');

      await salir();
      await _tocar(t, 'Salir');
      expect(find.text('abrir'), findsOneWidget);
      expect(campo, findsNothing);
    });
  }
}
