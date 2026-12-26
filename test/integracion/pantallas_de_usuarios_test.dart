import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/entrada/comunes_de_usuarios.dart';
import 'package:fertelotrae/adaptadores/entrada/dialogo_de_contrasena.dart';
import 'package:fertelotrae/adaptadores/entrada/entrega_de_recuperacion.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_primera_contrasena.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_cambiar_contrasena.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_recuperacion.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_usuarios.dart';
import 'package:fertelotrae/adaptadores/entrada/sin_capturas.dart';
import 'package:fertelotrae/adaptadores/salida/sistema/bloqueo_de_capturas.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/activar_ingreso_con_el_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/estado_de_ingreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/verificar_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_recuperacion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/dispositivo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/contrasena_de_recuperacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/ingreso_con_el_equipo.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/recuperacion.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario_inicial.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/equipo_de_prueba.dart';
import 'deshacer.dart';

/// Un repositorio que falla al escribir las veces que se le pida.
class _UsuariosQueFallan extends RepositorioUsuariosEnMemoria {
  int fallosAlCrear = 0;

  /// Retiene el alta hasta que la prueba la suelte.
  Completer<void>? puertaAlCrear;

  @override
  Future<void> crear(Usuario usuario, UnidadDeTrabajo uow) async {
    await puertaAlCrear?.future;
    if (fallosAlCrear > 0) {
      fallosAlCrear--;
      throw StateError('SQLITE_FULL: texto crudo que nadie tiene que ver');
    }
    return super.crear(usuario, uow);
  }
}

/// Cuenta las derivaciones y las puede retener.
class _Derivador extends DerivadorContado {
  Completer<void>? puerta;

  /// Falla la próxima derivación, una sola vez.
  bool fallaLaProxima = false;

  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) async {
    if (fallaLaProxima) {
      fallaLaProxima = false;
      throw StateError('sin memoria para derivar');
    }
    final List<int> derivada =
        await super.derivar(contrasena: contrasena, sal: sal, parametros: parametros);
    await puerta?.future;
    return derivada;
  }
}

/// La recuperación, que falla al reemplazar con lo que se le ponga, una sola vez.
class _RecuperacionesQueFallan extends RepositorioRecuperacionEnMemoria {
  Object? fallaAlReemplazar;

  /// Retiene el guardado hasta que la prueba lo suelte.
  Completer<void>? puertaAlReemplazar;

  bool fallaAlLeer = false;

  @override
  Future<Recuperacion?> vigente() {
    if (fallaAlLeer) {
      throw StateError('database is locked');
    }
    return super.vigente();
  }

  @override
  Future<void> reemplazar({
    required List<int> hashLeido,
    required Recuperacion nueva,
    required UnidadDeTrabajo uow,
  }) async {
    await puertaAlReemplazar?.future;
    final Object? falla = fallaAlReemplazar;
    if (falla != null) {
      fallaAlReemplazar = null;
      throw falla;
    }
    return super.reemplazar(hashLeido: hashLeido, nueva: nueva, uow: uow);
  }
}

/// Abre [pantalla] de una vez y dice con qué volvió.
class _Abre extends StatefulWidget {
  const _Abre(this.pantalla, this.alVolver);

  final WidgetBuilder pantalla;
  final void Function(PrimeraContrasena? puesta) alVolver;

  @override
  State<_Abre> createState() => _AbreState();
}

class _AbreState extends State<_Abre> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async => widget.alVolver(
        await Navigator.of(context)
            .push(MaterialPageRoute<PrimeraContrasena>(builder: widget.pantalla))));
  }

  @override
  Widget build(BuildContext context) => const Scaffold();
}

class _Mundo {
  _Mundo() {
    equipo = EquipoDePrueba(
      usuarios: usuarios,
      recuperaciones: recuperaciones,
      bitacora: bitacora,
      motor: MotorEnMemoria(),
      derivador: derivador,
    );
    control = ControlDeAcceso(
      repositorioUsuarios: usuarios,
      segundoFactor: segundoFactor,
      bitacora: bitacora,
      reloj: equipo.reloj,
      identificadores: GeneradorEnSecuencia(1000),

      autenticacion: Autenticacion(DerivadorFalso()),
    );
  }

  final _UsuariosQueFallan usuarios = _UsuariosQueFallan();
  final _RecuperacionesQueFallan recuperaciones = _RecuperacionesQueFallan();
  final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
  final _Derivador derivador = _Derivador();

  final SegundoFactorFalso segundoFactor =
      SegundoFactorFalso(ResultadoSegundoFactor.noConfigurado);
  late final EquipoDePrueba equipo;
  late final ControlDeAcceso control;

  int terminados = 0;

  /// Cuántos están pidiendo que no se pueda capturar la pantalla.
  int sinCapturas = 0;
  Completer<void>? puertaDeCapturas;
  bool fallanLasCapturas = false;

  Future<void> bloquearCapturas(bool bloquear) async {
    sinCapturas += bloquear ? 1 : -1;
    if (fallanLasCapturas) {
      throw PlatformException(code: 'sin-canal');
    }
    await puertaDeCapturas?.future;
  }
  String? aviso;

  String? elegida;
  bool elEquipoPuede = false;

  /// Detiene la pregunta de qué equipo es, que se hace ya guardado el usuario.
  Completer<void>? puertaDelEquipo;
  final RepositorioIngresoEnMemoria ingreso = RepositorioIngresoEnMemoria();
  final SegundoFactorFalso huella = SegundoFactorFalso(ResultadoSegundoFactor.concedido);

  /// Encima de otra, que es la que recibe cómo terminó.
  Widget primeraVez({
    UsuarioInicial quien = UsuarioInicial.propietario,
    String? inicial,
    EquipoDelNegocio en = EquipoDelNegocio.computadora,
  }) => _Abre(
        (_) => PantallaDePrimeraContrasena(
          quien: quien,
          inicial: inicial ?? quien.contrasena,
          preparar: equipo.preparar,
          crearPropietario: equipo.crearPropietario,
          estrenarColaboradora: equipo.estrenar,
          estado: EstadoDeIngreso(
            ingreso: ingreso,
            usuarios: usuarios,
            segundoFactor: huella..sePuede = elEquipoPuede,
          ),
          activar: ActivarIngresoConElEquipo(
            ingreso: ingreso,
            usuarios: usuarios,
            comprobar: equipo.comprobar,
            segundoFactor: huella,
            bitacora: bitacora,
            ejecutor: EjecutorDeTransacciones(MotorEnMemoria()),
            reloj: equipo.reloj,
            identificadores: GeneradorEnSecuencia(5000),
          ),
          equipo: () async {
            await puertaDelEquipo?.future;
            return Dispositivo(id: 'eq', equipo: en, bloque: en.bloque);
          },
          bloquearCapturas: bloquearCapturas,
        ),
        (PrimeraContrasena? puesta) {
          terminados++;
          aviso = puesta?.aviso;
          elegida = puesta?.contrasena;
        },
      );

  Widget recuperacion() => PantallaDeRecuperacion(
        verificar: equipo.verificar,
        preparar: equipo.preparar,
        recuperar: equipo.recuperar,
        bloquearCapturas: bloquearCapturas,
      );

  Widget usuariosDe(Sesion sesion, {Future<String?> Function()? nombre}) => PantallaDeUsuarios(
        sesion: sesion,
        controlDeAcceso: control,
        nombreDeLaColaboradora: nombre ??
            () async => (await usuarios.porId(PersonaDelNegocio.colaboradora.id))?.nombre,
        crear: equipo.crearColaboradora,
        cambiarContrasena: equipo.cambiarContrasena,
        preparar: equipo.preparar,
        renovar: equipo.renovar,
        bloquearCapturas: bloquearCapturas,
      );
}

Sesion get _rafael => Sesion(idUsuario: idDeRafael, nombre: 'Rafael', rol: Rol.propietario);
final Sesion _gabriela = Sesion(
    idUsuario: PersonaDelNegocio.colaboradora.id, nombre: 'Gabriela', rol: Rol.colaboradora);

Future<void> _montar(WidgetTester t, Widget pantalla) async {
  await t.pumpWidget(MaterialApp(home: pantalla));
  await t.pumpAndSettle();
}

Future<void> _escribir(WidgetTester t, String campo, String texto) async {
  expect(find.byKey(Key(campo)), findsOneWidget);
  await t.ensureVisible(find.byKey(Key(campo)));
  await t.enterText(find.byKey(Key(campo)), texto);
}

Future<void> _tocar(WidgetTester t, String texto) async {
  expect(find.text(texto), findsOneWidget);
  await t.ensureVisible(find.text(texto));
  await t.pumpAndSettle();
  await t.tap(find.text(texto));
  await t.pumpAndSettle();
}

/// Dos toques seguidos, sin que la pantalla llegue a dibujarse entre uno y otro y con la primera
/// operación todavía en curso.
Future<void> _dosToques(WidgetTester t, _Mundo mundo, String texto) async {
  expect(find.text(texto), findsOneWidget);
  await t.ensureVisible(find.text(texto));
  await t.pumpAndSettle();
  final Completer<void> puerta = Completer<void>();
  mundo.derivador.puerta = puerta;
  await t.tap(find.text(texto));
  await t.tap(find.text(texto));
  await t.pump();

  expect(
    t.widgetList<Aviso>(find.byType(Aviso)).map((Aviso a) => a.mensaje),
    everyElement(isNull),
  );
  puerta.complete();
  mundo.derivador.puerta = null;
  await t.pumpAndSettle();
}

const String _pideContrasena =
    'Escriba la contraseña del propietario para administrar los usuarios.';

