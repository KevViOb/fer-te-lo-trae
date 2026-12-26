import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/entrada/pantalla_de_emision.dart';

import 'aplicacion_armada.dart';
import 'base_sembrada.dart' show carpetaTemporal;

/// El diálogo del sistema.
class _Dialogo extends FilePickerPlatform {
  _Dialogo(this.carpeta);

  final Directory carpeta;
  final List<String> pedidos = <String>[];
  Uint8List? bytes;

  /// Si está, el diálogo sigue abierto hasta que la prueba lo suelte.
  Completer<void>? abierto;

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    pedidos.add('$dialogTitle · $fileName · $mimeType · ${windowsOptions.saveExtensions}');
    this.bytes = bytes;
    await abierto?.future;
    final File destino = File('${carpeta.path}/$fileName')..writeAsBytesSync(bytes);
    return destino.uri;
  }
}

String _pedido(String numero) => 'Guardar el PDF · $numero.pdf · application/pdf · [pdf]';

Future<void> _hastaRevisar(AplicacionArmada app, {required bool cotizacion}) async {
  await app.tocar(cotizacion ? 'Nueva cotización' : 'Nueva factura');
  await app.t.enterText(
      find.widgetWithText(TextField, cotizacion ? 'Qué se cotiza' : 'Qué se vendió'), 'Tenis');
  await app.t.enterText(find.widgetWithText(TextField, 'Precio unitario'), '30000');
  await app.tocar(cotizacion ? 'Agregar a la cotización' : 'Agregar a la factura');
  await app.tocarEn(find.byKey(const Key('confirmar-descuento')));
  await app.tocar('Revisar y emitir');
  await app.tocarEn(find.byKey(const Key('confirmar-envio')));
  await app.tocarEn(find.byKey(const Key('confirmar-descuento')));
}

Future<void> _vender(AplicacionArmada app) async {
  await _hastaRevisar(app, cotizacion: false);
  await app.tocar('Continuar al cobro');
  await app.tocarEn(find.text('SINPE Móvil'));
  await app.t.enterText(find.byKey(const Key('monto-pago')), '30000');
  await app.tocarEn(find.byKey(const Key('agregar-pago')));
  await app.tocarEn(find.byKey(const Key('emitir-cobrado')));
}

Future<void> _cotizar(AplicacionArmada app) async {
  await _hastaRevisar(app, cotizacion: true);
  await app.tocar('Continuar al vencimiento');
  await app.tocarEn(find.byKey(const Key('emitir-cotizacion')));
}

void main() {
  late FilePickerPlatform original;
  late _Dialogo dialogo;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() {
    original = FilePickerPlatform.instance;
    dialogo = _Dialogo(carpetaTemporal());
    FilePickerPlatform.instance = dialogo;
  });
  tearDown(() => FilePickerPlatform.instance = original);

  Future<AplicacionArmada> armada(WidgetTester t) async {
    final AplicacionArmada app = AplicacionArmada(t);
    await app.armar();
    await app.ingresar();
    return app;
  }

  for (final (String que, String ver, String numero, Future<void> Function(AplicacionArmada) hacer)
      in <(String, String, String, Future<void> Function(AplicacionArmada))>[
    ('una factura', 'Ver facturas', 'F-0001', _vender),
    ('una cotización', 'Ver cotizaciones', 'C-0001', _cotizar),
  ]) {
    testWidgets('$que se guarda como PDF, recién hecha y desde su detalle',
        (WidgetTester t) async {
      final AplicacionArmada app = await armada(t);
      await hacer(app);
      await app.tocar('Guardar el PDF');

      expect(dialogo.pedidos, <String>[_pedido(numero)]);
      expect(String.fromCharCodes(dialogo.bytes!.take(5)), '%PDF-');
      expect(find.text('El PDF quedó guardado.'), findsOneWidget);

      await app.tocarEn(find.byTooltip('Ir al inicio'));
      await app.tocar(ver);
      await app.tocarEn(find.textContaining(numero).first);
      await app.tocar('Guardar el PDF');

      expect(dialogo.pedidos, <String>[_pedido(numero), _pedido(numero)]);
      await app.cerrar();
    });
  }

  testWidgets('con el diálogo abierto, atrás no saca de la venta emitida',
      (WidgetTester t) async {
    final AplicacionArmada app = await armada(t);
    await _vender(app);
    dialogo.abierto = Completer<void>();
    await app.tocar('Guardar el PDF');
    expect(dialogo.pedidos, hasLength(1));

    await t.binding.handlePopRoute();
    await app.real();
    expect(find.byType(PantallaDeEmision), findsOneWidget);

    dialogo.abierto!.complete();
    await app.real();
    await t.binding.handlePopRoute();
    await app.real();
    expect(find.byType(PantallaDeEmision), findsNothing);
    await app.cerrar();
  });
}
