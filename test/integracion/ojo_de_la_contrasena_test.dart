@Timeout(Duration(minutes: 3))
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/entrada/campo_secreto.dart';
import 'package:fertelotrae/adaptadores/salida/sistema/bloqueo_de_capturas.dart';

import 'aplicacion_armada.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  /// Lo que se le pidió a Android, en orden.
  List<String> canal(WidgetTester t) {
    final List<String> pedidos = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(BloqueoDeCapturas.canal,
        (MethodCall llamada) async {
      pedidos.add(llamada.method);
      return null;
    });
    addTearDown(() =>
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(BloqueoDeCapturas.canal, null));
    return pedidos;
  }

  /// Todos los secretos a la vista tienen su ojo, y cada uno muestra solo el suyo.
  Future<void> cadaUnoConSuOjo(WidgetTester t, AplicacionArmada app, int cuantos) async {
    final Finder secretos = find.byType(CampoSecreto);
    expect(secretos, findsNWidgets(cuantos));
    List<bool> ocultos() => <bool>[
          for (int i = 0; i < cuantos; i++)
            t
                .widget<TextField>(
                    find.descendant(of: secretos.at(i), matching: find.byType(TextField)))
                .obscureText,
        ];

    for (int i = 0; i < cuantos; i++) {
      await app.tocarEn(
          find.descendant(of: secretos.at(i), matching: find.byTooltip('Mostrar')));
      expect(ocultos(), <bool>[for (int j = 0; j < cuantos; j++) j != i]);
      await app.tocarEn(
          find.descendant(of: secretos.at(i), matching: find.byTooltip('Ocultar')));
      expect(ocultos(), everyElement(isTrue));
    }
    expect(t.takeException(), isNull);
  }

  testWidgets('al entrar, al cambiarla y al confirmar, en un teléfono chico con letra grande',
      (WidgetTester t) async {
    ventanaChica(t);
    await letrasDeVerdad(t);
    final List<String> pedidos = canal(t);
    final AplicacionArmada app = AplicacionArmada(t);
    await app.armar();

    await cadaUnoConSuOjo(t, app, 1);
    expect(pedidos, <String>['bloquear', 'permitir']);

    await app.tocarEn(find.byTooltip('Mostrar'));
    await t.enterText(find.byType(TextField).last, 'una-que-no-es');
    await t.pump();
    expect(t.widget<TextField>(find.byType(TextField).last).obscureText, isFalse);
    await t.ensureVisible(find.text('Entrar'));
    await t.tap(find.text('Entrar'));
    await t.pump();
    expect(find.text('Verificando…'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField).last).obscureText, isTrue);
    expect(t.widget<IconButton>(find.byType(IconButton)).onPressed, isNull);
    await app.real();

    expect(app.arranque.bloquearCapturas, app.d.bloquearCapturas);

    pedidos.clear();
    await app.tocarEn(find.byTooltip('Mostrar'));
    await app.ingresar();
    expect(find.text('Hola, Rafael'), findsOneWidget);
    expect(pedidos, <String>['bloquear', 'permitir']);

    await app.menu();
    await app.tocar('Cambiar mi contraseña');
    await cadaUnoConSuOjo(t, app, 3);

    expect(
      <String?>[
        for (final Element e in find
            .descendant(of: find.byType(IconButton), matching: find.byIcon(Icons.visibility))
            .evaluate())
          (e.widget as Icon).semanticLabel,
      ],
      <String>['La que tiene ahora', 'Contraseña', 'Repita la contraseña'],
    );
    await app.cerrar();
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('en el diálogo que confirma la identidad, y al cancelarlo se suelta el bloqueo',
      (WidgetTester t) async {
    final List<String> pedidos = canal(t);
    const MethodChannel huella = MethodChannel('plugins.flutter.io/local_auth');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(huella, (_) async => true);
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(huella, null));
    final AplicacionArmada app = AplicacionArmada(t);
    await app.armar();
    await app.ingresar();
    await app.menu();
    await app.tocar('Entrar con este equipo');
    pedidos.clear();
    await app.tocar('Activar');
    await cadaUnoConSuOjo(t, app, 1);

    pedidos.clear();
    await app.tocarEn(find.byTooltip('Mostrar'));
    await app.tocar('Cancelar');
    expect(find.byType(CampoSecreto), findsNothing);
    expect(pedidos, <String>['bloquear', 'permitir']);
    await app.cerrar();
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