/// Escribe la contraseña del propietario en el diálogo que la pide.
Future<void> _confirmarIdentidad(WidgetTester t) async {
  expect(find.text(_pideContrasena), findsOneWidget);
  await t.enterText(
      _campoDelDialogo, contrasenaDeRafael);
  await _tocar(t, 'Confirmar');
}

/// Toca [boton] y se identifica como el propietario.
Future<void> _comoPropietario(WidgetTester t, String boton) async {
  await _tocar(t, boton);
  await _confirmarIdentidad(t);
}

/// Toca [boton] y cierra el diálogo sin identificarse.
Future<void> _sinIdentificarse(WidgetTester t, String boton) async {
  await _tocar(t, boton);
  await _tocar(t, 'Cancelar');
}

String _mostrada(WidgetTester t) {
  expect(find.byKey(const Key('contrasena-de-recuperacion')), findsOneWidget);
  return t.widget<Text>(find.byKey(const Key('contrasena-de-recuperacion'))).data!;
}

Future<void> _confirmarAnotada(WidgetTester t) async {
  await _escribir(t, 'ultimo-grupo', _mostrada(t).split('-').last);
  await _tocar(t, 'Ya la anoté');
}

Future<void> _llenarPropietario(WidgetTester t,
    {String? nombre,
    String contrasena = contrasenaDeRafael,
    String? repetida}) async {
  if (nombre != null) {
    await _escribir(t, 'nombre', nombre);
  }
  await _escribir(t, 'contrasena', contrasena);
  await _escribir(t, 'repetida', repetida ?? contrasena);
}

Future<bool> _sirve(_Mundo mundo, String escrita) async =>
    await mundo.equipo.verificar.ejecutar(escrita) is RecuperacionVerificada;

TextField _campo(WidgetTester t, String clave) {
  expect(find.byKey(Key(clave)), findsOneWidget);
  return t.widget<TextField>(find.descendant(
      of: find.byKey(Key(clave)), matching: find.byType(TextField), matchRoot: true));
}

bool _todosOcultos(WidgetTester t, List<String> claves) =>
    claves.every((String clave) => _campo(t, clave).obscureText);

String _textoDe(WidgetTester t, String clave) => _campo(t, clave).controller!.text;

/// Ninguno le avisa nada al servicio de autocompletar del teléfono.
bool _sinAutocompletar(WidgetTester t, List<String> claves) =>
    claves.every((String clave) => _campo(t, clave).autofillHints == null);

/// Una pantalla de [ancho] por [alto], con el teclado ocupando [teclado] desde abajo.
void _telefono(WidgetTester t, double ancho, double alto, {double teclado = 0}) {
  t.view.physicalSize = Size(ancho * 3, alto * 3);
  t.view.devicePixelRatio = 3;
  t.view.viewInsets = FakeViewPadding(bottom: teclado * 3);
  addTearDown(t.view.reset);
}

/// [texto] está entero dentro de lo que se ve.
void _seVe(WidgetTester t, String texto, {double teclado = 0}) {
  expect(find.text(texto), findsOneWidget);
  final Rect donde = t.getRect(find.text(texto));
  final double alto = t.view.physicalSize.height / t.view.devicePixelRatio;
  final double barra =
      find.byType(AppBar).evaluate().isEmpty ? 0 : t.getRect(find.byType(AppBar)).bottom;
  expect(donde.top, greaterThanOrEqualTo(barra), reason: texto);
  expect(donde.bottom, lessThanOrEqualTo(alto - teclado), reason: texto);
}

/// Monta [pantalla] encima de otra, para que «atrás» tenga a dónde ir.
Future<void> _montarEncima(WidgetTester t, Widget pantalla) async {
  await _montar(
    t,
    Builder(
      builder: (BuildContext context) => TextButton(
        onPressed: () =>
            Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => pantalla)),
        child: const Text('abrir'),
      ),
    ),
  );
  await _tocar(t, 'abrir');
}

Future<void> _atras(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await t.pumpAndSettle();
}

final Finder _campoDelDialogo =
    find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField));

