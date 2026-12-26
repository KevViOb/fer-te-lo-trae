import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/entrada/campo_secreto.dart';
import 'package:fertelotrae/adaptadores/entrada/sin_capturas.dart';

import 'deshacer.dart';

final Finder _campo = find.byType(CampoSecreto);

Future<TextEditingController> _montar(WidgetTester t) async {
  final TextEditingController controlador = TextEditingController();
  await t.pumpWidget(MaterialApp(
    home: Scaffold(
      body: CampoSecreto(
        controller: controlador,
        decoration: const InputDecoration(labelText: 'Contraseña'),
      ),
    ),
  ));
  return controlador;
}

/// Lo que el ojo le pide a la plataforma.
class _Plataforma {
  int sinCapturas = 0;
  Completer<void>? puerta;
  bool falla = false;

  Future<void> bloquear(bool bloquear) async {
    sinCapturas += bloquear ? 1 : -1;
    await puerta?.future;
    if (falla) {
      throw PlatformException(code: 'no-se-pudo');
    }
  }
}

Future<(TextEditingController, _Plataforma)> _conOjo(WidgetTester t,
    {bool ocupado = false, bool enabled = true, TextEditingController? controlador}) async {
  final TextEditingController elDe = controlador ?? TextEditingController();
  final _Plataforma plataforma = _Plataforma();
  await t.pumpWidget(CapturasDePantalla(
    bloquear: plataforma.bloquear,
    child: MaterialApp(
      home: Scaffold(
        body: Column(children: <Widget>[
          CampoSecreto(
            controller: elDe,
            ocupado: ocupado,
            enabled: enabled,
            decoration: const InputDecoration(labelText: 'Contraseña'),
          ),
          const TextField(key: Key('el-que-sigue')),
        ]),
      ),
    ),
  ));
  return (elDe, plataforma);
}

Future<void> _tocarElOjo(WidgetTester t, String rotulo) async {
  await t.tap(find.byTooltip(rotulo));
  await t.pumpAndSettle();
}

bool _oculta(WidgetTester t) => t
    .widget<TextField>(find.descendant(of: _campo, matching: find.byType(TextField)))
    .obscureText;

