@Timeout(Duration(minutes: 3))
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/entrada/pantalla_de_ingreso_con_el_equipo.dart';
import 'package:fertelotrae/adaptadores/entrada/aplicacion_fer_te_lo_trae.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import 'aplicacion_armada.dart';
import 'base_sembrada.dart';

const String _opcion = 'Entrar con este equipo';
const String _comoRafael = 'Entrar con este equipo como Rafael';
const String _comoGabriela = 'Entrar con este equipo como Gabriela';
const String _riesgo = 'Quien pueda desbloquear este equipo podrá entrar con su usuario.';

class _App extends AplicacionArmada {
  _App(super.t) {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(_canal, (MethodCall llamada) async {
      switch (llamada.method) {
        case 'isDeviceSupported':
          return tieneHuella;
        case 'authenticate':
          veces++;
          return (await espera?.future) ?? confirma;
        default:
          return null;
      }
    });
    addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(_canal, null));
  }

  static const MethodChannel _canal = MethodChannel('plugins.flutter.io/local_auth');

  bool tieneHuella = true;
  bool confirma = true;
  int veces = 0;

  /// Con esto, el diálogo del sistema queda abierto hasta que se complete.
  Completer<bool>? espera;

  bool get adentro => find.textContaining('Hola, ').evaluate().isNotEmpty;
  String get usuario => t.widget<TextField>(find.byType(TextField).first).controller!.text;

  /// Cerrar la aplicación y volver a abrirla.
  Future<void> reabrir() async {
    await cerrar();
    await t.pumpWidget(AplicacionFerTeLoTrae(d));
    await real();
  }

  Future<void> aLaPantalla() async {
    await menu();
    await tocar(_opcion);
    expect(find.byType(PantallaDeIngresoConElEquipo), findsOneWidget);
  }

  Future<void> activar([String contrasena = claveDePrueba]) async {
    await tocar('Activar');
    await t.enterText(find.byType(TextField).last, contrasena);
    await tocar('Confirmar');
  }

  /// [quien] entra, lo activa y cierra la sesión.
  Future<void> dejarActivado([String quien = 'rafael']) async {
    await ingresar(quien);
    await aLaPantalla();
    await activar();
    await tocarEn(find.byTooltip('Ir al inicio'));
    await salir();
    veces = 0;
  }

  Future<List<Fila>> consultar(String sql) async => (await t.runAsync(() => db.rawQuery(sql)))!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  testWidgets('al volver a abrir, el usuario está escrito y se puede cambiar',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar(conGabriela: true);

    await t.runAsync(() => app.db.delete('ingreso'));
    await app.reabrir();
    expect(app.usuario, '');

    await app.ingresar('gabriela');
    await app.reabrir();

    expect(app.usuario, 'gabriela');
    expect(app.adentro, isFalse);
    expect(find.textContaining(_opcion), findsNothing, reason: 'viene apagado');
    expect(app.veces, 0);
    await app.ingresar();
    expect(find.text('Hola, Rafael'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('si el usuario recordado ya no existe, sale vacío', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar(conGabriela: true);
    await app.ingresar('gabriela');
    await t.runAsync(() => app.db.delete('usuarios',
        where: 'id = ?', whereArgs: <Object?>[PersonaDelNegocio.colaboradora.id]));

    await app.reabrir();

    expect(app.usuario, '');
    await app.cerrar();
  });

  testWidgets('se activa con la contraseña, y al abrir entra sin escribir nada',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.ingresar();
    await app.aLaPantalla();
    expect(find.text(_riesgo), findsOneWidget);
    expect(find.textContaining('anular o corregir facturas'), findsOneWidget);

    await app.activar();
    expect(find.text('Está activado para usted en este equipo.'), findsOneWidget);
    expect(app.veces, 1);

    await app.reabrir();

    expect(app.veces, 2);
    expect(find.text('Hola, Rafael'), findsOneWidget);
    expect(
        (await app.consultar("SELECT detalle FROM bitacora WHERE tipo = 'sesion.iniciada' "
                'ORDER BY rowid DESC LIMIT 1'))
            .single['detalle'],
        contains('con la huella, el rostro o el PIN del equipo'));
    await app.cerrar();
  });

  testWidgets('si se cancela queda la contraseña, y no se vuelve a pedir sola',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivado();
    app.confirma = false;

    await app.reabrir();

    expect(app.veces, 1);
    expect(app.adentro, isFalse);
    expect(find.textContaining('No se confirmó que es usted'), findsOneWidget);
    expect(app.usuario, 'rafael');
    await t.enterText(find.byType(TextField).last, claveDePrueba);
    await app.tocar('Entrar');
    expect(app.adentro, isTrue);
    expect(app.veces, 1);
    await app.cerrar();
  });

  testWidgets('«Cerrar sesión» no pide la huella sola: hay un botón', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();

    await app.dejarActivado();

    expect(app.veces, 0);
    expect(app.adentro, isFalse);
    await app.tocar(_comoRafael);
    expect(app.veces, 1);
    expect(find.text('Hola, Rafael'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('volver de otra pantalla tampoco la pide, aunque el usuario esté borrado',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivado();
    app.confirma = false;
    await app.reabrir();
    expect(app.veces, 1);

    await t.enterText(find.byType(TextField).first, '');
    await app.tocar('Olvidé mi contraseña');
    await app.tocarEn(find.byType(BackButton));

    expect(app.veces, 1);
    expect(app.usuario, '');
    expect(find.text(_comoRafael), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('a quien ya empezó a escribir, o abrió otra pantalla, no se le pone la huella encima',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivado();
    await app.cerrar();
    await t.pumpWidget(AplicacionFerTeLoTrae(app.d));
    await t.enterText(find.byType(TextField).first, 'gabriela');
    await app.real();
    expect(app.veces, 0);
    expect(app.usuario, 'gabriela');

    await app.cerrar();
    await t.pumpWidget(AplicacionFerTeLoTrae(app.d));
    await t.enterText(find.byType(TextField).last, 'algo');
    await app.real();
    expect(app.veces, 0);

    await app.cerrar();
    await t.pumpWidget(AplicacionFerTeLoTrae(app.d));
    await t.tap(find.text('Olvidé mi contraseña'));
    await app.real();
    expect(app.veces, 0);
    await app.cerrar();
  });

  testWidgets('si la última que entró es otra persona no la pide, y el botón dice de quién es',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar(conGabriela: true);
    await app.dejarActivado();
    await app.ingresar('gabriela');

    await app.reabrir();

    expect(app.veces, 0);
    expect(app.usuario, 'gabriela');
    app.confirma = false;
    await app.tocar(_comoRafael);
    expect(app.usuario, 'rafael', reason: 'la contraseña que falta es la suya');
    app.confirma = true;
    await app.tocar(_comoRafael);
    expect(find.text('Hola, Rafael'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('Gabriela ve que lo tiene Rafael, y al activarlo queda solo para ella',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar(conGabriela: true);
    await app.dejarActivado();
    await app.ingresar('gabriela');
    await app.aLaPantalla();
    expect(find.textContaining('Ahora lo tiene activado Rafael'), findsOneWidget);
    expect(find.textContaining('anular o corregir'), findsNothing, reason: 'ella no puede');

    await app.activar();
    await app.reabrir();

    expect(find.text('Hola, Gabriela'), findsOneWidget);
    await app.salir();
    expect(find.text(_comoGabriela), findsOneWidget);
    expect(find.text(_comoRafael), findsNothing);
    await app.cerrar();
  });

  testWidgets('si ya no está activado cuando se toca, lo dice y el botón se va',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivado();
    await t.runAsync(() => app.db.delete('ingreso'));

    await app.tocar(_comoRafael);

    expect(find.textContaining('ya no está activado'), findsOneWidget);
    expect(find.text(_comoRafael), findsNothing);
    expect(app.veces, 0);
    await app.cerrar();
  });

  testWidgets('al apagarlo, la próxima vez pide la contraseña', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivado();
    await app.ingresar();
    await app.aLaPantalla();

    await app.tocar('Apagar');
    expect(find.text('Activar'), findsOneWidget);
    await app.reabrir();

    expect(app.veces, 0);
    expect(app.usuario, 'rafael');
    expect(find.textContaining(_opcion), findsNothing);
    await app.cerrar();
  });

  testWidgets('a los 30 días lo dice y no pide la huella; con la contraseña vuelve a servir',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivado();
    const int dias = 31 * 24 * 3600 * 1000;
    await t.runAsync(
        () => app.db.rawUpdate('UPDATE ingreso SET contrasena_en = contrasena_en - $dias'));

    await app.reabrir();
    expect(app.veces, 0);
    expect(find.textContaining('una vez cada 30 días'), findsOneWidget);

    await app.ingresar();
    await app.reabrir();
    expect(app.veces, 1);
    expect(app.adentro, isTrue);
    await app.cerrar();
  });

  testWidgets('sin huella ni PIN no se ofrece; si los pierde después, lo dice',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    app.tieneHuella = false;
    await app.ingresar();
    await app.aLaPantalla();
    expect(find.textContaining('Este equipo no tiene huella, rostro ni PIN'), findsOneWidget);
    expect(find.text('Activar'), findsNothing);
    await app.tocarEn(find.byTooltip('Ir al inicio'));
    app.tieneHuella = true;
    await app.aLaPantalla();
    await app.activar();

    app.tieneHuella = false;
    await app.reabrir();
    expect(find.textContaining('ya no tiene huella, rostro ni PIN'), findsOneWidget);
    expect(app.adentro, isFalse);
    await app.ingresar();
    await app.aLaPantalla();
    expect(find.textContaining('mientras tanto entra con su contraseña'), findsOneWidget);
    expect(find.text('Apagar'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('la contraseña equivocada y el equipo que no confirma lo dejan apagado, y lo dicen',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.ingresar();
    await app.aLaPantalla();

    await app.tocar('Activar');
    await app.tocar('Cancelar');
    expect(find.textContaining('No se'), findsNothing);
    await app.activar('otra cosa');
    expect(find.text('La contraseña no es correcta.'), findsOneWidget);
    expect(app.veces, 0);
    app.confirma = false;
    await app.activar();
    expect(find.text('No se activó: el equipo no confirmó que es usted.'), findsOneWidget);
    for (int i = 0; i < 5; i++) {
      await app.activar('otra cosa');
    }
    await app.activar();
    expect(find.textContaining('Demasiados intentos. Espere'), findsOneWidget);
    expect(find.text('Activar'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('un segundo toque no pide dos veces, ni se escribe a la vez', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivado();
    app.espera = Completer<bool>();

    await t.tap(find.text(_comoRafael));
    await t.tap(find.text(_comoRafael), warnIfMissed: false);
    await app.real();
    await t.tap(find.text('Verificando…'), warnIfMissed: false);
    await app.real();
    expect(app.veces, 1);
    app.espera!.complete(true);
    await app.real();

    expect(find.text('Hola, Rafael'), findsOneWidget);
    expect(await app.consultar("SELECT id FROM bitacora WHERE detalle LIKE 'Inició sesión con%'"),
        hasLength(1));
    await app.cerrar();
  });

  testWidgets('el botón del equipo descarta la contraseña a medio escribir', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivado();
    app.confirma = false;
    await t.enterText(find.byType(TextField).last, 'a medias');

    await app.tocar(_comoRafael);

    expect(t.widget<TextField>(find.byType(TextField).last).controller!.text, '');
    await app.cerrar();
  });

  testWidgets('mientras se activa no se sale, ni con «atrás» ni al inicio', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.ingresar();
    await app.aLaPantalla();
    app.espera = Completer<bool>();
    await app.activar();

    await t.binding.handlePopRoute();
    await app.real();
    expect(find.byType(PantallaDeIngresoConElEquipo), findsOneWidget);
    await t.tap(find.byTooltip('Ir al inicio'), warnIfMissed: false);
    await app.real();
    expect(find.byType(PantallaDeIngresoConElEquipo), findsOneWidget);

    app.espera!.complete(true);
    await app.real();
    expect(find.text('Apagar'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('si no se puede leer, se entra igual con la contraseña y la pantalla deja reintentar',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.ingresar();
    await app.romper('ingreso');
    await app.aLaPantalla();
    expect(find.text('No se pudo revisar. Intente de nuevo.'), findsOneWidget);
    await app.reponer('ingreso');
    await app.tocar('Reintentar');
    expect(find.text('Activar'), findsOneWidget);

    await app.romper('ingreso');
    await app.reabrir();
    expect(find.text('Entrar'), findsOneWidget);
    expect(app.usuario, '');
    await app.ingresar();
    expect(app.adentro, isTrue, reason: 'tampoco se pudo guardar quién entró');
    await app.reponer('ingreso');
    await app.cerrar();
  });

  testWidgets('si falla al activar o al entrar, lo dice y se puede volver a intentar',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.ingresar();
    await app.aLaPantalla();
    await app.romper('ingreso');
    await app.activar();
    expect(find.text('No se pudo activar. Intente de nuevo.'), findsOneWidget);
    await app.reponer('ingreso');
    await app.activar();
    expect(find.text('Apagar'), findsOneWidget);
    await app.tocarEn(find.byTooltip('Ir al inicio'));
    await app.salir();

    await app.romper('ingreso');
    await app.tocar(_comoRafael);
    expect(find.textContaining('no pudo confirmar que es usted'), findsOneWidget);
    expect(app.adentro, isFalse);
    await app.reponer('ingreso');
    await app.tocar(_comoRafael);
    expect(app.adentro, isTrue);
    await app.cerrar();
  });

  testWidgets('en 320x568 y con la letra al doble entra todo', (WidgetTester t) async {
    await letrasDeVerdad(t);
    ventanaChica(t);
    final _App app = _App(t);
    await app.armar(conGabriela: true);
    await app.dejarActivado();
    expect(find.text(_comoRafael), findsOneWidget);
    await app.ingresar('gabriela');
    await app.aLaPantalla();
    expect(find.textContaining('Ahora lo tiene activado Rafael'), findsOneWidget);
    await app.activar();
    expect(find.text('Apagar'), findsOneWidget);
    expect(t.takeException(), isNull);
    await app.cerrar();
  });
}