void main() {
  group('la primera contraseña', () {
    testWidgets('corta, distinta o una de las iniciales se dice antes de guardar',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await _montar(t, mundo.primeraVez());

      for (final UsuarioInicial inicial in UsuarioInicial.todos) {
        await _llenarPropietario(t, contrasena: inicial.contrasena);
        await _tocar(t, 'Continuar');
        expect(find.text('Esa es una contraseña inicial y está en el manual. Elija otra.'),
            findsOneWidget);
      }

      await _llenarPropietario(t, contrasena: 'siete77');
      await _tocar(t, 'Continuar');
      expect(find.text('La contraseña debe tener al menos 8 caracteres.'), findsOneWidget);

      await _llenarPropietario(t, repetida: 'otra cosa distinta');
      await _tocar(t, 'Continuar');
      expect(find.text('Las dos contraseñas no coinciden.'), findsOneWidget);

      expect(find.byKey(const Key('contrasena-de-recuperacion')), findsNothing);
      expect(mundo.derivador.veces, 0);
    });

    testWidgets('las contraseñas se escriben ocultas', (WidgetTester t) async {
      await _montar(t, _Mundo().primeraVez());

      expect(_todosOcultos(t, <String>['contrasena', 'repetida']), isTrue);
      expect(_sinAutocompletar(t, <String>['contrasena', 'repetida']), isTrue);
    });

    testWidgets('muestra la de recuperación y todavía no guardó nada',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await _montar(t, mundo.primeraVez());

      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');

      expect(_mostrada(t), matches(RegExp(r'^[0-9A-Z]{4}(-[0-9A-Z]{4}){3}$')));
      expect(find.text('Si toca Volver, esta deja de valer y se le dará otra.'), findsOneWidget);
      expect(_sinAutocompletar(t, <String>['ultimo-grupo']), isTrue);

      expect(find.byType(SelectableText), findsNothing);
      expect(await mundo.usuarios.cantidad(), 0);
      expect(mundo.recuperaciones.actual, isNull);
      expect(mundo.bitacora.asientos, isEmpty);
      expect(mundo.terminados, 0);
    });

    testWidgets('con otro último grupo no guarda, y lo dice', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await _montar(t, mundo.primeraVez());
      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');

      final String ultimo = _mostrada(t).split('-').last;
      await _escribir(t, 'ultimo-grupo', ultimo == 'AAAA' ? 'BBBB' : 'AAAA');
      await _tocar(t, 'Ya la anoté');

      expect(find.text('Ese no es el último grupo. Revise lo que anotó.'), findsOneWidget);
      expect(await mundo.usuarios.cantidad(), 0);
    });

    testWidgets('al confirmar guarda al propietario y la recuperación que mostró',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await _montar(t, mundo.primeraVez());
      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      final String mostrada = _mostrada(t);

      await _confirmarAnotada(t);

      expect(mundo.terminados, 1);
      expect(mundo.elegida, contrasenaDeRafael);
      expect(await mundo.equipo.entra('Rafael', contrasenaDeRafael), isTrue);
      expect(await _sirve(mundo, mostrada), isTrue);
    });

    testWidgets('volver desde la recuperación, con el botón o con el del sistema, no guarda nada',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await _montar(t, mundo.primeraVez());

      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      await _tocar(t, 'Volver');
      expect(find.byKey(const Key('contrasena-de-recuperacion')), findsNothing);

      expect(_textoDe(t, 'contrasena'), isEmpty);
      expect(_textoDe(t, 'repetida'), isEmpty);

      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('contrasena-de-recuperacion')), findsNothing);
      expect(find.byKey(const Key('contrasena')), findsOneWidget);

      expect(await mundo.usuarios.cantidad(), 0);
      expect(mundo.recuperaciones.actual, isNull);
    });

    testWidgets('dos toques en cada botón, un solo trabajo y un solo usuario',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await _montar(t, mundo.primeraVez());
      await _llenarPropietario(t);

      await _dosToques(t, mundo, 'Continuar');
      expect(mundo.derivador.veces, 1, reason: 'una sola recuperación preparada');

      await _escribir(t, 'ultimo-grupo', _mostrada(t).split('-').last);
      await _dosToques(t, mundo, 'Ya la anoté');

      expect(mundo.derivador.veces, 2, reason: 'una sola alta');
      expect(await mundo.usuarios.cantidad(), 1);
      expect(mundo.bitacora.asientos, hasLength(1));
      expect(mundo.terminados, 1);
    });

    testWidgets('un fallo al guardar se dice sin detalles técnicos y se puede reintentar',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo()..usuarios.fallosAlCrear = 1;
      await _montar(t, mundo.primeraVez());
      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');

      await _confirmarAnotada(t);

      expect(find.text('No se pudo guardar. Intente de nuevo.'), findsOneWidget);
      expect(find.textContaining('SQLITE'), findsNothing);
      expect(mundo.terminados, 0);

      await _tocar(t, 'Ya la anoté');
      expect(mundo.terminados, 1);
    });

    testWidgets('si el equipo ya tenía usuarios, sigue al ingreso y avisa que el papel no sirve',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await mundo.equipo.conPropietario();
      await _montar(t, mundo.primeraVez());

      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      await _confirmarAnotada(t);

      expect(mundo.terminados, 1);
      expect(mundo.elegida, isNull);
      expect(mundo.aviso,
          'Este equipo ya tenía un usuario, así que no se guardó nada. La contraseña de '
          'recuperación que acaba de anotar no sirve: rompa ese papel.');
      expect(await mundo.usuarios.cantidad(), 1);
    });

    testWidgets('el error queda a la vista con el teclado abierto', (WidgetTester t) async {
      _telefono(t, 320, 568, teclado: 260);
      await _montar(t, _Mundo().primeraVez());
      await _llenarPropietario(t, contrasena: 'corta');

      await _tocar(t, 'Continuar');

      _seVe(t, 'La contraseña debe tener al menos 8 caracteres.', teclado: 260);
    });
  });

  group('la primera vez', () {
    testWidgets('a quien entra se le dice por su nombre, y no se le pide otro', (WidgetTester t) async {
      await _montar(t, _Mundo().primeraVez());

      expect(find.text('Hola, Rafael'), findsOneWidget);
      expect(find.byKey(const Key('nombre')), findsNothing);
    });

    testWidgets('la colaboradora pone la suya, y no recibe una de recuperación',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo()..usuarios.altaDelPropietarioEn = momentoDePrueba;
      final String recuperacion = await mundo.equipo.conPropietario();
      await _montar(t, mundo.primeraVez(quien: UsuarioInicial.colaboradora));

      await _llenarPropietario(t, contrasena: contrasenaDeGabriela);
      await _tocar(t, 'Continuar');

      expect(mundo.terminados, 1);
      expect(mundo.elegida, contrasenaDeGabriela);
      expect(await mundo.equipo.entra('Gabriela', contrasenaDeGabriela), isTrue);
      expect(await _sirve(mundo, recuperacion), isTrue, reason: 'la de Rafael no cambió');
    });

    testWidgets('si a la colaboradora se le venció mientras la escribía, vuelve y se le dice',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await mundo.equipo.conPropietario();
      await _montar(t, mundo.primeraVez(quien: UsuarioInicial.colaboradora));

      await _llenarPropietario(t, contrasena: contrasenaDeGabriela);
      await _tocar(t, 'Continuar');

      expect(mundo.elegida, isNull);
      expect(mundo.aviso,
          'La contraseña inicial ya no sirve en este equipo. Pídale otra a Rafael.');
      expect(await mundo.usuarios.cantidad(), 1);
    });

    testWidgets('«atrás» sin poner una no guarda nada', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await _montar(t, mundo.primeraVez());

      await _atras(t);

      expect(mundo.terminados, 1);
      expect(mundo.elegida, isNull);
      expect(await mundo.usuarios.cantidad(), 0);
    });

    /// Pone la contraseña y llega a donde se ofrece la huella.
    Future<_Mundo> ofrecida(WidgetTester t) async {
      final _Mundo mundo = _Mundo()..elEquipoPuede = true;
      await _montar(t, mundo.primeraVez());
      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      await _confirmarAnotada(t);
      expect(find.textContaining('¿Quiere entrar en este equipo con su huella'), findsOneWidget);
      expect(find.text('Quien pueda desbloquear este equipo podrá entrar con su usuario.'), findsOneWidget);
      expect(find.textContaining('También podría anular'), findsOneWidget);
      expect(mundo.terminados, 0);
      return mundo;
    }

    testWidgets('se activa la huella ahí mismo', (WidgetTester t) async {
      final _Mundo mundo = await ofrecida(t);

      await _tocar(t, 'Activar');

      expect(mundo.elegida, contrasenaDeRafael);
      expect(mundo.ingreso.conElEquipo?.idUsuario, idDeRafael);
    });

    testWidgets('o se deja para después, con el botón o con «atrás»', (WidgetTester t) async {
      for (final bool conElBoton in <bool>[true, false]) {
        final _Mundo mundo = await ofrecida(t);

        conElBoton ? await _tocar(t, 'Después') : await _atras(t);

        expect(mundo.elegida, contrasenaDeRafael);
        expect(mundo.ingreso.conElEquipo, isNull);
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('dos toques en «Activar» o en «Después» cuentan una vez', (WidgetTester t) async {
      final _Mundo activando = await ofrecida(t);
      await _dosToques(t, activando, 'Activar');
      expect(activando.huella.vecesSolicitado, 1);
      expect(activando.terminados, 1);
      await t.pumpWidget(const SizedBox());

      final _Mundo despues = await ofrecida(t);
      await _dosToques(t, despues, 'Después');
      expect(despues.terminados, 1);
      expect(find.byType(_Abre), findsOneWidget, reason: 'la de abajo sigue');
    });

    testWidgets('«atrás» mientras se guarda no vuelve al formulario', (WidgetTester t) async {
      final _Mundo mundo = _Mundo()
        ..elEquipoPuede = true
        ..puertaDelEquipo = Completer<void>();
      await _montar(t, mundo.primeraVez());
      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      await _confirmarAnotada(t);
      expect(await mundo.usuarios.cantidad(), 1);

      await _atras(t);
      expect(find.byKey(const Key('contrasena')), findsNothing);
      mundo.puertaDelEquipo!.complete();
      await t.pumpAndSettle();
      await _tocar(t, 'Después');

      expect(mundo.elegida, contrasenaDeRafael);
    });

    testWidgets('«atrás» mientras se prepara tampoco sale', (WidgetTester t) async {
      final _Mundo mundo = _Mundo()..usuarios.altaDelPropietarioEn = momentoDePrueba;
      await mundo.equipo.conPropietario();
      await _montar(t, mundo.primeraVez(quien: UsuarioInicial.colaboradora));
      await _llenarPropietario(t, contrasena: contrasenaDeGabriela);
      await t.pumpAndSettle();
      final Completer<void> puerta = mundo.derivador.puerta = Completer<void>();
      await t.tap(find.text('Continuar'));
      await t.pump();

      await _atras(t);
      expect(mundo.terminados, 0);
      puerta.complete();
      await t.pumpAndSettle();

      expect(mundo.elegida, contrasenaDeGabriela);
    });

    testWidgets('si el equipo no confirma, lo dice y se puede seguir', (WidgetTester t) async {
      final _Mundo mundo = await ofrecida(t);
      mundo.huella.respuesta = ResultadoSegundoFactor.negado;

      await _tocar(t, 'Activar');

      expect(find.text('No se activó. Puede intentar de nuevo o dejarlo para después.'),
          findsOneWidget);
      await _tocar(t, 'Después');
      expect(mundo.elegida, contrasenaDeRafael);
    });

    testWidgets('en el celular del otro no se le ofrece, y en el propio sí', (WidgetTester t) async {
      for (final (EquipoDelNegocio en, UsuarioInicial quien, bool ofrece)
          in <(EquipoDelNegocio, UsuarioInicial, bool)>[
        (EquipoDelNegocio.celularGabriela, UsuarioInicial.propietario, false),
        (EquipoDelNegocio.celularRafael, UsuarioInicial.propietario, true),
        (EquipoDelNegocio.celularRafael, UsuarioInicial.colaboradora, false),
        (EquipoDelNegocio.celularGabriela, UsuarioInicial.colaboradora, true),
      ]) {
        final _Mundo mundo = _Mundo()
          ..elEquipoPuede = true
          ..usuarios.altaDelPropietarioEn = momentoDePrueba;
        final bool esRafael = quien == UsuarioInicial.propietario;
        if (!esRafael) {
          await mundo.equipo.conPropietario();
        }
        await _montar(t, mundo.primeraVez(quien: quien, en: en));
        await _llenarPropietario(t);
        await _tocar(t, 'Continuar');
        if (esRafael) {
          await _confirmarAnotada(t);
        }

        expect(find.text('Activar'), ofrece ? findsOneWidget : findsNothing, reason: '$en $quien');
        expect(mundo.terminados, ofrece ? 0 : 1);
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('si ya la usa otra persona, no se le ofrece', (WidgetTester t) async {
      final _Mundo mundo = _Mundo()
        ..elEquipoPuede = true
        ..usuarios.altaDelPropietarioEn = momentoDePrueba;
      await mundo.equipo.conPropietario();
      mundo.ingreso.conElEquipo =
          IngresoConElEquipo(idUsuario: idDeRafael, contrasenaEn: momentoDePrueba);
      await _montar(t, mundo.primeraVez(quien: UsuarioInicial.colaboradora));

      await _llenarPropietario(t, contrasena: contrasenaDeGabriela);
      await _tocar(t, 'Continuar');

      expect(mundo.elegida, contrasenaDeGabriela);
    });
  });

  group('cambiar la propia', () {
    const String otra = 'sandalias rojas';

    Future<_Mundo> montada(WidgetTester t, Sesion sesion) async {
      final _Mundo mundo = _Mundo();
      await mundo.equipo.conPropietario();
      await mundo.equipo.conColaboradora();
      await _montarEncima(
          t, PantallaDeCambiarContrasena(sesion: sesion, cambiar: mundo.equipo.cambiarLaMia));
      return mundo;
    }

    Future<void> cambiar(WidgetTester t, String actual, String nueva) async {
      await _escribir(t, 'actual', actual);
      await _llenarPropietario(t, contrasena: nueva);
      await t.pumpAndSettle();
      await _tocar(t, 'Cambiar');
    }

    for (final (Sesion sesion, String actual, String ajena) in <(Sesion, String, String)>[
      (_rafael, contrasenaDeRafael, contrasenaDeGabriela),
      (_gabriela, contrasenaDeGabriela, contrasenaDeRafael),
    ]) {
      testWidgets('${sesion.nombre} cambia la suya y no la de la otra persona',
          (WidgetTester t) async {
        final _Mundo mundo = await montada(t, sesion);
        expect(_todosOcultos(t, <String>['actual', 'contrasena', 'repetida']), isTrue);

        await cambiar(t, actual, otra);

        expect(find.textContaining('Su contraseña quedó cambiada.'), findsOneWidget);
        expect(_textoDe(t, 'actual') + _textoDe(t, 'contrasena'), isEmpty);
        expect(await mundo.equipo.entra(sesion.nombre, otra), isTrue);
        expect(await mundo.equipo.entra(sesion.nombre, actual), isFalse);
        expect(await mundo.equipo.entra(sesion == _gabriela ? 'Rafael' : 'Gabriela', ajena), isTrue);
      });
    }

    testWidgets('con la de ahora equivocada no cambia nada, y al quinto intento hay que esperar',
        (WidgetTester t) async {
      final _Mundo mundo = await montada(t, _gabriela);

      for (int i = 0; i < 5; i++) {
        await cambiar(t, 'no es esa', otra);
      }
      await cambiar(t, contrasenaDeGabriela, otra);

      expect(find.textContaining('Demasiados intentos. Espere '), findsOneWidget);
      mundo.equipo.reloj.ahora = momentoDePrueba.add(const Duration(minutes: 5));
      expect(await mundo.equipo.entra('Gabriela', contrasenaDeGabriela), isTrue);
    });

    testWidgets('mientras se cambia no se puede salir', (WidgetTester t) async {
      final _Mundo mundo = await montada(t, _rafael);
      await _escribir(t, 'actual', contrasenaDeRafael);
      await _llenarPropietario(t, contrasena: otra);
      await t.ensureVisible(find.text('Cambiar'));
      await t.pumpAndSettle();
      final Completer<void> puerta = mundo.derivador.puerta = Completer<void>();
      await t.tap(find.text('Cambiar'));
      await t.pump();

      await _atras(t);
      expect(find.byType(PantallaDeCambiarContrasena), findsOneWidget);
      puerta.complete();
      await t.pumpAndSettle();

      expect(find.textContaining('Su contraseña quedó cambiada.'), findsOneWidget);
    });

    testWidgets('lo que falta se dice sin comprobar nada', (WidgetTester t) async {
      final _Mundo mundo = await montada(t, _rafael);
      final int antes = mundo.derivador.veces;

      for (final (String actual, String nueva, String dicho) in <(String, String, String)>[
        ('', otra, 'Escriba la contraseña que tiene ahora.'),
        (otra, otra, 'La nueva es igual a la que tiene ahora.'),
        (contrasenaDeRafael, 'corta', 'La contraseña debe tener al menos 8 caracteres.'),
        (
          contrasenaDeRafael,
          'Primera-Entrada',
          'Esa es una contraseña inicial y está en el manual. Elija otra.'
        ),
      ]) {
        await cambiar(t, actual, nueva);
        expect(find.text(dicho), findsOneWidget);
      }

      expect(mundo.derivador.veces, antes);
    });

    testWidgets('a 320x568 con teclado, el aviso queda a la vista', (WidgetTester t) async {
      _telefono(t, 320, 568, teclado: 260);
      await montada(t, _rafael);

      await cambiar(t, 'no es esa', otra);

      _seVe(t, 'La contraseña que tiene ahora no es esa. No se cambió nada.', teclado: 260);
      expect(t.takeException(), isNull);
    });
  });

  group('recuperar el acceso', () {
    Future<(_Mundo, String)> montado(WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      final String recuperacion = await mundo.equipo.conPropietario();
      await _montar(t, mundo.recuperacion());
      return (mundo, recuperacion);
    }

    Future<void> verificar(WidgetTester t, String escrita) async {
      await _escribir(t, 'recuperacion', escrita);
      await _tocar(t, 'Verificar');
    }

    testWidgets('a la colaboradora le dice que se la pida al propietario, y no nombra a nadie',
        (WidgetTester t) async {
      await montado(t);

      expect(
        find.text('Si usted es la colaboradora, pídale al propietario que le defina otra '
            'contraseña.'),
        findsOneWidget,
      );
      expect(find.textContaining('Rafael'), findsNothing);
      expect(_todosOcultos(t, <String>['recuperacion']), isTrue);
      expect(_sinAutocompletar(t, <String>['recuperacion']), isTrue);
    });

    testWidgets('en blanco no cuenta como intento', (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t);

      await verificar(t, '  ');

      expect(find.text('Escriba la contraseña de recuperación.'), findsOneWidget);
      expect(mundo.recuperaciones.actual!.intentosFallidos, 0);
    });

    testWidgets('con la espera, deshacer no devuelve la de recuperación', (WidgetTester t) async {
      await montado(t);
      final Finder campo = find.byKey(const Key('recuperacion'));
      for (int i = 0; i < 5; i++) {
        await verificar(t, 'AAAA-AAAA-AAAA-AAAA');
      }
      await escribirSecreto(t, campo, 'BBBB-BBBB-BBBB-BBBB');
      await _tocar(t, 'Verificar');
      expect(find.textContaining('Demasiados intentos'), findsOneWidget);

      await sinNadaQueDeshacer(t, campo);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('mal escrita se dice sin nombrar al usuario, y con cinco hay que esperar',
        (WidgetTester t) async {
      await montado(t);

      await verificar(t, 'AAAA-AAAA-AAAA-AAAA');
      expect(
        find.text('Esa no es la contraseña de recuperación de este equipo. Revise el papel e '
            'intente de nuevo.'),
        findsOneWidget,
      );
      expect(find.textContaining('Rafael'), findsNothing);

      expect(_textoDe(t, 'recuperacion'), 'AAAA-AAAA-AAAA-AAAA');

      for (int i = 0; i < 4; i++) {
        await verificar(t, 'AAAA-AAAA-AAAA-AAAA');
      }
      await verificar(t, 'AAAA-AAAA-AAAA-AAAA');
      expect(find.text('Demasiados intentos. Espere 30 segundos antes de volver a probar.'),
          findsOneWidget);
    });

    testWidgets('un equipo sin recuperación lo dice', (WidgetTester t) async {
      await _montar(t, _Mundo().recuperacion());

      await verificar(t, 'AAAA-AAAA-AAAA-AAAA');

      expect(find.text('Este equipo no tiene una contraseña de recuperación.'), findsOneWidget);
    });

    testWidgets('después de verificar dice el usuario, y volver atrás no cambia nada',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      final String recuperacion = await mundo.equipo.conPropietario();
      await _montar(
        t,
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<bool>(builder: (_) => mundo.recuperacion())),
            child: const Text('abrir'),
          ),
        ),
      );
      await _tocar(t, 'abrir');

      await verificar(t, recuperacion);
      expect(find.text('Su usuario es: Rafael'), findsOneWidget);

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      expect(find.byType(PantallaDeRecuperacion), findsNothing);
      expect(await mundo.equipo.entra('Rafael', contrasenaDeRafael), isTrue);
      expect(await _sirve(mundo, recuperacion), isTrue);
    });

    testWidgets('la nueva corta o distinta se dice antes de guardar',
        (WidgetTester t) async {
      final (_Mundo _, String recuperacion) = await montado(t);
      await verificar(t, recuperacion);
      expect(_todosOcultos(t, <String>['contrasena', 'repetida']), isTrue);

      await _escribir(t, 'contrasena', 'corta');
      await _escribir(t, 'repetida', 'corta');
      await _tocar(t, 'Continuar');
      expect(find.text('La contraseña debe tener al menos 8 caracteres.'), findsOneWidget);

      await _escribir(t, 'contrasena', 'una bien larga');
      await _escribir(t, 'repetida', 'una bien larga 2');
      await _tocar(t, 'Continuar');
      expect(find.text('Las dos contraseñas no coinciden.'), findsOneWidget);
    });

    testWidgets('de punta a punta: entra con la nueva y la anterior deja de servir',
        (WidgetTester t) async {
      final (_Mundo mundo, String anterior) = await montado(t);
      await verificar(t, anterior);
      await _escribir(t, 'contrasena', 'mi clave nueva');
      await _escribir(t, 'repetida', 'mi clave nueva');
      await _tocar(t, 'Continuar');
      final String nueva = _mostrada(t);
      expect(nueva, isNot(anterior));

      expect(await mundo.equipo.entra('Rafael', contrasenaDeRafael), isTrue);

      await _confirmarAnotada(t);

      expect(await mundo.equipo.entra('Rafael', 'mi clave nueva'), isTrue);
      expect(await _sirve(mundo, nueva), isTrue);
      expect(await _sirve(mundo, anterior), isFalse);
    });

    testWidgets('dos toques en cada botón, un solo trabajo', (WidgetTester t) async {
      final (_Mundo mundo, String recuperacion) = await montado(t);
      int antes = mundo.derivador.veces;

      await _escribir(t, 'recuperacion', recuperacion);
      await _dosToques(t, mundo, 'Verificar');
      expect(mundo.derivador.veces - antes, 1);

      await _escribir(t, 'contrasena', 'mi clave nueva');
      await _escribir(t, 'repetida', 'mi clave nueva');
      antes = mundo.derivador.veces;
      await _dosToques(t, mundo, 'Continuar');
      expect(mundo.derivador.veces - antes, 1);

      await _escribir(t, 'ultimo-grupo', _mostrada(t).split('-').last);
      antes = mundo.derivador.veces;
      await _dosToques(t, mundo, 'Ya la anoté');
      expect(mundo.derivador.veces - antes, 1);
    });

    Future<void> hastaLaEntrega(WidgetTester t, String recuperacion) async {
      await verificar(t, recuperacion);
      await _escribir(t, 'contrasena', 'mi clave nueva');
      await _escribir(t, 'repetida', 'mi clave nueva');
      await _tocar(t, 'Continuar');
    }

    testWidgets('un fallo al guardar no se toma por éxito, se dice y se puede reintentar',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      final String recuperacion = await mundo.equipo.conPropietario();
      await _montarEncima(t, mundo.recuperacion());
      await hastaLaEntrega(t, recuperacion);
      mundo.recuperaciones.fallaAlReemplazar = StateError('SQLITE_FULL');

      await _confirmarAnotada(t);

      expect(find.byType(PantallaDeRecuperacion), findsOneWidget);
      expect(find.text('No se pudo guardar. Intente de nuevo.'), findsOneWidget);
      expect(find.textContaining('SQLITE'), findsNothing);
      expect(await mundo.equipo.entra('Rafael', contrasenaDeRafael), isTrue);

      await _tocar(t, 'Ya la anoté');
      expect(find.byType(PantallaDeRecuperacion), findsNothing);
      expect(await mundo.equipo.entra('Rafael', 'mi clave nueva'), isTrue);
    });

    testWidgets('«Volver» y «atrás» desde la entrega vuelven a definir la contraseña',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      final String recuperacion = await mundo.equipo.conPropietario();
      await _montarEncima(t, mundo.recuperacion());
      await hastaLaEntrega(t, recuperacion);

      await _tocar(t, 'Volver');
      expect(find.byKey(const Key('contrasena-de-recuperacion')), findsNothing);
      expect(find.text('Su usuario es: Rafael'), findsOneWidget);

      await _escribir(t, 'contrasena', 'mi clave nueva');
      await _escribir(t, 'repetida', 'mi clave nueva');
      await _tocar(t, 'Continuar');
      await _atras(t);
      expect(find.byKey(const Key('contrasena-de-recuperacion')), findsNothing);
      expect(find.text('Su usuario es: Rafael'), findsOneWidget);

      expect(await mundo.equipo.entra('Rafael', contrasenaDeRafael), isTrue);
      expect(await _sirve(mundo, recuperacion), isTrue);
    });

    testWidgets('el error queda a la vista con el teclado abierto', (WidgetTester t) async {
      _telefono(t, 320, 568, teclado: 260);
      await montado(t);

      await verificar(t, 'AAAA-AAAA-AAAA-AAAA');

      _seVe(
        t,
        'Esa no es la contraseña de recuperación de este equipo. Revise el papel e intente de '
        'nuevo.',
        teclado: 260,
      );
    });

    testWidgets('si la de recuperación ya se usó mientras tanto, lo dice y no guarda',
        (WidgetTester t) async {
      final (_Mundo mundo, String recuperacion) = await montado(t);
      await verificar(t, recuperacion);
      await _escribir(t, 'contrasena', 'mi clave nueva');
      await _escribir(t, 'repetida', 'mi clave nueva');
      await _tocar(t, 'Continuar');

      await mundo.equipo.recuperar.ejecutar(
        verificada: await mundo.equipo.verificada(recuperacion),
        contrasena: 'la de otra ventana',
        nueva: await mundo.equipo.preparar.ejecutar(),
      );
      await _confirmarAnotada(t);

      expect(
        find.text('Esa contraseña de recuperación ya se usó o se cambió, así que no se guardó '
            'nada. Empiece de nuevo.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('recuperacion')), findsOneWidget);
      expect(await mundo.equipo.entra('Rafael', 'la de otra ventana'), isTrue);
    });
  });

  group('usuarios', () {
    Future<(_Mundo, String)> montado(WidgetTester t, {bool conColaboradora = false}) async {
      final _Mundo mundo = _Mundo();
      final String recuperacion = await mundo.equipo.conPropietario();
      if (conColaboradora) {
        await mundo.equipo.conColaboradora();
      }
      await _montar(t, mundo.usuariosDe(_rafael));
      return (mundo, recuperacion);
    }

    testWidgets('a la colaboradora la rechaza el núcleo, por rol y sin pedir contraseña',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await mundo.equipo.conPropietario();
      await mundo.equipo.conColaboradora();

      await _montar(t, mundo.usuariosDe(_gabriela));

      expect(find.text('Su rol no permite esta operación'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(mundo.segundoFactor.vecesSolicitado, 0);
    });

    for (final (bool conColaboradora, String boton) in <(bool, String)>[
      (false, 'Crear colaboradora'),
      (true, 'Cambiar su contraseña'),
    ]) {
      testWidgets('$boton: ya vaciada, deshacer no devuelve la contraseña', (WidgetTester t) async {
        await montado(t, conColaboradora: conColaboradora);
        if (!conColaboradora) {
          await _escribir(t, 'nombre', 'Gabriela');
        }
        for (final String clave in <String>['contrasena', 'repetida']) {
          await escribirSecreto(t, find.byKey(Key(clave)), contrasenaDeGabriela);
        }
        await _sinIdentificarse(t, boton);

        for (final String clave in <String>['contrasena', 'repetida']) {
          await sinNadaQueDeshacer(t, find.byKey(Key(clave)));
        }
      }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    }

    testWidgets('crear a la colaboradora pide la contraseña al guardar, y ella entra',
        (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t);
      expect(find.textContaining('Gabriela todavía no ha entrado en este equipo.'), findsOneWidget);
      expect(_textoDe(t, 'nombre'), 'Gabriela');
      expect(_todosOcultos(t, <String>['contrasena', 'repetida']), isTrue);
      expect(_sinAutocompletar(t, <String>['contrasena', 'repetida']), isTrue);

      await _llenarPropietario(t, nombre: 'Gabriela', contrasena: 'corta');
      await _tocar(t, 'Crear colaboradora');
      expect(find.text('La contraseña debe tener al menos 8 caracteres.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);

      await _llenarPropietario(t, nombre: 'Gabriela', contrasena: contrasenaDeGabriela);
      await _comoPropietario(t, 'Crear colaboradora');
      expect(find.text('Se creó el usuario de Gabriela. Ya puede entrar.'), findsOneWidget);
      expect(find.text('Usuario de la colaboradora: Gabriela'), findsOneWidget);
      expect(_textoDe(t, 'contrasena'), isEmpty);
      expect(await mundo.equipo.entra('Gabriela', contrasenaDeGabriela), isTrue);
    });

    testWidgets('dos toques, un solo diálogo y un solo usuario', (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t);
      await _llenarPropietario(t, nombre: 'Gabriela', contrasena: contrasenaDeGabriela);

      await _dosToques(t, mundo, 'Crear colaboradora');

      expect(find.byType(AlertDialog), findsOneWidget);
      await _confirmarIdentidad(t);
      expect(await mundo.usuarios.cantidad(), 2);
    });

    testWidgets('sin confirmar la identidad no se crea nada, y se dice', (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t);
      await _llenarPropietario(t, nombre: 'Gabriela', contrasena: contrasenaDeGabriela);

      await _sinIdentificarse(t, 'Crear colaboradora');

      expect(find.text('No se confirmó la identidad'), findsOneWidget);
      expect(await mundo.usuarios.cantidad(), 1);
    });

    testWidgets('pide la contraseña sin hablar de la huella, y la equivocada no crea',
        (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t);
      await _llenarPropietario(t, nombre: 'Gabriela', contrasena: contrasenaDeGabriela);
      await _tocar(t, 'Crear colaboradora');

      expect(find.text(_pideContrasena), findsOneWidget);
      expect(find.textContaining('huella'), findsNothing);
      final TextField campo =
          t.widget<TextField>(_campoDelDialogo);
      expect(campo.obscureText, isTrue);
      expect(campo.autofillHints, isNull);

      await t.enterText(
          _campoDelDialogo, 'no es esa');
      await _tocar(t, 'Confirmar');

      expect(find.text('La contraseña no es correcta'), findsOneWidget);
      expect(await mundo.usuarios.cantidad(), 1);
    });

    testWidgets('fuera de Usuarios, el diálogo sigue diciendo que faltó la huella',
        (WidgetTester t) async {
      await _montar(
        t,
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => pedirContrasenaDelPropietario(context, motivo: 'anular la factura'),
            child: const Text('abrir'),
          ),
        ),
      );

      await _tocar(t, 'abrir');

      expect(
        find.text('No se confirmó con la huella, el rostro o el PIN. Escriba la contraseña del '
            'propietario para anular la factura.'),
        findsOneWidget,
      );
    });

    testWidgets('un nombre repetido se dice', (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t);
      await _llenarPropietario(t, nombre: 'rafaél', contrasena: contrasenaDeGabriela);

      await _comoPropietario(t, 'Crear colaboradora');

      expect(find.text('Ya hay un usuario que se llama Rafael. Escriba otro nombre.'),
          findsOneWidget);
      expect(await mundo.usuarios.cantidad(), 1);
    });

    testWidgets('un fallo al guardar se dice y se puede reintentar', (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t);
      mundo.usuarios.fallosAlCrear = 1;
      await _llenarPropietario(t, nombre: 'Gabriela', contrasena: contrasenaDeGabriela);
      await _comoPropietario(t, 'Crear colaboradora');
      expect(find.text('No se pudo guardar. Intente de nuevo.'), findsOneWidget);
      expect(find.textContaining('SQLITE'), findsNothing);

      await _llenarPropietario(t, nombre: 'Gabriela', contrasena: contrasenaDeGabriela);
      await _comoPropietario(t, 'Crear colaboradora');
      expect(await mundo.usuarios.cantidad(), 2);
    });

    testWidgets('a la colaboradora que existe se le define otra contraseña',
        (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t, conColaboradora: true);
      expect(find.text('Usuario de la colaboradora: Gabriela'), findsOneWidget);
      expect(find.byKey(const Key('nombre')), findsNothing);

      await _escribir(t, 'contrasena', 'la nueva de ella');
      await _escribir(t, 'repetida', 'la nueva de ella');
      await _dosToques(t, mundo, 'Cambiar su contraseña');

      expect(find.byType(AlertDialog), findsOneWidget);
      await _confirmarIdentidad(t);
      expect(find.text('Se cambió la contraseña de Gabriela.'), findsOneWidget);
      expect(_textoDe(t, 'contrasena'), isEmpty);
      expect(await mundo.equipo.entra('Gabriela', 'la nueva de ella'), isTrue);
    });

    testWidgets('al cambiarla, corta o distinta se dice sin pedir la contraseña',
        (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t, conColaboradora: true);

      Future<void> intentar(String una, String otra) async {
        await _escribir(t, 'contrasena', una);
        await _escribir(t, 'repetida', otra);
        await _tocar(t, 'Cambiar su contraseña');
        expect(find.byType(AlertDialog), findsNothing);
      }

      await intentar('corta', 'corta');
      expect(find.text(problemaDeContrasena('corta', 'corta')!), findsOneWidget);
      await intentar('la nueva de ella', 'otra distinta');
      expect(find.text('Las dos contraseñas no coinciden.'), findsOneWidget);
      expect(await mundo.equipo.entra('Gabriela', 'la nueva de ella'), isFalse);
    });

    testWidgets('el botón de otra contraseña va centrado aunque ocupe dos renglones',
        (WidgetTester t) async {
      await montado(t);

      expect(t.widget<Text>(find.text('Generar otra contraseña de recuperación')).textAlign,
          TextAlign.center);
    });

    testWidgets('otra de recuperación, con la misma entrega que la instalación',
        (WidgetTester t) async {
      final (_Mundo mundo, String anterior) = await montado(t);

      await _comoPropietario(t, 'Generar otra contraseña de recuperación');
      final String nueva = _mostrada(t);

      expect(await _sirve(mundo, anterior), isTrue);

      await _confirmarAnotada(t);

      expect(
        find.text('La nueva contraseña de recuperación quedó guardada. La anterior ya no sirve.'),
        findsOneWidget,
      );
      expect(await _sirve(mundo, nueva), isTrue);
      expect(await _sirve(mundo, anterior), isFalse);
    });

    testWidgets('volver sin confirmar deja la de recuperación anterior', (WidgetTester t) async {
      final (_Mundo mundo, String anterior) = await montado(t);
      await _comoPropietario(t, 'Generar otra contraseña de recuperación');

      expect(find.byTooltip('Ir al inicio'), findsNothing);

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      expect(find.byKey(const Key('contrasena-de-recuperacion')), findsNothing);
      expect(find.byType(PantallaDeUsuarios), findsOneWidget);
      expect(await _sirve(mundo, anterior), isTrue);
    });

    testWidgets('si no puede leer los usuarios lo dice y deja reintentar',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await mundo.equipo.conPropietario();
      int lecturas = 0;
      await _montar(
        t,
        mundo.usuariosDe(_rafael, nombre: () async {
          if (lecturas++ == 0) {
            throw StateError('la base no contestó');
          }
          return null;
        }),
      );
      expect(find.text('No se pudieron revisar los usuarios. Intente de nuevo.'), findsOneWidget);

      await _tocar(t, 'Reintentar');

      expect(find.textContaining('Gabriela todavía no ha entrado'), findsOneWidget);
    });
  });

  group('usuarios · lo escrito no se pierde sin preguntar', () {
    const String secreta = 'otra-contrasena-larga-9';
    for (final (bool conColaboradora, String campo) in <(bool, String)>[
      (false, 'nombre'),
      (false, 'contrasena'),
      (true, 'contrasena'),
      (true, 'repetida'),
    ]) {
      for (final bool conElBoton in <bool>[false, true]) {
        testWidgets(
            '${conColaboradora ? 'cambio de contraseña' : 'alta'}: «$campo» a medias, '
            '${conElBoton ? 'con el botón de inicio' : 'con «volver»'}', (WidgetTester t) async {
          final _Mundo mundo = _Mundo();
          await mundo.equipo.conPropietario();
          if (conColaboradora) {
            await mundo.equipo.conColaboradora();
          }
          await _montarEncima(t, mundo.usuariosDe(_rafael));
          await _escribir(t, campo, secreta);
          await t.pump();
          Future<void> salir() async {
            if (conElBoton) {
              await t.tap(find.byTooltip('Ir al inicio'));
              await t.pumpAndSettle();
            } else {
              await _atras(t);
            }
          }

          await salir();
          expect(find.text('¿Salir sin guardar?'), findsOneWidget);
          expect(
              find.descendant(
                  of: find.byType(AlertDialog), matching: find.textContaining(secreta)),
              findsNothing);
          await _tocar(t, 'Seguir aquí');
          expect(_textoDe(t, campo), secreta);

          await salir();
          await _tocar(t, 'Salir');
          expect(find.text('abrir'), findsOneWidget);
          expect(find.byKey(Key(campo)), findsNothing);
        });
      }
    }

    testWidgets('con «Gabriela» puesto de antemano se sale sin preguntar', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await mundo.equipo.conPropietario();
      await _montarEncima(t, mundo.usuariosDe(_rafael));
      expect(_textoDe(t, 'nombre'), 'Gabriela');

      await _atras(t);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('sin nada escrito se sale sin preguntar', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await mundo.equipo.conPropietario();
      await _montarEncima(t, mundo.usuariosDe(_rafael));
      await _escribir(t, 'nombre', 'Gabi');
      await _escribir(t, 'nombre', '');
      await t.pump();

      await _atras(t);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });
  });

  group('usuarios · avisos a la vista y operaciones a medias', () {
    const String sinIdentidad = 'No se confirmó la identidad';

    Future<_Mundo> conRafael() async {
      final _Mundo mundo = _Mundo();
      await mundo.equipo.conPropietario();
      return mundo;
    }

    testWidgets('a 320x568, no identificarse al generar otra deja el aviso a la vista',
        (WidgetTester t) async {
      _telefono(t, 320, 568);
      final _Mundo mundo = await conRafael();
      await _montar(t, mundo.usuariosDe(_rafael));

      await _sinIdentificarse(t, 'Generar otra contraseña de recuperación');

      _seVe(t, sinIdentidad);
    });

    testWidgets('a 360x800 con teclado, el error y el éxito del alta quedan a la vista',
        (WidgetTester t) async {
      _telefono(t, 360, 800, teclado: 320);
      final _Mundo mundo = await conRafael();
      await _montar(t, mundo.usuariosDe(_rafael));

      await _llenarPropietario(t, nombre: 'Gabriela', contrasena: contrasenaDeGabriela);
      await _sinIdentificarse(t, 'Crear colaboradora');
      _seVe(t, sinIdentidad, teclado: 320);

      await _llenarPropietario(t, nombre: 'Gabriela', contrasena: contrasenaDeGabriela);
      await _comoPropietario(t, 'Crear colaboradora');
      _seVe(t, 'Se creó el usuario de Gabriela. Ya puede entrar.', teclado: 320);
    });

    testWidgets('a 320x568, la nueva de recuperación guardada se ve al volver',
        (WidgetTester t) async {
      _telefono(t, 320, 568);
      final _Mundo mundo = await conRafael();
      await _montar(t, mundo.usuariosDe(_rafael));
      await _comoPropietario(t, 'Generar otra contraseña de recuperación');

      await _confirmarAnotada(t);

      _seVe(t, 'La nueva contraseña de recuperación quedó guardada. La anterior ya no sirve.');
    });

    testWidgets('mientras guarda dice «Guardando…» y «atrás» no sale', (WidgetTester t) async {
      final _Mundo mundo = await conRafael();
      await _montarEncima(t, mundo.usuariosDe(_rafael));
      await _llenarPropietario(t, nombre: 'Gabriela', contrasena: contrasenaDeGabriela);
      await t.ensureVisible(find.text('Crear colaboradora'));
      await t.pumpAndSettle();
      final Completer<void> puerta = Completer<void>();
      mundo.derivador.puerta = puerta;

      await t.tap(find.text('Crear colaboradora'));
      await t.pumpAndSettle();
      await _confirmarIdentidad(t);
      expect(find.text('Guardando…'), findsOneWidget);
      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Se está guardando: espere a que termine.'), findsOneWidget);
      await _atras(t);
      expect(find.byType(PantallaDeUsuarios), findsOneWidget);

      puerta.complete();
      await t.pumpAndSettle();
      await _atras(t);
      expect(find.byType(PantallaDeUsuarios), findsNothing);
    });

    testWidgets('dos toques en «Generar otra», un solo diálogo y una sola contraseña',
        (WidgetTester t) async {
      final _Mundo mundo = await conRafael();
      await _montar(t, mundo.usuariosDe(_rafael));
      final int antes = mundo.derivador.veces;

      await _dosToques(t, mundo, 'Generar otra contraseña de recuperación');

      expect(find.byType(AlertDialog), findsOneWidget);
      await _confirmarIdentidad(t);
      expect(mundo.derivador.veces - antes, 1);
    });

    testWidgets('un fallo al guardar la de recuperación no se toma por éxito',
        (WidgetTester t) async {
      final _Mundo mundo = await conRafael();
      await _montar(t, mundo.usuariosDe(_rafael));
      await _comoPropietario(t, 'Generar otra contraseña de recuperación');
      final String nueva = _mostrada(t);
      mundo.recuperaciones.fallaAlReemplazar = StateError('SQLITE_FULL');

      await _confirmarAnotada(t);

      expect(find.text('No se pudo guardar. Intente de nuevo.'), findsOneWidget);
      expect(find.byKey(const Key('contrasena-de-recuperacion')), findsOneWidget);
      expect(find.textContaining('quedó guardada'), findsNothing);
      expect(await _sirve(mundo, nueva), isFalse);

      await _tocar(t, 'Ya la anoté');
      expect(find.textContaining('quedó guardada'), findsOneWidget);
      expect(await _sirve(mundo, nueva), isTrue);
    });

    testWidgets('si la de recuperación cambió mientras tanto, lo dice y no guarda',
        (WidgetTester t) async {
      final _Mundo mundo = await conRafael();
      await _montar(t, mundo.usuariosDe(_rafael));
      await _comoPropietario(t, 'Generar otra contraseña de recuperación');
      mundo.recuperaciones.fallaAlReemplazar = const RecuperacionQueCambio();

      await _confirmarAnotada(t);

      expect(
        find.text('La contraseña de recuperación cambió mientras tanto, así que no se guardó. '
            'Genere otra.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('contrasena-de-recuperacion')), findsNothing);
    });

    testWidgets('si la colaboradora ya existía, lo dice y ofrece cambiarle la contraseña',
        (WidgetTester t) async {
      final _Mundo mundo = await conRafael();
      await mundo.equipo.conColaboradora();

      await _montar(t, mundo.usuariosDe(_rafael, nombre: () async => null));
      await _llenarPropietario(t, nombre: 'Gabi', contrasena: contrasenaDeGabriela);

      await _comoPropietario(t, 'Crear colaboradora');

      expect(find.text('Ya hay una colaboradora: Gabriela.'), findsOneWidget);
      expect(find.text('Cambiar su contraseña'), findsOneWidget);
    });
  });

  group('la entrega y la espera', () {
    testWidgets('si guardar lanza, los botones vuelven a servir', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      final ContrasenaDeRecuperacion contrasena =
          (await mundo.equipo.preparar.ejecutar()).contrasena;
      int veces = 0;
      await _montar(
        t,
        Scaffold(
          body: EntregaDeRecuperacion(
            contrasena: contrasena,
            alConfirmar: () async {
              veces++;
              throw StateError('error de programación');
            },
            alVolver: () {},
            bloquearCapturas: mundo.bloquearCapturas,
          ),
        ),
      );

      await _escribir(t, 'ultimo-grupo', _mostrada(t).split('-').last);

      Future<void> confirmar() =>
          (t.widget<FilledButton>(find.byType(FilledButton)).onPressed!
              as Future<void> Function())();

      await expectLater(confirmar(), throwsStateError);
      await t.pump();
      expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
      expect(t.widget<TextButton>(find.byType(TextButton)).onPressed, isNotNull);

      await expectLater(confirmar(), throwsStateError);
      expect(veces, 2);
    });

    test('la espera se redondea hacia arriba, nunca es cero y el singular se dice bien', () {
      expect(esperaEnPalabras(const Duration(milliseconds: 400)), 'un segundo');
      expect(esperaEnPalabras(const Duration(seconds: 1)), 'un segundo');
      expect(esperaEnPalabras(const Duration(milliseconds: 1001)), '2 segundos');
      expect(esperaEnPalabras(const Duration(milliseconds: 59500)), 'un minuto');
      expect(esperaEnPalabras(const Duration(seconds: 60)), 'un minuto');
      expect(esperaEnPalabras(const Duration(seconds: 61)), '2 minutos');
    });
  });

  group('sin capturas donde se ve la contraseña de recuperación', () {
    final Finder clave = find.byKey(const Key('contrasena-de-recuperacion'));

    testWidgets('bloquea mientras está la entrega, y suelta al volver, con «atrás» y al destruirse',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await _montar(t, mundo.primeraVez());
      expect(mundo.sinCapturas, 0);
      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      expect(mundo.sinCapturas, 1);

      await _tocar(t, 'Volver');
      expect(mundo.sinCapturas, 0);

      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      expect(mundo.sinCapturas, 1);
      await _atras(t);
      expect(mundo.sinCapturas, 0);

      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      await t.pumpWidget(const SizedBox());
      expect(mundo.sinCapturas, 0);
    });

    testWidgets('al confirmar una nueva desde Usuarios, se suelta', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await mundo.equipo.conPropietario();
      await _montar(t, mundo.usuariosDe(_rafael));
      expect(mundo.sinCapturas, 0);
      await _comoPropietario(t, 'Generar otra contraseña de recuperación');
      expect(mundo.sinCapturas, 1);

      await _confirmarAnotada(t);

      expect(mundo.sinCapturas, 0);
    });

    testWidgets('al terminar de recuperar el acceso, se suelta', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      final String recuperacion = await mundo.equipo.conPropietario();
      await _montarEncima(t, mundo.recuperacion());
      await _escribir(t, 'recuperacion', recuperacion);
      await _tocar(t, 'Verificar');
      await _escribir(t, 'contrasena', 'mi clave nueva');
      await _escribir(t, 'repetida', 'mi clave nueva');
      await _tocar(t, 'Continuar');
      expect(mundo.sinCapturas, 1);

      await _confirmarAnotada(t);

      expect(find.byType(PantallaDeRecuperacion), findsNothing);
      expect(mundo.sinCapturas, 0);
    });

    testWidgets('la contraseña no se dibuja hasta que el bloqueo está puesto',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo()..puertaDeCapturas = Completer<void>();
      await _montar(t, mundo.primeraVez());
      await _llenarPropietario(t);

      await _tocar(t, 'Continuar');
      expect(find.text('Anote su contraseña de recuperación'), findsOneWidget);
      expect(clave, findsNothing);
      expect(find.textContaining(RegExp(r'^[0-9A-Z]{4}(-[0-9A-Z]{4}){3}$')), findsNothing);

      mundo.puertaDeCapturas!.complete();
      await t.pumpAndSettle();
      expect(clave, findsOneWidget);
    });

    testWidgets('si el bloqueo falla, la contraseña se muestra igual', (WidgetTester t) async {
      final _Mundo mundo = _Mundo()..fallanLasCapturas = true;
      await _montar(t, mundo.primeraVez());
      await _llenarPropietario(t);

      await _tocar(t, 'Continuar');

      expect(clave, findsOneWidget);
      await _confirmarAnotada(t);
      expect(mundo.terminados, 1);
      expect(t.takeException(), isNull);
    });

    testWidgets('el fallo del bloqueo deja rastro, sin la contraseña', (WidgetTester t) async {
      final List<String> rastro = <String>[];
      final DebugPrintCallback original = debugPrint;
      debugPrint = (String? mensaje, {int? wrapWidth}) => rastro.add(mensaje ?? '');
      final _Mundo mundo = _Mundo()..fallanLasCapturas = true;
      await _montar(t, mundo.primeraVez());
      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      final String mostrada = _mostrada(t);
      debugPrint = original;

      expect(rastro, isNotEmpty);
      expect(rastro.first, contains('PlatformException'));
      for (final String linea in rastro) {
        expect(linea, isNot(contains(mostrada)));
        expect(linea, isNot(contains(contrasenaDeRafael)));
        expect(linea, isNot(contains('sin-canal')), reason: 'solo el tipo del error');
      }
    });

    Future<List<String>> pedidosAlCanal(
      WidgetTester t,
      TargetPlatform plataforma,
      List<bool> pedidos,
    ) async {
      final List<String> llamadas = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(BloqueoDeCapturas.canal,
          (MethodCall llamada) async {
        llamadas.add(llamada.method);
        return null;
      });
      debugDefaultTargetPlatformOverride = plataforma;
      final BloqueoDeCapturas bloqueo = BloqueoDeCapturas();
      for (final bool pedido in pedidos) {
        await bloqueo.pedir(pedido);
      }
      debugDefaultTargetPlatformOverride = null;
      t.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(BloqueoDeCapturas.canal, null);
      return llamadas;
    }

    testWidgets('en Android, soltar uno no apaga el bloqueo que otro sigue pidiendo',
        (WidgetTester t) async {
      expect(
        await pedidosAlCanal(t, TargetPlatform.android, <bool>[true, true, false, false]),
        <String>['bloquear', 'bloquear', 'bloquear', 'permitir'],
      );
    });

    testWidgets('en Windows no le pide nada a la plataforma', (WidgetTester t) async {
      expect(await pedidosAlCanal(t, TargetPlatform.windows, <bool>[true, false]), isEmpty);
    });
  });

  group('«Mostrar» al escribir la de recuperación', () {
    Future<void> ojo(WidgetTester t, String rotulo) async {
      expect(find.byTooltip(rotulo), findsOneWidget);
      await t.ensureVisible(find.byTooltip(rotulo));
      await t.tap(find.byTooltip(rotulo));
      await t.pumpAndSettle();
    }

    bool oculta(WidgetTester t) => _campo(t, 'recuperacion').obscureText;

    Future<(_Mundo, String)> montado(WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      final String recuperacion = await mundo.equipo.conPropietario();
      await _montarEncima(
        t,
        CapturasDePantalla(bloquear: mundo.bloquearCapturas, child: mundo.recuperacion()),
      );
      return (mundo, recuperacion);
    }

    /// Con lo que de verdad tarda.
    Future<void> verificar(WidgetTester t, _Mundo mundo) async {
      final Completer<void> puerta = mundo.derivador.puerta = Completer<void>();
      await t.ensureVisible(find.text('Verificar'));
      await t.tap(find.text('Verificar'));
      await t.pump();
      expect(oculta(t), isTrue, reason: 'Se oculta al mandarla.');
      mundo.derivador.puerta = null;
      puerta.complete();
      await t.pumpAndSettle();
    }

    testWidgets('empieza oculta, se muestra y se vuelve a ocultar, sin capturas a la vista',
        (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t);

      void sinAprender() {
        expect(_campo(t, 'recuperacion').autocorrect, isFalse);
        expect(_campo(t, 'recuperacion').enableSuggestions, isFalse);
        expect(_campo(t, 'recuperacion').autofillHints, isNull);
      }

      expect(oculta(t), isTrue);
      expect(mundo.sinCapturas, 0);
      sinAprender();

      await ojo(t, 'Mostrar');
      expect(oculta(t), isFalse);
      expect(mundo.sinCapturas, 1);
      sinAprender();

      await ojo(t, 'Ocultar');
      expect(oculta(t), isTrue);
      expect(mundo.sinCapturas, 0);
    });

    testWidgets('no se muestra hasta que el bloqueo está puesto', (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t);
      mundo.puertaDeCapturas = Completer<void>();

      await ojo(t, 'Mostrar');
      expect(oculta(t), isTrue);

      mundo.puertaDeCapturas!.complete();
      await t.pumpAndSettle();
      expect(oculta(t), isFalse);
    });

    testWidgets('al verificar se oculta; si no es, queda lo escrito para corregirlo',
        (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t);
      await _escribir(t, 'recuperacion', 'AAAA-AAAA-AAAA-AAAA');
      await ojo(t, 'Mostrar');

      await verificar(t, mundo);

      expect(oculta(t), isTrue);
      expect(mundo.sinCapturas, 0);
      expect(_textoDe(t, 'recuperacion'), 'AAAA-AAAA-AAAA-AAAA');
    });

    testWidgets('al acertar se borra, y la entrega queda con su propio bloqueo',
        (WidgetTester t) async {
      final (_Mundo mundo, String recuperacion) = await montado(t);
      await _escribir(t, 'recuperacion', recuperacion);
      final TextEditingController escrita = _campo(t, 'recuperacion').controller!;
      await ojo(t, 'Mostrar');

      await _tocar(t, 'Verificar');
      expect(escrita.text, isEmpty);
      expect(mundo.sinCapturas, 0);

      await _escribir(t, 'contrasena', 'mi clave nueva');
      await _escribir(t, 'repetida', 'mi clave nueva');
      await _tocar(t, 'Continuar');
      expect(mundo.sinCapturas, 1);
    });

    testWidgets('en espera por intentos también se borra', (WidgetTester t) async {
      await montado(t);
      for (int i = 0; i < 6; i++) {
        await _escribir(t, 'recuperacion', 'AAAA-AAAA-AAAA-AAAA');
        await _tocar(t, 'Verificar');
      }

      expect(find.textContaining('Demasiados intentos'), findsOneWidget);
      expect(_textoDe(t, 'recuperacion'), isEmpty);
    });

    testWidgets('al salir se borra y se suelta el bloqueo', (WidgetTester t) async {
      final (_Mundo mundo, String _) = await montado(t);
      await _escribir(t, 'recuperacion', 'AAAA');
      final TextEditingController escrita = _campo(t, 'recuperacion').controller!;
      await ojo(t, 'Mostrar');

      await _atras(t);

      expect(find.byType(PantallaDeRecuperacion), findsNothing);
      expect(escrita.text, isEmpty);
      expect(mundo.sinCapturas, 0);
    });

    testWidgets('a 320x568 con teclado entra el campo, el botón y el aviso',
        (WidgetTester t) async {
      _telefono(t, 320, 568, teclado: 300);
      final (_Mundo mundo, String _) = await montado(t);
      await _escribir(t, 'recuperacion', 'AAAA-AAAA-AAAA-AAAA');
      await ojo(t, 'Mostrar');
      expect(t.takeException(), isNull);

      await verificar(t, mundo);

      expect(t.takeException(), isNull);
      _seVe(
        t,
        'Esa no es la contraseña de recuperación de este equipo. Revise el papel e intente de '
        'nuevo.',
        teclado: 300,
      );
      await ojo(t, 'Mostrar');
      expect(oculta(t), isFalse);
    });
  });

  group('«atrás» a mitad de un guardado no sale de la entrega', () {
    /// Confirma, manda «atrás» con el guardado retenido y después lo hace fallar.
    Future<void> atrasYFalla(WidgetTester t, Completer<void> puerta, String fallo) async {
      await _escribir(t, 'ultimo-grupo', _mostrada(t).split('-').last);
      await _tocar(t, 'Ya la anoté');
      expect(find.text('Guardando…'), findsOneWidget);

      await _atras(t);
      expect(find.byKey(const Key('contrasena-de-recuperacion')), findsOneWidget);

      puerta.completeError(StateError('SQLITE_FULL'));
      await t.pumpAndSettle();
      expect(find.text(fallo), findsOneWidget);
    }

    testWidgets('en la primera contraseña', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await _montar(t, mundo.primeraVez());
      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      final Completer<void> puerta = mundo.usuarios.puertaAlCrear = Completer<void>();

      await atrasYFalla(t, puerta, 'No se pudo guardar. Intente de nuevo.');
    });

    testWidgets('al recuperar el acceso', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      final String recuperacion = await mundo.equipo.conPropietario();
      await _montarEncima(t, mundo.recuperacion());
      await _escribir(t, 'recuperacion', recuperacion);
      await _tocar(t, 'Verificar');
      await _escribir(t, 'contrasena', 'mi clave nueva');
      await _escribir(t, 'repetida', 'mi clave nueva');
      await _tocar(t, 'Continuar');
      final Completer<void> puerta =
          mundo.recuperaciones.puertaAlReemplazar = Completer<void>();

      await atrasYFalla(t, puerta, 'No se pudo guardar. Intente de nuevo.');
    });

    testWidgets('al renovar desde Usuarios', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await mundo.equipo.conPropietario();
      await _montarEncima(t, mundo.usuariosDe(_rafael));
      await _comoPropietario(t, 'Generar otra contraseña de recuperación');
      final Completer<void> puerta =
          mundo.recuperaciones.puertaAlReemplazar = Completer<void>();

      await atrasYFalla(t, puerta, 'No se pudo guardar. Intente de nuevo.');
    });
  });

  group('fallos al leer y al preparar', () {
    testWidgets('si la base falla al verificar, se dice, queda lo escrito y se reintenta',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      final String recuperacion = await mundo.equipo.conPropietario();
      mundo.recuperaciones.fallaAlLeer = true;
      await _montar(t, mundo.recuperacion());
      await _escribir(t, 'recuperacion', recuperacion);

      await _tocar(t, 'Verificar');

      expect(find.text('No se pudo revisar la contraseña. Intente de nuevo.'), findsOneWidget);
      expect(_textoDe(t, 'recuperacion'), recuperacion);
      mundo.recuperaciones.fallaAlLeer = false;
      await _tocar(t, 'Verificar');
      expect(find.text('Defina su contraseña nueva.'), findsOneWidget);
    });

    testWidgets('si falla preparar la nueva al recuperar, se dice y se reintenta',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      final String recuperacion = await mundo.equipo.conPropietario();
      await _montar(t, mundo.recuperacion());
      await _escribir(t, 'recuperacion', recuperacion);
      await _tocar(t, 'Verificar');

      Future<void> continuar() async {
        await _escribir(t, 'contrasena', 'mi clave nueva');
        await _escribir(t, 'repetida', 'mi clave nueva');
        await _tocar(t, 'Continuar');
      }

      mundo.derivador.fallaLaProxima = true;
      await continuar();

      expect(find.text('No se pudo continuar. Intente de nuevo.'), findsOneWidget);
      await continuar();
      expect(find.text('Anote su contraseña de recuperación'), findsOneWidget);
    });

    testWidgets('si falla preparar en la primera contraseña, se dice y se reintenta',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo()..derivador.fallaLaProxima = true;
      await _montar(t, mundo.primeraVez());
      await _llenarPropietario(t);

      await _tocar(t, 'Continuar');

      expect(find.text('No se pudo continuar. Intente de nuevo.'), findsOneWidget);
      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      expect(find.text('Anote su contraseña de recuperación'), findsOneWidget);
    });

    testWidgets('si no se pueden leer los usuarios, se dice y se puede reintentar',
        (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await mundo.equipo.conPropietario();
      int veces = 0;
      await _montar(
        t,
        mundo.usuariosDe(
          _rafael,
          nombre: () async => ++veces == 1 ? throw StateError('database is locked') : null,
        ),
      );

      expect(find.text('No se pudieron revisar los usuarios. Intente de nuevo.'), findsOneWidget);
      await _tocar(t, 'Reintentar');
      expect(find.byKey(const Key('nombre')), findsOneWidget);
    });
  });

  group('el mismo aviso, repetido, se vuelve a traer a la vista', () {
    testWidgets('a 320x568, verificar dos veces en blanco', (WidgetTester t) async {
      _telefono(t, 320, 568, teclado: 300);
      await _montar(t, _Mundo().recuperacion());
      const String aviso = 'Escriba la contraseña de recuperación.';
      await _tocar(t, 'Verificar');
      _seVe(t, aviso, teclado: 300);

      Scrollable.of(t.element(find.text(aviso))).position.jumpTo(0);
      await t.pumpAndSettle();
      expect(t.getRect(find.text(aviso)).bottom, greaterThan(568 - 300));
      t.widget<FilledButton>(find.byType(FilledButton)).onPressed!();
      await t.pumpAndSettle();

      _seVe(t, aviso, teclado: 300);
    });
  });

  group('en franja angosta todo se alcanza y nada se desborda', () {
    Future<void> angosta(WidgetTester t, Widget pantalla) async {
      t.view.physicalSize = const Size(320 * 3, 568 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await _montar(t, pantalla);
    }

    testWidgets('la primera contraseña y la entrega', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await angosta(t, mundo.primeraVez());
      await _llenarPropietario(t);
      await _tocar(t, 'Continuar');
      await _confirmarAnotada(t);

      expect(mundo.terminados, 1);
      expect(t.takeException(), isNull);
    });

    testWidgets('la recuperación', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      final String recuperacion = await mundo.equipo.conPropietario();
      await angosta(t, mundo.recuperacion());
      await _escribir(t, 'recuperacion', recuperacion);
      await _tocar(t, 'Verificar');
      await _escribir(t, 'contrasena', 'mi clave nueva');
      await _escribir(t, 'repetida', 'mi clave nueva');
      await _tocar(t, 'Continuar');

      expect(find.byKey(const Key('contrasena-de-recuperacion')), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('los usuarios', (WidgetTester t) async {
      final _Mundo mundo = _Mundo();
      await mundo.equipo.conPropietario();
      await angosta(t, mundo.usuariosDe(_rafael));
      await _comoPropietario(t, 'Generar otra contraseña de recuperación');
      await _confirmarAnotada(t);

      expect(find.textContaining('quedó guardada'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
