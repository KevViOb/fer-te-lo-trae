import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/entrada/pantallas_de_base_sin_abrir.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/recuperar_base_danada.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/base_apartada.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/propietario_en_la_copia.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/restaurador_de_la_base.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/dobles_de_respaldos.dart';
import 'deshacer.dart';

const String _contrasena = 'la-del-propietario';

class _Recuperacion implements RecuperacionDeLaBase {
  int puestas = 0;
  int apartadas = 0;
  Object? fallo;

  @override
  Future<void> reemplazarPor(ContenidoDeRespaldo contenido,
      {required AsientoBitacora asiento}) async {
    if (fallo case final Object que) {
      throw que;
    }
    puestas++;
  }

  @override
  Future<void> apartar() async {
    if (fallo case final Object que) {
      throw que;
    }
    apartadas++;
  }
}

class _Dueno implements PropietarioEnLaCopia {
  _Dueno(this.usuario);

  final Usuario usuario;

  @override
  Usuario? de(ContenidoDeRespaldo contenido) => usuario;
}

class _Copias extends CopiasEnMemoria {
  bool fallaLaLista = false;

  @override
  Future<List<CopiaGuardada>> listar() async {
    if (fallaLaLista) {
      throw StateError('C:/ruta/secreta');
    }
    return lista;
  }
}

CopiaGuardada _copia(int dia, {bool ilegible = false}) => CopiaGuardada(
      id: 'c$dia',
      momento: DateTime(2026, 12, dia, 10, 30).toUtc(),
      equipo: ilegible ? null : EquipoDelNegocio.computadora,
      esquema: ilegible ? null : 20,
    );

class _Banco {
  final _Copias copias = _Copias();
  final _Recuperacion recuperacion = _Recuperacion();
  final RelojFijo reloj = RelojFijo(DateTime.utc(2026, 12, 24, 15));
  late final RecuperarBaseDanada recuperar;
  int recuperadas = 0;
  int conArchivo = 0;

  Future<void> preparar() async {
    const List<int> sal = <int>[7, 7, 7, 7];
    final List<int> hash = await DerivadorFalso().derivar(
        contrasena: _contrasena, sal: sal, parametros: PoliticaContrasena.vigentes);
    copias.lista = <CopiaGuardada>[_copia(23), _copia(22, ilegible: true)];
    copias.alLeer = contenidoFicticio(conAcceso: true);
    recuperar = RecuperarBaseDanada(
      copias: copias,
      recuperacion: recuperacion,
      propietario: _Dueno(Usuario(
        id: 'id-rafael',
        nombre: 'rafael',
        rol: Rol.propietario,
        credencial: Credencial(parametros: PoliticaContrasena.vigentes, sal: sal, hash: hash),
      )),
      autenticacion: Autenticacion(DerivadorFalso()),
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    );
  }

  Widget pantalla({bool falta = false}) => PantallaDeRecuperacionDeBase(
        recuperar: recuperar,
        reloj: reloj,
        faltaLaBase: falta,
        alRecuperar: () => recuperadas++,
        alSeguirConArchivo: () => conArchivo++,
      );
}

Future<_Banco> _banco() async {
  final _Banco b = _Banco();
  await b.preparar();
  return b;
}

Future<void> _montar(WidgetTester t, Widget pantalla) async {
  await t.pumpWidget(MaterialApp(home: pantalla));
  await t.pumpAndSettle();
}

Future<void> _tocar(WidgetTester t, String texto) async {
  await t.ensureVisible(find.text(texto));
  await t.pumpAndSettle();
  await t.tap(find.text(texto));
  await t.pumpAndSettle();
}

Future<void> _usarCopia(WidgetTester t, String contrasena) async {
  await t.ensureVisible(find.byKey(const Key('contrasenaDeLaCopia')));
  await t.enterText(find.byKey(const Key('contrasenaDeLaCopia')), contrasena);
  await _tocar(t, 'Recuperar con esta copia');
}

