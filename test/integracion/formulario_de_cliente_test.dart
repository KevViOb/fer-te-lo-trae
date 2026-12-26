import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/entrada/formulario_de_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/editar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_cliente.dart';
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

final DateTime _ahora = DateTime.utc(2026, 8, 24, 17, 0);

const Size _telefono = Size(390, 844);
const Size _escritorio = Size(1280, 800);

class _MotorDirecto implements MotorTransaccional {
  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) =>
      trabajo('contexto-de-prueba');
}

class _SecuenciaEnMemoria implements SecuenciaDeClientes {
  _SecuenciaEnMemoria({this.agotada = false});

  final bool agotada;
  int _ultimo = 0;

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {
    _ultimo = bloque.desde - 1;
  }

  @override
  Future<ResultadoDeCodigo> siguiente(UnidadDeTrabajo uow) async => agotada
      ? const TramoDeClientesAgotado(
          'El tramo de códigos de cliente de este equipo se agotó. Contacte a quien da '
          'soporte.',
        )
      : CodigoAsignado(CodigoCliente(++_ultimo));
}

class _ClientesEnMemoria implements RepositorioClientes {
  _ClientesEnMemoria([Cliente? inicial]) {
    if (inicial != null) {
      _porId[inicial.id] = inicial;
    }
  }

  final Map<String, Cliente> _porId = <String, Cliente>{};
  final List<Cliente> guardados = <Cliente>[];

  /// Simula un fallo de la base.
  bool fallaAlEscribir = false;

  @override
  Future<void> guardar(Cliente cliente, UnidadDeTrabajo uow) async {
    if (fallaAlEscribir) {
      throw StateError('la base no pudo escribir');
    }
    _porId[cliente.id] = cliente;
    guardados.add(cliente);
  }

  @override
  Future<void> actualizarDatos(Cliente cliente,
          {required Cliente leido, required UnidadDeTrabajo uow}) async {
    _porId[cliente.id] = cliente;
  }

  @override

  Future<List<Cliente>> buscar(String texto) =>

      throw UnimplementedError('este doble no busca clientes');

  @override
  Future<Cliente?> porId(String id) async => _porId[id];
}

Widget _pantalla({
  required Sesion sesion,
  required _ClientesEnMemoria repositorio,
  SecuenciaDeClientes? secuencia,
  Cliente? existente,
}) {
  final EjecutorDeTransacciones ejecutor = EjecutorDeTransacciones(_MotorDirecto());
  return MaterialApp(
    home: FormularioDeCliente(
      sesion: sesion,
      controlDeAcceso: ControlDeAcceso(
        repositorioUsuarios: RepositorioUsuariosEnMemoria(),
        segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
        bitacora: BitacoraEnMemoria(),
        reloj: RelojFijo(_ahora),
        identificadores: GeneradorEnSecuencia(),
        autenticacion: Autenticacion(DerivadorFalso()),
      ),
      registrar: RegistrarCliente(
        repositorio: repositorio,
        secuencia: secuencia ?? _SecuenciaEnMemoria(),
        ejecutor: ejecutor,
        reloj: RelojFijo(_ahora),
        identificadores: GeneradorEnSecuencia(),
      ),
      edicion: existente == null
          ? null
          : (
              editar: EditarCliente(
                repositorio: repositorio,
                bitacora: BitacoraEnMemoria(),
                ejecutor: ejecutor,
                reloj: RelojFijo(_ahora),
                identificadores: GeneradorEnSecuencia(),
              ),
              existente: existente,
            ),
    ),
  );
}

const Sesion _gabriela = Sesion(
  idUsuario: 'id-gabriela',
  nombre: 'gabriela',
  rol: Rol.colaboradora,
);

const Sesion _soporte = Sesion(
  idUsuario: 'id-soporte',
  nombre: 'soporte',
  rol: Rol.soporte,
);

