/// Escribir un secreto como lo haría una persona, y comprobar que después no se puede deshacer.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Flutter anota el historial cada medio segundo.
Future<void> escribirSecreto(WidgetTester t, Finder campo, String texto) async {
  await t.ensureVisible(campo);
  await t.pump();
  await t.tap(campo);
  await t.pump(const Duration(seconds: 1));
  await t.enterText(campo, texto);
  await t.pump(const Duration(seconds: 1));
}

String escritoEn(WidgetTester t, Finder campo) => t
    .widget<EditableText>(find.descendant(of: campo, matching: find.byType(EditableText)))
    .controller
    .text;

/// Con el campo vacío, ni el teclado ni el menú del sistema traen de vuelta lo escrito.
Future<void> sinNadaQueDeshacer(WidgetTester t, Finder campo) async {
  await t.ensureVisible(campo);
  await t.pump();
  await t.tap(campo);
  await t.pump(const Duration(seconds: 1));
  expect(escritoEn(t, campo), isEmpty);

  Future<void> conControl(LogicalKeyboardKey tecla) async {
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(tecla);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> delMenu(String direccion) async {
    await t.binding.defaultBinaryMessenger.handlePlatformMessage(
      SystemChannels.undoManager.name,
      SystemChannels.undoManager.codec.encodeMethodCall(
          MethodCall('UndoManagerClient.handleUndo', <String>[direccion])),
      null,
    );
    await t.pump(const Duration(seconds: 1));
  }

  for (int i = 0; i < 3; i++) {
    await conControl(LogicalKeyboardKey.keyZ);
    expect(escritoEn(t, campo), isEmpty, reason: 'Ctrl+Z');
    await delMenu('undo');
    expect(escritoEn(t, campo), isEmpty, reason: 'deshacer del menú');
  }
  await conControl(LogicalKeyboardKey.keyY);
  await delMenu('redo');
  expect(escritoEn(t, campo), isEmpty, reason: 'rehacer');
}
