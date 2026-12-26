@Timeout(Duration(minutes: 3))
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/entrada/cuadricula_de_inicio.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_modo_soporte.dart';
import 'package:fertelotrae/adaptadores/salida/sistema/bloqueo_de_capturas.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/iniciar_sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'aplicacion_armada.dart';

const String _puerta = 'Entrar como soporte';
const String _termino = 'Se terminó el modo soporte';
const String _activo = 'Modo soporte activo hasta';

class _App extends AplicacionArmada {
  _App(super.t);

  /// Toca y comprueba que ya se volvió, sin darle tiempo al reloj de la pantalla.
  Future<void> tocarYSalirYa(Finder donde) async {
    await t.ensureVisible(donde);
    await t.pump();
    await t.tap(donde);
    for (int i = 0; i < 60 && find.text('Usuario').evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await t.pump(const Duration(milliseconds: 10));
    }
    expect(find.text('Usuario'), findsOneWidget);
    await real();
  }

  Future<void> alInicio() => tocarEn(find.byTooltip('Ir al inicio'));

  /// Activa desde la pantalla del modo y deja la del código.
  Future<String> activar({String boton = 'Activar modo soporte'}) async {
    await tocar(boton);
    await t.enterText(find.byType(TextField).last, claveDePrueba);
    await tocar('Confirmar');
    final Finder codigo = find.byKey(const Key('codigo-de-soporte'));

    for (int i = 0; i < 20 && codigo.evaluate().isEmpty; i++) {
      await real();
    }
    return t.widget<Text>(codigo).data!;
  }

  Future<String> dejarActivo() async {
    await ingresar();
    await menu();
    await tocar('Modo soporte');
    final String codigo = await activar();
    await tocar('Ya lo anoté');
    await alInicio();
    await salir();
    return codigo;
  }

  Future<void> entrarDeSoporte(String codigo) async {
    await tocar(_puerta);
    await t.enterText(find.byType(TextField), codigo);
    await tocar('Entrar');
  }

  /// Como si hubieran pasado las 72 horas.
  Future<void> vencer() async {
    const int horas = 73 * 3600 * 1000;
    await t.runAsync(() => db.rawUpdate('UPDATE modo_soporte SET activado_en = activado_en - $horas, '
        'vence_en = vence_en - $horas, visto_en = visto_en - $horas'));
  }

  /// Lo que hace la aplicación cuando nadie la toca.
  Future<void> esperar() async {
    await t.pump(const Duration(seconds: 15));
    await real();
  }

  void enElIngresoSinNada() {
    expect(find.textContaining(_termino), findsOneWidget);
    expect(find.text('Usuario'), findsOneWidget);
    expect(find.text('Diagnóstico'), findsNothing);
    expect(find.text('Bitácora'), findsNothing);
    expect(t.state<NavigatorState>(find.byType(Navigator)).canPop(), isFalse);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  testWidgets('sin el modo activo, el ingreso no ofrece entrar como soporte',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();

    expect(find.text('Entrar'), findsOneWidget);
    expect(find.text(_puerta), findsNothing);
    await app.cerrar();
  });