Future<void> _conTamano(WidgetTester t, Size tamano) async {
  t.view.physicalSize = tamano;
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

void main() {
  testWidgets('el alta guarda al cliente con su código', (WidgetTester t) async {
    final _ClientesEnMemoria repositorio = _ClientesEnMemoria();
    await _conTamano(t, _telefono);
    await t.pumpWidget(_pantalla(sesion: _gabriela, repositorio: repositorio));

    await t.enterText(find.byType(TextField).first, 'María Rodríguez');
    await t.tap(find.text('Registrar cliente'));
    await t.pumpAndSettle();

    expect(repositorio.guardados, hasLength(1));
    expect(repositorio.guardados.single.nombre, 'María Rodríguez');
    expect(repositorio.guardados.single.codigo, const CodigoCliente(1));
  });

  testWidgets('sin nombre no guarda y lo dice', (WidgetTester t) async {
    final _ClientesEnMemoria repositorio = _ClientesEnMemoria();
    await _conTamano(t, _telefono);
    await t.pumpWidget(_pantalla(sesion: _gabriela, repositorio: repositorio));

    await t.tap(find.text('Registrar cliente'));
    await t.pumpAndSettle();

    expect(repositorio.guardados, isEmpty);
    expect(find.textContaining('necesita un nombre'), findsOneWidget);
  });

  testWidgets('el rol soporte no puede, y el rechazo viene del núcleo',
      (WidgetTester t) async {
    final _ClientesEnMemoria repositorio = _ClientesEnMemoria();
    await _conTamano(t, _telefono);
    await t.pumpWidget(_pantalla(sesion: _soporte, repositorio: repositorio));

    await t.enterText(find.byType(TextField).first, 'Alguien');
    await t.tap(find.text('Registrar cliente'));
    await t.pumpAndSettle();

    expect(repositorio.guardados, isEmpty);
    expect(find.textContaining('Su rol no permite'), findsOneWidget,
        reason: 'La pantalla no decide si se puede: se lo pregunta al control de acceso. Si '
            'decidiera acá, habría que repetir la regla en cada interfaz.');
  });

  testWidgets('el tramo agotado se explica sin prometer ampliar el rango',
      (WidgetTester t) async {
    final _ClientesEnMemoria repositorio = _ClientesEnMemoria();
    await _conTamano(t, _telefono);
    await t.pumpWidget(_pantalla(
      sesion: _gabriela,
      repositorio: repositorio,
      secuencia: _SecuenciaEnMemoria(agotada: true),
    ));

    await t.enterText(find.byType(TextField).first, 'Alguien');
    await t.tap(find.text('Registrar cliente'));
    await t.pumpAndSettle();

    expect(find.textContaining('soporte'), findsOneWidget);
    expect(find.textContaining('ampliar'), findsNothing);
  });

  testWidgets('un fallo de la base se explica en vez de no hacer nada',
      (WidgetTester t) async {
    final _ClientesEnMemoria repositorio = _ClientesEnMemoria()..fallaAlEscribir = true;
    await _conTamano(t, _telefono);
    await t.pumpWidget(_pantalla(sesion: _gabriela, repositorio: repositorio));

    await t.enterText(find.byType(TextField).first, 'María Rodríguez');
    await t.tap(find.text('Registrar cliente'));
    await t.pumpAndSettle();

    expect(repositorio.guardados, isEmpty);
    expect(find.textContaining('No se pudo guardar'), findsOneWidget);
    expect(find.byType(FormularioDeCliente), findsOneWidget,
        reason: 'La pantalla se queda, con los datos escritos y el mensaje. Cerrarla obligaría '
            'a volver a escribir todo.');
  });

  group('el código no es editable', () {
    testWidgets('al editar se muestra y no hay campo que lo escriba', (WidgetTester t) async {
      final Cliente existente = Cliente(
        id: 'id-cliente',
        codigo: const CodigoCliente(42),
        nombre: 'María Rodríguez',
        creadoEn: _ahora,
      );
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
        sesion: _gabriela,
        repositorio: _ClientesEnMemoria(existente),
        existente: existente,
      ));

      expect(find.text('Código 0042'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(3),
          reason: 'Nombre, WhatsApp y correo. Un cuarto campo sería el código, y escribirlo '
              'es justamente lo que el requisito prohíbe.');
    });

    testWidgets('al guardar los cambios el código sigue siendo el mismo',
        (WidgetTester t) async {
      final Cliente existente = Cliente(
        id: 'id-cliente',
        codigo: const CodigoCliente(42),
        nombre: 'María Rodríguez',
        creadoEn: _ahora,
      );
      final _ClientesEnMemoria repositorio = _ClientesEnMemoria(existente);
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(
        sesion: _gabriela,
        repositorio: repositorio,
        existente: existente,
      ));

      await t.enterText(find.byType(TextField).first, 'María R. Solano');
      await t.tap(find.text('Guardar cambios'));
      await t.pumpAndSettle();

      final Cliente despues = (await repositorio.porId('id-cliente'))!;
      expect(despues.nombre, 'María R. Solano');
      expect(despues.codigo, const CodigoCliente(42));
      expect(despues.creadoEn, _ahora);
    });
  });

  testWidgets('cambiar solo el correo también avisa antes de salir',
      (WidgetTester t) async {
    final Cliente ana = Cliente(
        id: 'c-1',
        codigo: const CodigoCliente(1),
        nombre: 'Ana Mora',
        creadoEn: DateTime.utc(2026, 8, 20));
    await _conTamano(t, _telefono);
    await t.pumpWidget(
        _pantalla(sesion: _gabriela, repositorio: _ClientesEnMemoria(ana), existente: ana));

    await t.enterText(find.byType(TextField).last, 'ana@ejemplo.com');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();

    expect(find.text('¿Salir sin guardar?'), findsOneWidget);
  });

  group('la disposición', () {
    testWidgets('en el teléfono los campos van apilados y guardar queda abajo',
        (WidgetTester t) async {
      await _conTamano(t, _telefono);
      await t.pumpWidget(_pantalla(sesion: _gabriela, repositorio: _ClientesEnMemoria()));

      final List<Offset> campos = t
          .widgetList<TextField>(find.byType(TextField))
          .map((TextField campo) => t.getTopLeft(find.byWidget(campo)))
          .toList();

      expect(campos.map((Offset o) => o.dx).toSet(), hasLength(1));
      expect(campos[0].dy, lessThan(campos[1].dy));
      expect(campos[1].dy, lessThan(campos[2].dy));

      final double guardar = t.getCenter(find.text('Registrar cliente')).dy;
      expect(guardar, greaterThan(_telefono.height * 0.75),
          reason: 'El requisito no funcional pide que la aplicación se use cómodamente con una mano. Un botón '
              'de guardar arriba obliga a estirar el pulgar o a usar la otra mano.');
    });

    testWidgets('en escritorio es el mismo widget, no una implementación aparte',
        (WidgetTester t) async {
      await _conTamano(t, _escritorio);
      await t.pumpWidget(_pantalla(sesion: _gabriela, repositorio: _ClientesEnMemoria()));

      expect(find.byType(FormularioDeCliente), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(3));
      expect(find.text('Registrar cliente'), findsOneWidget);
    });

    testWidgets('el formulario no se estira a lo ancho de un monitor', (WidgetTester t) async {
      await _conTamano(t, _escritorio);
      await t.pumpWidget(_pantalla(sesion: _gabriela, repositorio: _ClientesEnMemoria()));

      final Size campo = t.getSize(find.byType(TextField).first);
      expect(campo.width, lessThan(_escritorio.width / 2));
    });
  });
}