void main() {
  final TargetPlatformVariant windows = TargetPlatformVariant.only(TargetPlatform.windows);

  testWidgets('vaciado no se deshace, ni si el cambio recién escrito no se había anotado',
      (WidgetTester t) async {
    final TextEditingController controlador = await _montar(t);
    await escribirSecreto(t, _campo, 'la-contrasena');
    await t.enterText(_campo, 'la-contrasena-1');
    await t.pump(const Duration(milliseconds: 50));

    controlador.clear();
    await t.pump(const Duration(seconds: 1));

    await sinNadaQueDeshacer(t, _campo);
  }, variant: windows);

  testWidgets('tampoco al volver de otra pantalla', (WidgetTester t) async {
    final TextEditingController controlador = await _montar(t);
    await escribirSecreto(t, _campo, 'la-contrasena');
    final NavigatorState navegador = t.state(find.byType(Navigator));
    navegador.push(MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await t.pumpAndSettle();
    controlador.clear();
    navegador.pop();
    await t.pumpAndSettle();

    await sinNadaQueDeshacer(t, _campo);
  }, variant: windows);

  testWidgets('vaciado con el cursor puesto, se sigue pudiendo escribir', (WidgetTester t) async {
    final TextEditingController controlador = await _montar(t);
    await escribirSecreto(t, _campo, 'una');

    controlador.clear();
    await t.pump();
    await t.pump();
    expect(t.testTextInput.hasAnyClients, isTrue);
    t.testTextInput.enterText('otra');
    await t.pump();

    expect(controlador.text, 'otra');
  }, variant: windows);

  testWidgets('mientras hay texto, deshacer sigue como en cualquier campo', (WidgetTester t) async {
    final TextEditingController controlador = await _montar(t);
    await escribirSecreto(t, _campo, 'una');

    expect(controlador.text, 'una');
    expect(t.widget<TextField>(find.byType(TextField)).obscureText, isTrue);
    expect(t.widget<TextField>(find.byType(TextField)).autofillHints, isNull);
  }, variant: windows);

  group('el ojo', () {
    testWidgets('empieza oculta, se muestra y se vuelve a ocultar, sin capturas a la vista',
        (WidgetTester t) async {
      final (TextEditingController controlador, _Plataforma plataforma) = await _conOjo(t);
      await t.enterText(_campo, 'la-contrasena');
      expect(_oculta(t), isTrue);
      expect(plataforma.sinCapturas, 0);

      await _tocarElOjo(t, 'Mostrar');
      expect(_oculta(t), isFalse);
      expect(plataforma.sinCapturas, 1);
      final TextField campo = t.widget(find.byType(TextField).first);
      expect(campo.autocorrect, isFalse);
      expect(campo.enableSuggestions, isFalse);
      expect(campo.enableIMEPersonalizedLearning, isFalse);
      expect(campo.autofillHints, isNull);

      await _tocarElOjo(t, 'Ocultar');
      expect(_oculta(t), isTrue);
      expect(plataforma.sinCapturas, 0);
      expect(controlador.text, 'la-contrasena');
    });

    testWidgets('no se muestra hasta que no se pueda capturar la pantalla', (WidgetTester t) async {
      final (_, _Plataforma plataforma) = await _conOjo(t);
      plataforma.puerta = Completer<void>();

      await _tocarElOjo(t, 'Mostrar');
      expect(_oculta(t), isTrue);

      plataforma.puerta!.complete();
      await t.pumpAndSettle();
      expect(_oculta(t), isFalse);
    });

    testWidgets('al vaciarse se oculta: la que venga después no nace a la vista',
        (WidgetTester t) async {
      final (TextEditingController controlador, _Plataforma plataforma) = await _conOjo(t);
      await t.enterText(_campo, 'la-contrasena');
      await _tocarElOjo(t, 'Mostrar');

      controlador.clear();
      await t.pumpAndSettle();

      expect(_oculta(t), isTrue);
      expect(plataforma.sinCapturas, 0);
    });

    testWidgets('mientras se comprueba está oculta y el ojo no responde, y después sigue oculta',
        (WidgetTester t) async {
      final TextEditingController controlador = TextEditingController();
      await _conOjo(t, controlador: controlador);
      await t.enterText(_campo, 'la-contrasena');
      await _tocarElOjo(t, 'Mostrar');

      await _conOjo(t, controlador: controlador, ocupado: true);
      await t.pumpAndSettle();
      expect(_oculta(t), isTrue);
      expect(t.widget<IconButton>(find.byType(IconButton)).onPressed, isNull);

      await _conOjo(t, controlador: controlador);
      await t.pumpAndSettle();
      expect(_oculta(t), isTrue);

      await _conOjo(t, controlador: controlador, enabled: false);
      expect(t.widget<IconButton>(find.byType(IconButton)).onPressed, isNull);
    });

    testWidgets('si no se pudo impedir la captura, no se muestra', (WidgetTester t) async {
      final (_, _Plataforma plataforma) = await _conOjo(t);
      plataforma.falla = true;

      await _tocarElOjo(t, 'Mostrar');

      expect(_oculta(t), isTrue);
    });

    testWidgets('al pasarse a otra ventana se oculta, y al volver se puede ver otra vez',
        (WidgetTester t) async {
      await _conOjo(t);
      await t.enterText(_campo, 'la-contrasena');
      await _tocarElOjo(t, 'Mostrar');

      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();

      expect(_oculta(t), isTrue);
      await _tocarElOjo(t, 'Mostrar');
      expect(_oculta(t), isFalse);
    });

    testWidgets('lo que otra persona dejó escrito no se puede ver', (WidgetTester t) async {
      final (TextEditingController controlador, _) = await _conOjo(t);
      IconButton ojo() => t.widget<IconButton>(find.byType(IconButton));

      await t.enterText(_campo, 'la-contra');
      await t.pump(const Duration(seconds: 119));
      await t.enterText(_campo, 'la-contrasena');
      await _tocarElOjo(t, 'Mostrar');
      await t.pump(const Duration(seconds: 110));
      expect(_oculta(t), isFalse);
      await t.pump(const Duration(seconds: 10));
      await t.pumpAndSettle();
      expect(_oculta(t), isTrue);
      expect(ojo().onPressed, isNull);
      expect(controlador.text, 'la-contrasena');

      await t.enterText(_campo, 'la-contrasena-1');
      await t.pump();
      expect(ojo().onPressed, isNull);
      await t.enterText(_campo, '');
      await t.pump();
      await t.enterText(_campo, 'la-mia');
      await _tocarElOjo(t, 'Mostrar');
      expect(_oculta(t), isFalse);
    });

    testWidgets('tampoco lo que ya estaba escrito al abrirse, ni borrando y deshaciendo de un tirón',
        (WidgetTester t) async {
      final TextEditingController controlador = TextEditingController(text: 'la-contrasena');
      await _conOjo(t, controlador: controlador);
      IconButton ojo() => t.widget<IconButton>(find.byType(IconButton));
      expect(ojo().onPressed, isNull);

      controlador.clear();
      controlador.text = 'la-contrasena';
      await t.pumpAndSettle();
      expect(ojo().onPressed, isNull);

      controlador.clear();
      await t.pumpAndSettle();
      expect(ojo().onPressed, isNotNull);
    });

    testWidgets('a la vista no se copia, no se corta y no se ofrece a otras aplicaciones',
        (WidgetTester t) async {
      final TextEditingController controlador = (await _conOjo(t)).$1;
      String? copiado;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform,
          (MethodCall llamada) async {
        if (llamada.method == 'Clipboard.setData') {
          copiado = (llamada.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      await escribirSecreto(t, _campo, 'la-contrasena');
      await _tocarElOjo(t, 'Mostrar');
      expect(t.widget<TextField>(find.byType(TextField).first).keyboardType,
          TextInputType.visiblePassword);

      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      for (final LogicalKeyboardKey tecla in <LogicalKeyboardKey>[
        LogicalKeyboardKey.keyA,
        LogicalKeyboardKey.keyC,
        LogicalKeyboardKey.keyX,
      ]) {
        await t.sendKeyEvent(tecla);
        await t.pump();
      }
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(controlador.selection.end - controlador.selection.start, 'la-contrasena'.length);
      expect(copiado, isNull);
      expect(controlador.text, 'la-contrasena');

      t.state<EditableTextState>(find.byType(EditableText).first).showToolbar();
      await t.pumpAndSettle();
      final AdaptiveTextSelectionToolbar menu = t.widget(find.byType(AdaptiveTextSelectionToolbar));
      expect(
        menu.buttonItems!.map((ContextMenuButtonItem b) => b.type),
        everyElement(isIn(<ContextMenuButtonType>[
          ContextMenuButtonType.paste,
          ContextMenuButtonType.selectAll,
        ])),
      );
    }, variant: windows);

    testWidgets('al dejar la aplicación se oculta, y lo escrito ya no se puede ver', (WidgetTester t) async {
      final (_, _Plataforma plataforma) = await _conOjo(t);
      await t.enterText(_campo, 'la-contrasena');
      await _tocarElOjo(t, 'Mostrar');

      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();

      expect(_oculta(t), isTrue);
      expect(plataforma.sinCapturas, 0);
      expect(t.widget<IconButton>(find.byType(IconButton)).onPressed, isNull);
    });

    testWidgets('al cerrarse la pantalla se vuelve a poder capturar', (WidgetTester t) async {
      final (_, _Plataforma plataforma) = await _conOjo(t);
      await _tocarElOjo(t, 'Mostrar');
      expect(plataforma.sinCapturas, 1);

      await t.pumpWidget(const SizedBox());

      expect(plataforma.sinCapturas, 0);
    });

    testWidgets('tocarlo no quita el cursor, y con Tab se pasa al campo que sigue',
        (WidgetTester t) async {
      await _conOjo(t);
      await t.tap(_campo);
      await t.pump();
      await _tocarElOjo(t, 'Mostrar');
      t.testTextInput.enterText('seguido');
      await t.pump();
      expect(find.text('seguido'), findsOneWidget);

      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      final BuildContext conFoco = FocusManager.instance.primaryFocus!.context!;
      expect(conFoco.findAncestorWidgetOfExactType<TextField>()!.key, const Key('el-que-sigue'));
    }, variant: windows);

    testWidgets('donde no se puede impedir la captura no hay ojo', (WidgetTester t) async {
      await _montar(t);

      expect(find.byType(IconButton), findsNothing);
      expect(_oculta(t), isTrue);
    });
  });
}