  testWidgets('activar, entrar, mirar, y que el dueño lo vea marcado',
      (WidgetTester t) async {
    final List<String> copiados = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform,
        (MethodCall llamada) async {
      if (llamada.method == 'Clipboard.setData') {
        copiados.add((llamada.arguments as Map<Object?, Object?>)['text']! as String);
      }
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    final _App app = _App(t);
    await app.armar();
    await app.ingresar();
    await app.menu();
    await app.tocar('Modo soporte');
    expect(find.textContaining('No puede vender'), findsOneWidget);

    final String codigo = await app.activar();
    expect(codigo, matches(r'^\w{4}-\w{4}$'));
    expect(find.textContaining('Sirve hasta el'), findsOneWidget);
    expect(find.byTooltip('Ir al inicio'), findsNothing);
    await app.tocar('Ya lo anoté');
    expect(find.text(codigo), findsNothing);
    expect(find.textContaining('Está activo hasta'), findsOneWidget);
    await app.alInicio();
    expect(find.textContaining(_activo), findsOneWidget);
    expect(find.text('Apagar'), findsOneWidget);
    await app.salir();

    await app.tocar(_puerta);
    await t.enterText(find.byType(TextField), 'AAAA-AAAA');
    await app.tocar('Entrar');
    expect(find.text('El código no es correcto.'), findsOneWidget);
    expect(find.text('Diagnóstico'), findsNothing);
    await t.enterText(find.byType(TextField), codigo.toLowerCase());
    await app.tocar('Entrar');

    expect(find.text('Diagnóstico'), findsOneWidget);
    expect(find.text('Bitácora'), findsOneWidget);
    for (final String ajeno in <String>['Facturar', 'Clientes', 'Sincronizar', 'Respaldos']) {
      expect(find.text(ajeno), findsNothing);
    }

    await app.tocar('Diagnóstico');
    expect(find.text('Equipo'), findsOneWidget);
    expect(find.textContaining('afael'), findsNothing);
    await app.tocar('Copiar');
    expect(copiados.single, contains('Equipo: '));
    expect(copiados.single, isNot(contains('rafael')));
    await app.alInicio();
    expect(find.text('Diagnóstico'), findsOneWidget);
    expect(find.text('Usuario'), findsNothing);

    await app.tocar('Bitácora');
    expect(find.text('Modo soporte'), findsWidgets);
    await app.alInicio();
    await app.tocar('Cerrar sesión');
    expect(find.textContaining(_termino), findsNothing);

    await app.ingresar();
    await app.tocar('Bitácora');

    expect(find.text('Diagnóstico visto por soporte'), findsOneWidget);
    expect(find.text('Modo soporte'), findsWidgets);
    expect(find.textContaining('Soporte · '), findsWidgets);
    await app.tocar('Diagnóstico visto por soporte');
    expect(find.text('Modo soporte'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('apagar en un toque desde el inicio quita el aviso y la puerta',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivo();
    expect(find.text(_puerta), findsOneWidget);
    await app.ingresar();

    await app.tocar('Apagar');

    expect(find.textContaining(_activo), findsNothing);
    await app.salir();
    expect(find.text(_puerta), findsNothing);
    await app.cerrar();
  });

  testWidgets('dar un código nuevo avisa que el anterior deja de servir',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    final String viejo = await app.dejarActivo();
    await app.ingresar();
    await app.menu();
    await app.tocar('Modo soporte');
    expect(find.textContaining('el anterior deja de servir'), findsOneWidget);

    final String nuevo = await app.activar(boton: 'Dar un código nuevo');
    expect(nuevo, isNot(viejo));
    await app.tocar('Ya lo anoté');
    await app.tocar('Apagar modo soporte');

    expect(find.text('Activar modo soporte'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('Gabriela ve el candado, y el aviso sin el botón de apagar',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar(conGabriela: true);
    await app.dejarActivo();
    await app.ingresar('gabriela');

    expect(find.textContaining(_activo), findsOneWidget);
    expect(find.text('Apagar'), findsNothing);
    await app.menu();
    await app.tocar('Modo soporte');
    expect(find.text('«Modo soporte» es del propietario.'), findsOneWidget);
    expect(find.textContaining('No puede vender'), findsNothing);
    await app.cerrar();
  });

  for (final String donde in <String>['el inicio de soporte', 'Diagnóstico', 'Bitácora']) {
    testWidgets('vencido con $donde a la vista, vuelve solo al ingreso y dice por qué',
        (WidgetTester t) async {
      final _App app = _App(t);
      await app.armar();
      await app.entrarDeSoporte(await app.dejarActivo());
      if (donde != 'el inicio de soporte') {
        await app.tocar(donde);
      }
      await app.esperar();
      expect(find.textContaining(_termino), findsNothing);

      await app.vencer();
      await app.esperar();

      app.enElIngresoSinNada();
      expect(find.text(_puerta), findsNothing);
      await app.cerrar();
    });
  }

  testWidgets('con otro código activado, la sesión se termina sola', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.entrarDeSoporte(await app.dejarActivo());

    await t.runAsync(() => app.db.rawUpdate('UPDATE modo_soporte SET vence_en = vence_en + 60000'));
    await app.esperar();

    app.enElIngresoSinNada();
    await app.cerrar();
  });

  for (final String que in <String>['Ver más', 'Todo', 'un hecho']) {
    testWidgets('vencido, «$que» no muestra lo que ya estaba cargado', (WidgetTester t) async {
      final _App app = _App(t);
      await app.armar();
      final String codigo = await app.dejarActivo();
      await t.runAsync(() async {
        final int ahora = DateTime.now().millisecondsSinceEpoch;
        final Batch lote = app.db.batch();
        for (int i = 0; i < 260; i++) {
          lote.insert('bitacora', <String, Object?>{
            'id': 'relleno-$i',
            'momento': ahora - 1000,
            'autor_id': PersonaDelNegocio.soporte.id,
            'tipo': 'soporte.entrada',
            'detalle': 'relleno',
          });
        }
        await lote.commit(noResult: true);
      });
      await app.entrarDeSoporte(codigo);
      await app.tocar('Bitácora');
      if (que == 'Ver más') {
        await t.scrollUntilVisible(find.textContaining('Ver más'), 600,
            scrollable: find.byType(Scrollable).last, maxScrolls: 100);
      }
      await app.vencer();

      await app.tocarYSalirYa(switch (que) {
        'Ver más' => find.textContaining('Ver más'),
        'Todo' => find.text('Todo'),
        _ => find.byType(ListTile).first,
      });

      app.enElIngresoSinNada();
      await app.cerrar();
    });
  }

  testWidgets('vencido, «Copiar» no copia y vuelve al ingreso', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.entrarDeSoporte(await app.dejarActivo());
    await app.tocar('Diagnóstico');
    await app.vencer();

    await app.tocarYSalirYa(find.text('Copiar'));

    app.enElIngresoSinNada();
    await app.cerrar();
  });

  testWidgets('el aviso del inicio se va solo cuando vence', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivo();
    await app.ingresar();
    expect(find.textContaining(_activo), findsOneWidget);

    await app.vencer();
    await t.pump(const Duration(seconds: 35));
    await app.real();

    expect(find.textContaining(_activo), findsNothing);
    await app.cerrar();
  });

  testWidgets('dos toques seguidos en «Entrar» entran una sola vez', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    final String codigo = await app.dejarActivo();
    await app.tocar(_puerta);
    await t.enterText(find.byType(TextField), codigo);

    await t.tap(find.text('Entrar'));
    await t.tap(find.text('Entrar'));
    await app.real();

    final List<Map<String, Object?>> entradas = (await t.runAsync(() => app.db
        .query('bitacora', where: 'tipo = ?', whereArgs: <Object?>['soporte.entrada'])))!;
    expect(entradas, hasLength(1));
    expect(find.text('Diagnóstico'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('el código se muestra con las capturas bloqueadas y al salir se sueltan',
      (WidgetTester t) async {
    final List<String> pedidos = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(BloqueoDeCapturas.canal,
        (MethodCall llamada) async {
      pedidos.add(llamada.method);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(BloqueoDeCapturas.canal, null));
    final _App app = _App(t);
    await app.armar();
    await app.ingresar();
    await app.menu();
    await app.tocar('Modo soporte');

    await app.activar();
    expect(pedidos.last, 'bloquear');
    await app.tocar('Ya lo anoté');

    expect(pedidos.last, 'permitir');
    await app.cerrar();
  });

  testWidgets('dos toques seguidos en «Activar» piden la contraseña una sola vez',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.ingresar();
    await app.menu();
    await app.tocar('Modo soporte');

    await t.tap(find.text('Activar modo soporte'));
    await t.tap(find.text('Activar modo soporte'));
    await app.real();

    expect(find.text('Confirmar'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('con muchos códigos equivocados se pide esperar', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivo();
    await app.tocar(_puerta);

    for (int i = 0; i < 8 && find.textContaining('Demasiados intentos').evaluate().isEmpty; i++) {
      await t.enterText(find.byType(TextField), 'AAAA-AAAA');
      await app.tocar('Entrar');
    }

    expect(find.textContaining('Demasiados intentos. Espere'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('si no se puede revisar el modo, se entra igual y el inicio deja reintentar',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await t.runAsync(() => app.db.execute('ALTER TABLE modo_soporte RENAME TO aparte'));

    await app.ingresar();
    expect(find.text('Facturar'), findsOneWidget);
    expect(find.text('No se pudo revisar el modo soporte.'), findsOneWidget);
    await app.salir();
    expect(find.text(_puerta), findsNothing);
    await app.ingresar();

    await t.runAsync(() => app.db.execute('ALTER TABLE aparte RENAME TO modo_soporte'));
    await app.tocar('Reintentar');

    expect(find.text('No se pudo revisar el modo soporte.'), findsNothing);
    await app.cerrar();
  });

  for (final String como in <String>['el botón de inicio', 'volver']) {
    testWidgets('mientras se activa, «$como» no saca la pantalla y el código se llega a ver',
        (WidgetTester t) async {
      final _App app = _App(t);
      await app.armar();
      await app.ingresar();
      await app.menu();
      await app.tocar('Modo soporte');
      await app.tocar('Activar modo soporte');
      await t.enterText(find.byType(TextField).last, claveDePrueba);
      await t.tap(find.text('Confirmar'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));

      if (como == 'volver') {
        await t.binding.handlePopRoute();
      } else {
        await t.tap(find.byTooltip('Ir al inicio'));
      }
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Modo soporte'), findsOneWidget);
      if (como != 'volver') {
        expect(find.text('Espere a que termine.'), findsOneWidget);
      }
      final Finder codigo = find.byKey(const Key('codigo-de-soporte'));
      for (int i = 0; i < 20 && codigo.evaluate().isEmpty; i++) {
        await app.real();
      }

      expect(codigo, findsOneWidget);
      await app.tocar('Ya lo anoté');
      if (como == 'volver') {
        await t.binding.handlePopRoute();
        await app.real();
      } else {
        await app.alInicio();
      }
      expect(find.textContaining(_activo), findsOneWidget);
      await app.cerrar();
    });
  }

  testWidgets('«Cerrar sesión» y que termine a la vez deja el ingreso, no una pantalla vacía',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.entrarDeSoporte(await app.dejarActivo());
    await app.vencer();

    await t.tap(find.text('Cerrar sesión'));
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    for (int i = 0; i < 20; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await t.pump(const Duration(milliseconds: 5));
    }
    await app.real();

    expect(find.text('Usuario'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('vencido y sin poder comprobarlo, igual vuelve al ingreso', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    final String codigo = await app.dejarActivo();
    final DateTime vence = DateTime.now().add(const Duration(seconds: 8));
    await t.runAsync(
        () => app.db.rawUpdate('UPDATE modo_soporte SET vence_en = ?', <Object?>[
              vence.millisecondsSinceEpoch
            ]));
    await app.entrarDeSoporte(codigo);
    await app.tocar('Bitácora');
    await app.romper('modo_soporte');
    if (DateTime.now().isBefore(vence.subtract(const Duration(seconds: 2)))) {
      await t.pump(const Duration(seconds: 15));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump();
      expect(find.text('Usuario'), findsNothing);
    }
    await t.runAsync(() => Future<void>.delayed(
        vence.difference(DateTime.now()) + const Duration(seconds: 1)));

    await app.esperar();

    app.enElIngresoSinNada();
    await app.cerrar();
  });

  testWidgets('el menú es un botón con nombre y sus opciones son botones', (WidgetTester t) async {
    final SemanticsHandle lector = t.ensureSemantics();
    final _App app = _App(t);
    await app.armar();
    await app.ingresar();

    expect(t.getSemantics(find.bySemanticsLabel('Menú de Rafael')).flagsCollection.isButton, isTrue);
    await app.menu();
    for (final String opcion in <String>['Usuarios', 'Modo soporte', 'Cerrar sesión']) {
      expect(t.getSemantics(find.text(opcion)).flagsCollection.isButton, isTrue, reason: opcion);
    }
    lector.dispose();
    await app.cerrar();
  });

  for (final (String donde, Size talla) in const <(String, Size)>[
    ('una ventana ancha', Size(1266, 682)),
    ('un teléfono alto', Size(411, 866)),
  ]) {
    testWidgets('en $donde, el aviso de soporte no quita el logotipo ni deja una franja vacía abajo',
        (WidgetTester t) async {
      await letrasDeVerdad(t);
      t.view.physicalSize = talla;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final _App app = _App(t);
      await app.armar();
      await app.ingresar();

      await app.tocar('Este equipo nunca se había usado');
      await t.enterText(find.byType(TextField).last, claveDePrueba);
      await app.tocar('Confirmar');
      for (int i = 0; i < 10 && find.text('Conviene sincronizar primero').evaluate().isNotEmpty; i++) {
        await app.real();
      }
      expect(find.text('Conviene sincronizar primero'), findsNothing);
      final double sin = t.getRect(find.byType(CuadriculaDeInicio)).bottom;
      await app.menu();
      await app.tocar('Modo soporte');
      await app.activar();
      await app.tocar('Ya lo anoté');
      await app.alInicio();
      expect(find.textContaining(_activo), findsOneWidget);

      expect(find.byKey(const Key('logotipo')), findsOneWidget);

      final double bajo = t.getRect(find.byType(CuadriculaDeInicio)).bottom;
      expect(bajo, greaterThanOrEqualTo(sin - 8));
      expect(bajo, lessThanOrEqualTo(talla.height));
      await app.cerrar();
    });
  }

  testWidgets('si no se puede revisar el modo, su pantalla lo dice y deja reintentar',
      (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.ingresar();
    await app.romper('modo_soporte');
    await app.menu();
    await app.tocar('Modo soporte');
    expect(find.text('No se pudo revisar el modo soporte. Intente de nuevo.'), findsOneWidget);
    expect(find.text('Activar modo soporte'), findsNothing);

    await app.reponer('modo_soporte');
    await app.tocar('Reintentar');
    expect(find.text('Está apagado.'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('la pantalla del modo se niega a la colaboradora', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar(conGabriela: true);
    final Sesion gabriela = (await t.runAsync(() async =>
        ((await app.d.iniciarSesion.ejecutar(nombre: 'gabriela', contrasena: claveDePrueba))
                as SesionIniciada)
            .sesion))!;
    await t.pumpWidget(MaterialApp(
      home: PantallaDeModoSoporte(
        sesion: gabriela,
        controlDeAcceso: app.d.controlDeAcceso,
        estado: app.d.estadoDeSoporte,
        activar: app.d.activarSoporte,
        apagar: app.d.apagarSoporte,
        bloquearCapturas: app.d.bloquearCapturas,
      ),
    ));
    await app.real();

    expect(find.text('Su rol no permite esta operación'), findsOneWidget);
    expect(find.text('Activar modo soporte'), findsNothing);
    expect(find.text('Reintentar'), findsNothing);
    await app.cerrar();
  });

  testWidgets('los fallos del diagnóstico se dicen, al leer y al copiar', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.entrarDeSoporte(await app.dejarActivo());
    await app.romper('bitacora');
    await app.tocar('Diagnóstico');
    expect(find.text('No se pudo leer el diagnóstico. Intente de nuevo.'), findsOneWidget);

    await app.reponer('bitacora');
    await app.tocar('Reintentar');
    await app.romper('bitacora');
    await app.tocar('Copiar');
    expect(find.text('No se pudo copiar. Intente de nuevo.'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('si el código no se puede revisar, se dice y no se entra', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    final String codigo = await app.dejarActivo();
    await app.tocar(_puerta);
    await app.romper('modo_soporte');
    await t.enterText(find.byType(TextField), codigo);
    await app.tocar('Entrar');

    expect(find.text('No se pudo revisar el código. Intente de nuevo.'), findsOneWidget);
    expect(find.text('Diagnóstico'), findsNothing);
    await app.cerrar();
  });

  testWidgets('si no se puede apagar desde el aviso, se dice y sigue activo', (WidgetTester t) async {
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivo();
    await app.ingresar();
    await app.romper('bitacora');
    await app.tocar('Apagar');

    expect(find.text('No se pudo apagar. Intente de nuevo.'), findsOneWidget);
    expect(find.textContaining(_activo), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('con los dos avisos en 360x760, «Facturar» sigue a la vista', (WidgetTester t) async {
    await letrasDeVerdad(t);
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final _App app = _App(t);
    await app.armar();
    await app.dejarActivo();
    await app.ingresar();
    expect(find.textContaining(_activo), findsOneWidget);
    expect(find.text('Conviene sincronizar primero'), findsOneWidget);

    expect(t.getRect(find.byKey(const Key('bloque-facturar'))).bottom, lessThanOrEqualTo(760));
    expect(find.text('Facturar').hitTestable(), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('en 320x568 con la letra al doble todo cabe y se toca',
      (WidgetTester t) async {
    ventanaChica(t);
    final SemanticsHandle semantica = t.ensureSemantics();
    final _App app = _App(t);
    await app.armar();

    Future<void> revisar() async {
      expect(t.takeException(), isNull);
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    }

    await app.ingresar();
    await app.menu();
    await app.tocar('Modo soporte');
    await revisar();
    final String codigo = await app.activar();
    await revisar();
    await app.tocar('Ya lo anoté');
    await revisar();
    await app.alInicio();
    expect(t.takeException(), isNull);
    await app.salir();
    await revisar();
    await app.tocar(_puerta);
    await revisar();
    await t.enterText(find.byType(TextField), codigo);
    await app.tocar('Entrar');
    await revisar();
    await app.tocar('Diagnóstico');
    await revisar();
    await app.alInicio();
    await app.tocar('Bitácora');
    expect(t.takeException(), isNull);
    semantica.dispose();
    await app.cerrar();
  });
}
