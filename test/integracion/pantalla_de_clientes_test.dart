import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/entrada/tarjeta_de_fila.dart';
import 'package:fertelotrae/adaptadores/entrada/formulario_de_cliente.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_padron.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/editar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/padron_de_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/resultado_de_codigo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 12, 23, 15);

class _Motor implements MotorTransaccional {
  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) =>
      trabajo('contexto-de-prueba');
}

class _Secuencia implements SecuenciaDeClientes {
  int _ultimo = 100;

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {}

  @override
  Future<ResultadoDeCodigo> siguiente(UnidadDeTrabajo uow) async =>
      CodigoAsignado(CodigoCliente(++_ultimo));
}

class _Clientes implements RepositorioClientes, PadronDeClientes {
  _Clientes(List<Cliente> iniciales) {
    for (final Cliente c in iniciales) {
      porIdentificador[c.id] = c;
    }
  }

  final Map<String, Cliente> porIdentificador = <String, Cliente>{};
  int lecturas = 0;
  bool fallaAlLeer = false;
  bool sinPermisoValido = false;

  /// Retiene la corrección hasta que la prueba la suelte.
  Completer<void>? puertaAlCorregir;

  /// Retiene la lectura hasta que la prueba la suelte.
  Completer<void>? puerta;

  @override
  Future<List<Cliente>> todos() async {
    lecturas++;
    await puerta?.future;
    if (sinPermisoValido) {
      throw const PermisoInvalido('permiso de otra acción');
    }
    if (fallaAlLeer) {
      throw StateError('database is locked: texto crudo que nadie tiene que ver');
    }
    return porIdentificador.values.toList();
  }

  @override
  Future<void> guardar(Cliente cliente, UnidadDeTrabajo uow) async {
    porIdentificador[cliente.id] = cliente;
  }

  @override
  Future<void> actualizarDatos(Cliente cliente,
          {required Cliente leido, required UnidadDeTrabajo uow}) async {
    await puertaAlCorregir?.future;
    final Cliente actual = porIdentificador[cliente.id]!;
    if (actual.nombre != leido.nombre ||
        actual.whatsapp != leido.whatsapp ||
        actual.correo != leido.correo) {
      throw ClienteCambiado(actual);
    }
    porIdentificador[cliente.id] = cliente;
  }

  @override
  Future<Cliente?> porId(String id) async => porIdentificador[id];

  @override
  Future<List<Cliente>> buscar(String texto) =>
      throw UnimplementedError('la pantalla filtra en memoria: no consulta por tecla');
}

Cliente _cliente(int codigo, String nombre, {String? whatsapp, String? correo}) => Cliente(
      id: 'id-$codigo',
      codigo: CodigoCliente(codigo),
      nombre: nombre,
      whatsapp: whatsapp,
      correo: correo,
      creadoEn: _ahora,
    );

_Clientes _tres() => _Clientes(<Cliente>[
      _cliente(3, 'Carla Mora'),
      _cliente(1, 'Ana Pérez', whatsapp: '8888-1111', correo: 'ana@correo.example'),
      _cliente(2, 'Bruno Solís', whatsapp: '7777-2222'),
    ]);

const Sesion _rafael =
    Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);
const Sesion _soporte = Sesion(idUsuario: 'id-soporte', nombre: 'soporte', rol: Rol.soporte);

Widget _pantalla(_Clientes clientes, [Sesion sesion = _gabriela]) => MaterialApp(
      home: PantallaDeClientes(
        sesion: sesion,
        controlDeAcceso: ControlDeAcceso(
          repositorioUsuarios: RepositorioUsuariosEnMemoria(),
          segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
          bitacora: BitacoraEnMemoria(),
          reloj: RelojFijo(_ahora),
          identificadores: GeneradorEnSecuencia(),
          autenticacion: Autenticacion(DerivadorFalso()),
        ),
        consultar: ConsultarPadron(clientes),
        registrar: RegistrarCliente(
          repositorio: clientes,
          secuencia: _Secuencia(),
          ejecutor: EjecutorDeTransacciones(_Motor()),
          reloj: RelojFijo(_ahora),
          identificadores: GeneradorEnSecuencia(500),
        ),
        editar: EditarCliente(
          repositorio: clientes,
          bitacora: BitacoraEnMemoria(),
          ejecutor: EjecutorDeTransacciones(_Motor()),
          reloj: RelojFijo(_ahora),
          identificadores: GeneradorEnSecuencia(900),
        ),
      ),
    );

