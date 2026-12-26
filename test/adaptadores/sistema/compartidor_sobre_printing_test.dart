@TestOn('windows')
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/sistema/compartidor_sobre_printing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel canal = MethodChannel('net.nfet.printing');
  late Directory carpeta;
  late List<String> abiertos;

  setUp(() {
    carpeta = Directory.systemTemp.createTempSync('fertelotrae-compartir');
    abiertos = <String>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, (MethodCall llamada) async {
      final Map<Object?, Object?> datos = llamada.arguments as Map<Object?, Object?>;
      final File archivo = File('${carpeta.path}\\${datos['name']}');
      try {
        archivo.writeAsBytesSync(datos['doc']! as Uint8List);
      } on FileSystemException {
        // Un fallo acá no cambia el resultado.
      }
      abiertos.add('${datos['name']}: ${archivo.readAsStringSync()}');
      return 1;
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(canal, null);
    carpeta.deleteSync(recursive: true);
  });

  Future<void> compartir(String papel) =>
      CompartidorSobrePrinting(temporal: carpeta).compartirPdf(
          Uint8List.fromList(papel.codeUnits), 'F-8001.pdf');

  test('con el anterior abierto sale el de ahora, con otro nombre', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await compartir('debe 7000');
    final RandomAccessFile acrobat = File('${carpeta.path}\\F-8001.pdf').openSync();
    await compartir('debe 4000');
    final RandomAccessFile otro = File('${carpeta.path}\\F-8001 (2).pdf').openSync();
    await compartir('debe 0');
    acrobat.closeSync();
    otro.closeSync();
    await compartir('cancelada');

    expect(abiertos, <String>[
      'F-8001.pdf: debe 7000',
      'F-8001 (2).pdf: debe 4000',
      'F-8001 (3).pdf: debe 0',

      'F-8001.pdf: cancelada',
    ]);
  });

  test('en el celular va siempre con su nombre', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final RandomAccessFile abierto =
        (File('${carpeta.path}\\F-8001.pdf')..writeAsStringSync('otro')).openSync();
    await compartir('debe 7000');
    abierto.closeSync();

    expect(abiertos.single, startsWith('F-8001.pdf'));
  });
}