void main() {
  testWidgets('dice qué pasó, que nada se borra, y lista las copias con fecha y equipo',
      (WidgetTester t) async {
    final _Banco b = await _banco();
    await _montar(t, b.pantalla());

    expect(find.textContaining('está dañada'), findsWidgets);
    expect(find.textContaining('Nada se borra'), findsOneWidget);
    expect(find.text('Copia del 23/12/2026 a las 10:30'), findsOneWidget);
    expect(find.text('Computadora'), findsOneWidget);
    expect(find.text('Está dañada: no se puede usar'), findsOneWidget);
  });

  testWidgets('si la base falta, no dice que está dañada', (WidgetTester t) async {
    final _Banco b = await _banco();
    await _montar(t, b.pantalla(falta: true));

    expect(find.text('No se encontró la información de este equipo'), findsOneWidget);
  });

  testWidgets('una copia ilegible se ve pero no se elige', (WidgetTester t) async {
    final _Banco b = await _banco();
    await _montar(t, b.pantalla());
    await _tocar(t, 'Copia del 22/12/2026 a las 10:30');

    expect(find.byKey(const Key('contrasenaDeLaCopia')), findsNothing);
  });

  testWidgets('antes de recuperar dice qué no viene y qué contraseñas valen',
      (WidgetTester t) async {
    final _Banco b = await _banco();
    await _montar(t, b.pantalla());
    await _tocar(t, 'Copia del 23/12/2026 a las 10:30');

    expect(find.textContaining('después de esa hora no viene'), findsOneWidget);
    expect(find.textContaining('las contraseñas que había ese día'), findsOneWidget);
    expect(b.recuperacion.puestas, 0);
  });

  for (final bool conCopia in <bool>[true, false]) {
    testWidgets(
        'si la información ya está bien al ${conCopia ? 'recuperar' : 'apartar'}, '
        'lo dice y solo deja abrir de nuevo', (WidgetTester t) async {
      final _Banco b = await _banco();
      b.recuperacion.fallo = const LaBaseEstaSana();
      await _montar(t, b.pantalla());
      if (conCopia) {
        await _tocar(t, 'Copia del 23/12/2026 a las 10:30');
        await _usarCopia(t, _contrasena);
      } else {
        await _tocar(t, 'Seguir con un archivo');
        await _tocar(t, 'Seguir');
      }

      expect(find.text('La información ya está bien'), findsOneWidget);
      expect(find.textContaining('No se cambió nada'), findsOneWidget);
      expect(find.textContaining('dañada'), findsNothing);
      expect(find.text('Recuperar con esta copia'), findsNothing);
      expect(find.text('Seguir con un archivo'), findsNothing);
      expect(b.recuperadas, 0);

      await _tocar(t, 'Abrir de nuevo');
      expect(b.recuperadas, 1);
      expect(b.conArchivo, 0, reason: 'no es una instalación nueva');
    });
  }

  for (final bool conCopia in <bool>[true, false]) {
    testWidgets(
        'con otra recuperación andando, al ${conCopia ? 'recuperar' : 'apartar'} pide esperar',
        (WidgetTester t) async {
      final _Banco b = await _banco();
      b.recuperacion.fallo = const RecuperacionEnCurso();
      await _montar(t, b.pantalla());
      if (conCopia) {
        await _tocar(t, 'Copia del 23/12/2026 a las 10:30');
        await _usarCopia(t, _contrasena);
      } else {
        await _tocar(t, 'Seguir con un archivo');
        await _tocar(t, 'Seguir');
      }

      expect(find.textContaining('Ya hay una recuperación en marcha'), findsOneWidget);
      expect(b.recuperadas + b.conArchivo, 0);
    });
  }

  testWidgets('antes de seguir con un archivo, dice que hay copias y que puede cancelar',
      (WidgetTester t) async {
    final _Banco b = await _banco();
    await _montar(t, b.pantalla());
    await _tocar(t, 'Seguir con un archivo');

    expect(find.textContaining('En este equipo hay copias'), findsOneWidget);
    expect(find.textContaining('«Cancelar» y use una'), findsOneWidget);
  });

  testWidgets('sin copias que sirvan no las menciona', (WidgetTester t) async {
    final _Banco b = await _banco();
    b.copias.lista = <CopiaGuardada>[_copia(22, ilegible: true)];
    await _montar(t, b.pantalla());
    await _tocar(t, 'Seguir con un archivo');

    expect(find.textContaining('En este equipo hay copias'), findsNothing);
  });

  testWidgets('tras fallar, deshacer no devuelve la contraseña de la copia',
      (WidgetTester t) async {
    final _Banco b = await _banco();
    b.recuperacion.fallo = const RestauracionSinTerminar();
    await _montar(t, b.pantalla());
    await _tocar(t, 'Copia del 23/12/2026 a las 10:30');
    final Finder campo = find.byKey(const Key('contrasenaDeLaCopia'));
    await escribirSecreto(t, campo, _contrasena);
    await _tocar(t, 'Recuperar con esta copia');
    expect(find.textContaining('está en uso'), findsOneWidget);

    await sinNadaQueDeshacer(t, campo);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('la contraseña no queda escrita al fallar ni al elegir otra copia',
      (WidgetTester t) async {
    final _Banco b = await _banco();
    await _montar(t, b.pantalla());
    String escrita() => escritoEn(t, find.byKey(const Key('contrasenaDeLaCopia')));
    await _tocar(t, 'Copia del 23/12/2026 a las 10:30');
    await _usarCopia(t, 'otra');
    expect(escrita(), isEmpty);

    await t.enterText(find.byKey(const Key('contrasenaDeLaCopia')), 'a medias');
    await _tocar(t, 'Elegir otra copia');
    await _tocar(t, 'Copia del 23/12/2026 a las 10:30');
    expect(escrita(), isEmpty);
    expect(find.textContaining('no es la de esa copia'), findsNothing);
  });

  testWidgets('si la información está en uso, lo dice y deja reintentar', (WidgetTester t) async {
    final _Banco b = await _banco();
    b.recuperacion.fallo = const RestauracionSinTerminar();
    await _montar(t, b.pantalla());
    await _tocar(t, 'Copia del 23/12/2026 a las 10:30');
    await _usarCopia(t, _contrasena);

    expect(find.textContaining('está en uso'), findsOneWidget);
    b.recuperacion.fallo = null;
    await _usarCopia(t, _contrasena);
    expect(b.recuperadas, 1);
  });

  testWidgets('con la contraseña de la copia se recupera', (WidgetTester t) async {
    final _Banco b = await _banco();
    await _montar(t, b.pantalla());
    await _tocar(t, 'Copia del 23/12/2026 a las 10:30');
    await _usarCopia(t, _contrasena);

    expect(b.recuperacion.puestas, 1);
    expect(b.recuperadas, 1);
  });

  testWidgets('varias equivocadas seguidas: hay que esperar, con la misma instancia',
      (WidgetTester t) async {
    final _Banco b = await _banco();
    await _montar(t, b.pantalla());
    await _tocar(t, 'Copia del 23/12/2026 a las 10:30');
    for (int i = 0; i < 8; i++) {
      await _usarCopia(t, 'mal');
    }

    expect(find.textContaining('Demasiados intentos. Espere '), findsOneWidget);
    expect(b.recuperacion.puestas, 0);
  });

  testWidgets('una equivocada lo dice', (WidgetTester t) async {
    final _Banco b = await _banco();
    await _montar(t, b.pantalla());
    await _tocar(t, 'Copia del 23/12/2026 a las 10:30');
    await _usarCopia(t, 'mal');

    expect(find.textContaining('no es la de esa copia'), findsOneWidget);
  });

  testWidgets('un fallo al recuperar no muestra rutas y deja reintentar', (WidgetTester t) async {
    final _Banco b = await _banco();
    b.recuperacion.fallo = StateError('C:/ruta/secreta');
    await _montar(t, b.pantalla());
    await _tocar(t, 'Copia del 23/12/2026 a las 10:30');
    await _usarCopia(t, _contrasena);

    expect(find.textContaining('La información no se borró'), findsOneWidget);
    expect(find.textContaining('secreta'), findsNothing);
    b.recuperacion.fallo = null;
    await _usarCopia(t, _contrasena);
    expect(b.recuperadas, 1);
  });

  testWidgets('seguir con un archivo se confirma y aparta', (WidgetTester t) async {
    final _Banco b = await _banco();
    await _montar(t, b.pantalla());
    await _tocar(t, 'Seguir con un archivo');
    expect(b.recuperacion.apartadas, 0);
    await _tocar(t, 'Cancelar');
    await _tocar(t, 'Seguir con un archivo');
    await _tocar(t, 'Seguir');

    expect(b.recuperacion.apartadas, 1);
    expect(b.conArchivo, 1);
  });

  testWidgets('si la lista falla no dice que no hay copias, y deja reintentar',
      (WidgetTester t) async {
    final _Banco b = await _banco();
    b.copias.fallaLaLista = true;
    await _montar(t, b.pantalla());

    expect(find.text('No hay copias en este equipo.'), findsNothing);
    expect(find.textContaining('No se pudieron revisar las copias'), findsOneWidget);
    expect(find.textContaining('secreta'), findsNothing);
    b.copias.fallaLaLista = false;
    await _tocar(t, 'Reintentar');
    expect(find.text('Copia del 23/12/2026 a las 10:30'), findsOneWidget);
  });

  testWidgets('la base más nueva, la copia previa fallida y otro fallo son tres mensajes',
      (WidgetTester t) async {
    await _montar(t, const PantallaDeBaseMasNueva());
    expect(find.textContaining('versión más reciente'), findsWidgets);
    expect(find.text('Reintentar'), findsNothing);

    int veces = 0;
    await _montar(t, PantallaDeBaseSinAbrir.sinCopiaPrevia(alReintentar: () async => veces++));
    expect(find.textContaining('copia antes de actualizar'), findsOneWidget);
    await _tocar(t, 'Reintentar');

    await _montar(
        t,
        PantallaDeBaseSinAbrir.falloAlAbrir(
            alReintentar: () async => throw StateError('C:/ruta/secreta')));
    expect(find.text('No se pudo abrir la información'), findsOneWidget);
    await _tocar(t, 'Reintentar');
    expect(find.text('Tampoco se pudo esta vez.'), findsOneWidget);
    expect(find.textContaining('secreta'), findsNothing);
    expect(veces, 1);
  });

  testWidgets('en 320x568, letra al doble y teclado, se recupera sin desbordes',
      (WidgetTester t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    t.view.viewInsets = const FakeViewPadding(bottom: 250);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final _Banco b = await _banco();
    await _montar(t, b.pantalla());
    await _tocar(t, 'Copia del 23/12/2026 a las 10:30');
    await _usarCopia(t, _contrasena);

    expect(b.recuperadas, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('en 320x568 con la letra al doble, las otras salidas también se tocan',
      (WidgetTester t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final _Banco b = await _banco();
    await _montar(t, b.pantalla());
    await _tocar(t, 'Seguir con un archivo');
    await _tocar(t, 'Seguir');
    expect(b.conArchivo, 1);

    int recuperar = 0;
    await _montar(
        t,
        PantallaDeBaseSinAbrir.falloAlAbrir(
            alReintentar: () async {}, alRecuperar: () => recuperar++));
    await _tocar(t, 'Recuperar desde una copia o un archivo');
    expect(recuperar, 1);
    expect(t.takeException(), isNull);
  });
}