Future<void> _montar(WidgetTester t, _Clientes clientes, [Sesion sesion = _gabriela]) async {
  await t.pumpWidget(_pantalla(clientes, sesion));
  await t.pumpAndSettle();
}

final Finder _buscador = find.byKey(const Key('buscar-en-clientes'));
final Finder _registrar = find.widgetWithText(FilledButton, 'Registrar cliente');

Future<void> _escribir(WidgetTester t, String texto) async {
  expect(_buscador, findsOneWidget);
  await t.enterText(_buscador, texto);
  await t.pumpAndSettle();
}

Future<void> _tocar(WidgetTester t, Finder donde) async {
  expect(donde, findsOneWidget);
  await t.tap(donde);
  await t.pumpAndSettle();
}

/// Dos toques en el mismo cuadro.
void _dosToques(VoidCallback tocar) {
  tocar();
  tocar();
}

/// Los nombres de las filas, de arriba hacia abajo.
List<String> _filas(WidgetTester t) => t
    .widgetList<ListTile>(find.byType(ListTile))
    .map((ListTile fila) => (fila.title! as Text).data!)
    .toList();

String? _detalle(WidgetTester t, String nombre) =>
    (t.widget<ListTile>(find.widgetWithText(ListTile, nombre)).subtitle! as Text).data;

/// Lo escrito en el campo del formulario que se llama [etiqueta].
String _campo(WidgetTester t, String etiqueta) =>
    t.widget<TextField>(find.widgetWithText(TextField, etiqueta)).controller!.text;

/// Sobre `view` y no `setSurfaceSize`.
void _telefono(WidgetTester t, {double teclado = 0}) {
  t.view.physicalSize = const Size(320 * 3, 568 * 3);
  t.view.devicePixelRatio = 3;
  t.view.viewInsets = FakeViewPadding(bottom: teclado * 3);
  addTearDown(t.view.reset);
}

/// [donde] está entero entre la barra y el teclado.
void _seVe(WidgetTester t, Finder donde, {double teclado = 0}) {
  expect(donde, findsOneWidget);
  final Rect lugar = t.getRect(donde);
  expect(lugar.top, greaterThanOrEqualTo(t.getRect(find.byType(AppBar)).bottom));
  expect(lugar.bottom, lessThanOrEqualTo(568 - teclado));
}

/// [donde] se alcanza entero desplazando.
Future<void> _seAlcanza(WidgetTester t, Finder donde, {required double teclado}) async {
  expect(donde, findsOneWidget);
  final double barra = t.getRect(find.byType(AppBar)).bottom;
  await Scrollable.ensureVisible(t.element(donde));
  await t.pumpAndSettle();
  expect(t.getRect(donde).top, greaterThanOrEqualTo(barra));
  await Scrollable.ensureVisible(t.element(donde), alignment: 1);
  await t.pumpAndSettle();
  expect(t.getRect(donde).bottom, lessThanOrEqualTo(568 - teclado));
}

const String _sinClientes = 'Todavía no hay clientes.';
const String _sinCoincidencias = 'Ningún cliente coincide con lo escrito.';
const String _noSeLeyo = 'No se pudieron leer los clientes. Intente de nuevo.';

void main() {
  group('la lista', () {
    testWidgets('abre con todos, por nombre', (WidgetTester t) async {
      await _montar(t, _tres());

      expect(_filas(t), <String>['Ana Pérez', 'Bruno Solís', 'Carla Mora']);
      expect(find.byType(TarjetaDeFila), findsNWidgets(3));
    });

    testWidgets('cada fila muestra código y WhatsApp, y sin WhatsApp no queda hueco',
        (WidgetTester t) async {
      await _montar(t, _tres());

      expect(_detalle(t, 'Ana Pérez'), 'Cliente 0001 · 8888-1111');
      expect(_detalle(t, 'Carla Mora'), 'Cliente 0003');
    });

    testWidgets('escribir filtra sin volver a leer', (WidgetTester t) async {
      final _Clientes clientes = _tres();
      await _montar(t, clientes);

      await _escribir(t, 'solis');
      expect(_filas(t), <String>['Bruno Solís']);
      await _escribir(t, '88881111');
      expect(_filas(t), <String>['Ana Pérez']);
      await _escribir(t, '');
      expect(_filas(t), hasLength(3));
      expect(clientes.lecturas, 1);
    });

    testWidgets('solo separadores es como no haber escrito nada',
        (WidgetTester t) async {
      await _montar(t, _tres());
      await _escribir(t, 'solis');

      await _escribir(t, ' - ');

      expect(_filas(t), hasLength(3));
      expect(find.text(_sinCoincidencias), findsNothing);
    });
  });

  group('corregir un cliente', () {
    testWidgets('se abre, se corrige y la lista lo muestra, sin perder lo buscado',
        (WidgetTester t) async {
      final _Clientes clientes = _tres();
      await _montar(t, clientes);
      await _escribir(t, 'ana');

      await _tocar(t, find.widgetWithText(ListTile, 'Ana Pérez'));
      expect(find.text('Editar cliente'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextField, 'WhatsApp (opcional)'), '6000-0000');
      await _tocar(t, find.widgetWithText(FilledButton, 'Guardar cambios'));

      expect(find.byType(FormularioDeCliente), findsNothing);
      expect(_detalle(t, 'Ana Pérez'), 'Cliente 0001 · 6000-0000');
      expect(_filas(t), <String>['Ana Pérez']);
      expect(t.widget<TextField>(_buscador).controller!.text, 'ana');
      expect(clientes.porIdentificador['id-1']!.codigo, const CodigoCliente(1));
    });

    testWidgets('al volver sin guardar también se lee de nuevo', (WidgetTester t) async {
      final _Clientes clientes = _tres();
      await _montar(t, clientes);

      await _tocar(t, find.widgetWithText(ListTile, 'Ana Pérez'));
      await t.pageBack();
      await t.pumpAndSettle();

      expect(clientes.lecturas, 2);
      expect(_filas(t), hasLength(3));
    });

    testWidgets('dos toques abren una sola vez', (WidgetTester t) async {
      await _montar(t, _tres());

      _dosToques(t.widget<ListTile>(find.widgetWithText(ListTile, 'Ana Pérez')).onTap!);
      await t.pumpAndSettle();

      expect(find.byType(FormularioDeCliente, skipOffstage: false), findsOneWidget);
    });

    testWidgets('después de volver, se puede abrir otro', (WidgetTester t) async {
      await _montar(t, _tres());
      await _tocar(t, find.widgetWithText(ListTile, 'Ana Pérez'));
      await t.pageBack();
      await t.pumpAndSettle();

      await _tocar(t, find.widgetWithText(ListTile, 'Bruno Solís'));

      expect(_campo(t, 'Nombre'), 'Bruno Solís');
    });
  });

  group('otra ventana cambió a ese cliente', () {
    const String aviso =
        'Otra ventana cambió este cliente. Revise los datos y corrija de nuevo.';

    /// Abre a Ana, la cambia «otra ventana» e intenta guardar un WhatsApp distinto.
    Future<void> chocar(WidgetTester t, _Clientes clientes) async {
      await _montar(t, clientes);
      await _tocar(t, find.widgetWithText(ListTile, 'Ana Pérez'));
      clientes.porIdentificador['id-1'] = _cliente(1, 'Ana Pérez Rojas',
          whatsapp: '6000-0000', correo: 'otra@correo.example');
      await t.enterText(find.widgetWithText(TextField, 'WhatsApp (opcional)'), '7000-0000');
      await _tocar(t, find.widgetWithText(FilledButton, 'Guardar cambios'));
    }

    testWidgets('lo dice, muestra lo actual y deja guardar otra vez', (WidgetTester t) async {
      final _Clientes clientes = _tres();
      await chocar(t, clientes);

      expect(find.text(aviso), findsOneWidget);
      expect(_campo(t, 'Nombre'), 'Ana Pérez Rojas');
      expect(_campo(t, 'WhatsApp (opcional)'), '6000-0000');
      expect(_campo(t, 'Correo (opcional)'), 'otra@correo.example');
      expect(clientes.porIdentificador['id-1']!.whatsapp, '6000-0000');

      await t.enterText(find.widgetWithText(TextField, 'WhatsApp (opcional)'), '7000-0000');
      await _tocar(t, find.widgetWithText(FilledButton, 'Guardar cambios'));

      expect(find.byType(FormularioDeCliente), findsNothing);
      expect(_detalle(t, 'Ana Pérez Rojas'), 'Cliente 0001 · 7000-0000');
    });

    testWidgets('al volver sin guardar, la lista muestra lo actual', (WidgetTester t) async {
      await chocar(t, _tres());

      await t.pageBack();
      await t.pumpAndSettle();

      expect(_detalle(t, 'Ana Pérez Rojas'), 'Cliente 0001 · 6000-0000');
    });
  });

  group('volver mientras guarda', () {
    testWidgets('no se sale hasta que termina, y la lista muestra lo guardado',
        (WidgetTester t) async {
      final _Clientes clientes = _tres()..puertaAlCorregir = Completer<void>();
      await _montar(t, clientes);
      await _tocar(t, find.widgetWithText(ListTile, 'Ana Pérez'));
      await t.enterText(find.widgetWithText(TextField, 'WhatsApp (opcional)'), '6000-0000');
      await t.tap(find.widgetWithText(FilledButton, 'Guardar cambios'));
      await t.pump();

      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Se está guardando: espere a que termine.'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(FormularioDeCliente), findsOneWidget);

      clientes.puertaAlCorregir!.complete();
      await t.pumpAndSettle();
      expect(find.byType(FormularioDeCliente), findsNothing);
      expect(_detalle(t, 'Ana Pérez'), 'Cliente 0001 · 6000-0000');
    });
  });

  group('quién puede', () {
    for (final Sesion sesion in <Sesion>[_rafael, _gabriela]) {
      testWidgets('${sesion.rol.name} ve la lista y registra', (WidgetTester t) async {
        await _montar(t, _tres(), sesion);

        await _tocar(t, _registrar);
        await t.enterText(find.widgetWithText(TextField, 'Nombre'), 'Diana Rojas');
        await _tocar(t, _registrar);

        expect(_filas(t), contains('Diana Rojas'));
      });
    }

    testWidgets('soporte recibe el rechazo del núcleo, y no se lee nada',
        (WidgetTester t) async {
      final _Clientes clientes = _tres();
      await _montar(t, clientes, _soporte);

      expect(find.text('Su rol no permite esta operación'), findsOneWidget);
      expect(clientes.lecturas, 0);
      expect(find.byType(ListTile), findsNothing);
      expect(find.text('Registrar cliente'), findsNothing);
      expect(find.text('Reintentar'), findsNothing);
    });
  });

  group('sin coincidencias y sin clientes', () {
    const Map<String, String> casos = <String, String>{
      'Diana Rojas': 'Nombre',
      '+506 6000-0000': 'WhatsApp (opcional)',
      'diana@correo.example': 'Correo (opcional)',
    };

    casos.forEach((String escrito, String etiqueta) {
      testWidgets('ofrece registrar con «$escrito» en $etiqueta', (WidgetTester t) async {
        await _montar(t, _tres());
        await _escribir(t, escrito);
        expect(find.text(_sinCoincidencias), findsOneWidget);
        expect(find.text(_sinClientes), findsNothing);

        await _tocar(t, _registrar);

        for (final String otra in casos.values) {
          expect(_campo(t, otra), otra == etiqueta ? escrito : '', reason: otra);
        }
      });
    });

    const Map<String, bool> numeros = <String, bool>{
      '60000000': true,
      '6000-000': false,
      '0007': false,
    };

    numeros.forEach((String escrito, bool esTelefono) {
      testWidgets('«$escrito» ${esTelefono ? 'va al WhatsApp' : 'abre vacío'}',
          (WidgetTester t) async {
        await _montar(t, _tres());
        await _escribir(t, escrito);
        expect(find.text(_sinCoincidencias), findsOneWidget);

        await _tocar(t, _registrar);

        expect(_campo(t, 'WhatsApp (opcional)'), esTelefono ? escrito : '');
        expect(_campo(t, 'Nombre'), '');
        expect(_campo(t, 'Correo (opcional)'), '');
      });
    });

    testWidgets('solo separadores no llegan al formulario', (WidgetTester t) async {
      await _montar(t, _Clientes(<Cliente>[]));
      await _escribir(t, ' - + ');

      await _tocar(t, _registrar);

      expect(_campo(t, 'Nombre'), '');
    });

    testWidgets('los espacios de las puntas no llegan al formulario', (WidgetTester t) async {
      await _montar(t, _tres());
      await _escribir(t, '  Diana  ');

      await _tocar(t, _registrar);

      expect(_campo(t, 'Nombre'), 'Diana');
    });

    testWidgets('un prefijo con el número a medias abre vacío', (WidgetTester t) async {
      await _montar(t, _tres());
      await _escribir(t, '+506 60000');

      await _tocar(t, _registrar);

      expect(_campo(t, 'WhatsApp (opcional)'), '');
      expect(_campo(t, 'Nombre'), '');
    });

    testWidgets('con coincidencias, registrar abre vacío', (WidgetTester t) async {
      await _montar(t, _tres());
      await _escribir(t, 'ana');

      await _tocar(t, _registrar);

      expect(_campo(t, 'Nombre'), '');
    });

    testWidgets('el registrado desde ahí aparece, con lo buscado puesto',
        (WidgetTester t) async {
      await _montar(t, _tres());
      await _escribir(t, 'Diana');

      await _tocar(t, _registrar);
      await _tocar(t, _registrar);

      expect(_filas(t), <String>['Diana']);
    });

    testWidgets('sin clientes lo dice y ofrece el primero', (WidgetTester t) async {
      await _montar(t, _Clientes(<Cliente>[]));

      expect(find.text(_sinClientes), findsOneWidget);
      expect(find.text(_sinCoincidencias), findsNothing);
      await _tocar(t, _registrar);
      expect(find.text('Nuevo cliente'), findsOneWidget);
      expect(_campo(t, 'Nombre'), '');
    });

    testWidgets('dos toques en registrar abren una sola vez', (WidgetTester t) async {
      await _montar(t, _tres());

      _dosToques(t.widget<FilledButton>(_registrar).onPressed!);
      await t.pumpAndSettle();

      expect(find.byType(FormularioDeCliente, skipOffstage: false), findsOneWidget);
    });
  });

  group('cargando y fallando', () {
    testWidgets('mientras lee no dice que no hay clientes', (WidgetTester t) async {
      final _Clientes clientes = _tres()..puerta = Completer<void>();
      await t.pumpWidget(_pantalla(clientes));
      await t.pump();

      expect(find.text('Cargando…'), findsOneWidget);
      expect(find.text(_sinClientes), findsNothing);
      expect(find.text(_sinCoincidencias), findsNothing);

      clientes.puerta!.complete();
      await t.pumpAndSettle();
      expect(_filas(t), hasLength(3));
    });

    testWidgets('un fallo se distingue y se puede reintentar', (WidgetTester t) async {
      final _Clientes clientes = _tres()..fallaAlLeer = true;
      await _montar(t, clientes);

      expect(find.text(_noSeLeyo), findsOneWidget);
      expect(find.text(_sinClientes), findsNothing);
      expect(find.textContaining('database'), findsNothing);

      clientes.fallaAlLeer = false;
      await _tocar(t, find.text('Reintentar'));

      expect(_filas(t), hasLength(3));
      expect(find.text(_noSeLeyo), findsNothing);
    });

    testWidgets('un permiso inválido es un defecto: no se muestra como fallo de lectura',
        (WidgetTester t) async {
      final List<Object> sueltos = <Object>[];
      await runZonedGuarded(
        () => _montar(t, _tres()..sinPermisoValido = true),
        (Object error, StackTrace _) => sueltos.add(error),
      );

      expect(sueltos, <Matcher>[isA<PermisoInvalido>()]);
      expect(find.text(_noSeLeyo), findsNothing);
    });

    testWidgets('al reintentar muestra que está cargando, y no lo anterior',
        (WidgetTester t) async {
      final _Clientes clientes = _tres();
      await _montar(t, clientes);
      clientes.fallaAlLeer = true;
      await _tocar(t, find.widgetWithText(ListTile, 'Ana Pérez'));
      await t.pageBack();
      await t.pumpAndSettle();
      clientes
        ..fallaAlLeer = false
        ..puerta = Completer<void>();

      await t.tap(find.text('Reintentar'));
      await t.pump();

      expect(find.text('Cargando…'), findsOneWidget);
      expect(find.byType(ListTile), findsNothing);
      expect(find.text(_noSeLeyo), findsNothing);
      clientes.puerta!.complete();
      await t.pumpAndSettle();
      expect(_filas(t), hasLength(3));
    });

    testWidgets('si falla al releer después de corregir, lo dice', (WidgetTester t) async {
      final _Clientes clientes = _tres();
      await _montar(t, clientes);
      await _tocar(t, find.widgetWithText(ListTile, 'Ana Pérez'));
      clientes.fallaAlLeer = true;

      await _tocar(t, find.widgetWithText(FilledButton, 'Guardar cambios'));

      expect(find.text(_noSeLeyo), findsOneWidget);
      expect(find.byType(ListTile), findsNothing);
    });
  });

  group('muchos clientes', () {
    testWidgets('con 5 000 solo se construyen las filas visibles', (WidgetTester t) async {
      await _montar(
        t,
        _Clientes(<Cliente>[
          for (int i = 1; i <= 5000; i++) _cliente(i, 'Cliente ${i.toString().padLeft(4, '0')}'),
        ]),
      );

      expect(find.text('Cliente 0001'), findsWidgets);
      expect(t.widgetList(find.byType(ListTile)).length, lessThan(30));
    });

    testWidgets('con el teclado abierto sigue perezosa, y registrar no se construye arriba',
        (WidgetTester t) async {
      _telefono(t, teclado: 300);
      await _montar(
        t,
        _Clientes(<Cliente>[
          for (int i = 1; i <= 5000; i++) _cliente(i, 'Cliente ${i.toString().padLeft(4, '0')}'),
        ]),
      );

      expect(t.widgetList(find.byType(ListTile)).length, lessThan(30));
      expect(_registrar, findsNothing);
    });
  });

  for (final double escala in <double>[1, 2]) {
    group('320x568, teclado abierto y letra a $escala', () {
      void preparar(WidgetTester t) {
        _telefono(t, teclado: 300);
        t.platformDispatcher.textScaleFactorTestValue = escala;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      }

      testWidgets('se ve al menos un resultado entero, y registrar va al final de la lista',
          (WidgetTester t) async {
        preparar(t);
        await _montar(t, _tres());

        _seVe(t, find.widgetWithText(ListTile, 'Ana Pérez'), teclado: 300);
        expect(_buscador, findsOneWidget);

        await t.scrollUntilVisible(_registrar, 100,
            scrollable: find.descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable)));
        await _seAlcanza(t, _registrar, teclado: 300);
        expect(find.descendant(of: find.byType(ListView), matching: _registrar), findsOneWidget);
        await _tocar(t, _registrar);
        expect(_campo(t, 'Nombre'), '');
      });

      testWidgets('sin coincidencias, el aviso y el botón se alcanzan', (WidgetTester t) async {
        preparar(t);
        await _montar(t, _tres());
        await _escribir(t, 'nadie');

        await _seAlcanza(t, find.text(_sinCoincidencias), teclado: 300);
        await _seAlcanza(t, _registrar, teclado: 300);
        await _tocar(t, _registrar);
        expect(_campo(t, 'Nombre'), 'nadie');
      });

      testWidgets('sin clientes, registrar el primero se alcanza', (WidgetTester t) async {
        preparar(t);
        await _montar(t, _Clientes(<Cliente>[]));

        await _seAlcanza(t, _registrar, teclado: 300);
      });

      testWidgets('el fallo y «Reintentar» se alcanzan', (WidgetTester t) async {
        preparar(t);
        await _montar(t, _tres()..fallaAlLeer = true);
        final Finder reintentar = find.widgetWithText(FilledButton, 'Reintentar');

        await _seAlcanza(t, find.text(_noSeLeyo), teclado: 300);
        await _seAlcanza(t, reintentar, teclado: 300);
      });
    });
  }

  testWidgets('con el teclado cerrado, registrar queda abajo', (WidgetTester t) async {
    _telefono(t);
    await _montar(t, _tres());

    expect(t.getRect(_registrar).bottom, greaterThan(568 - 24));
  });

  for (final (String caso, bool falla) in <(String, bool)>[
    ('responde', false),
    ('falla', true),
  ]) {
    testWidgets('volver mientras carga y después $caso no rompe nada', (WidgetTester t) async {
      final _Clientes clientes = _tres()
        ..puerta = Completer<void>()
        ..fallaAlLeer = falla;
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => (_pantalla(clientes) as MaterialApp).home!)),
            child: const Text('abrir'),
          ),
        ),
      ));
      await t.tap(find.text('abrir'));
      await t.pumpAndSettle();
      expect(find.text('Cargando…'), findsOneWidget);

      await t.pageBack();
      await t.pumpAndSettle();
      clientes.puerta!.complete();
      await t.pumpAndSettle();

      expect(find.byType(PantallaDeClientes), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
