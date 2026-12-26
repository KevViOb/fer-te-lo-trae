import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/sistema/guardador_con_file_picker.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';

final Uint8List _bytes = Uint8List.fromList(<int>[80, 75, 3, 4, 9, 9]);

/// Lo que el diálogo del sistema contestaría, y con qué se lo llamó.
class _Plataforma extends FilePickerPlatform {
  _Plataforma(this.responder);

  final Future<Uri?> Function() responder;

  String? nombre;
  Uint8List? bytes;
  String? tipo;
  String? titulo;
  WindowsOptions? windows;
  int llamadas = 0;

  /// La carpeta que contestaría el diálogo de elegir carpeta.
  String? carpetaElegida;
  String? tituloDeCarpeta;

  @override
  Future<Uri?> pickDirectory({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    tituloDeCarpeta = dialogTitle;
    return carpetaElegida == null ? null : Uri.directory(carpetaElegida!);
  }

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
  }) {
    llamadas++;
    nombre = fileName;
    this.bytes = bytes;
    tipo = mimeType;
    titulo = dialogTitle;
    windows = windowsOptions;
    return responder();
  }
}

void main() {
  late FilePickerPlatform original;
  late Directory carpeta;

  setUp(() {
    original = FilePickerPlatform.instance;
    carpeta = Directory.systemTemp.createTempSync('guardador');
  });

  tearDown(() {
    FilePickerPlatform.instance = original;
    carpeta.deleteSync(recursive: true);
  });

  _Plataforma con(Future<Uri?> Function() responder) {
    final _Plataforma plataforma = _Plataforma(responder);
    FilePickerPlatform.instance = plataforma;
    return plataforma;
  }

  Future<ResultadoDeGuardado> guardar() =>
      const GuardadorConFilePicker().guardar(_bytes, 'ventas-ficticias.xlsx');

  File archivo() => File('${carpeta.path}${Platform.pathSeparator}ventas-ficticias.xlsx');

  test('propone el nombre, entrega los bytes y pide un .xlsx con el diálogo trabado', () async {
    final _Plataforma plataforma = con(() async => null);

    await guardar();

    expect(plataforma.llamadas, 1);
    expect(plataforma.nombre, 'ventas-ficticias.xlsx');
    expect(plataforma.bytes, _bytes);
    expect(plataforma.titulo, 'Guardar las ventas');
    expect(plataforma.tipo,
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    expect(plataforma.windows?.saveExtensions, <String>['xlsx']);
    expect(plataforma.windows?.enforceSaveExtension, isTrue);
    expect(plataforma.windows?.lockParentWindow, isTrue);
    expect(plataforma.windows?.addToRecent, isFalse);
  });

  test('cerrar el diálogo es cancelar, no un fallo', () async {
    con(() async => null);

    expect(await guardar(), ResultadoDeGuardado.cancelado);
  });

  test('con el archivo escrito, dice guardado', () async {
    con(() async {
      archivo().writeAsBytesSync(_bytes);
      return archivo().uri;
    });

    expect(await guardar(), ResultadoDeGuardado.guardado);
  });

  test('Android contesta una ruta de contenido, que no se puede abrir: dice guardado', () async {
    con(() async => Uri.parse('/document/primary%3ADownload%2Fventas-ficticias.xlsx'));

    expect(await guardar(), ResultadoDeGuardado.guardado);
  });

  test('si el diálogo devuelve una ruta donde no hay archivo, falla', () async {
    con(() async => archivo().uri);

    await expectLater(guardar(), throwsA(isA<FileSystemException>()));
  });

  test('si el archivo quedó a medias, falla', () async {
    con(() async {
      archivo().writeAsBytesSync(_bytes.sublist(0, 2));
      return archivo().uri;
    });

    await expectLater(guardar(), throwsA(isA<FileSystemException>()));
  });

  test('el fallo del paquete sube tal cual', () async {
    con(() async => throw const FileSystemException('El archivo está en uso'));

    await expectLater(guardar(), throwsA(isA<FileSystemException>()));
  });

  group('el PDF de un documento', () {
    final Uint8List papel = Uint8List.fromList(<int>[37, 80, 68, 70]);

    Future<ResultadoDeGuardado> guardarPdf() =>
        const GuardadorConFilePicker.deDocumentos().guardar(papel, 'F-8001.pdf');

    File pdf() => File('${carpeta.path}${Platform.pathSeparator}F-8001.pdf');

    test('propone el número y pide un .pdf con su título y el diálogo trabado', () async {
      final _Plataforma plataforma = con(() async => null);

      await guardarPdf();

      expect(plataforma.llamadas, 1);
      expect(plataforma.nombre, 'F-8001.pdf');
      expect(plataforma.bytes, papel);
      expect(plataforma.titulo, 'Guardar el PDF');
      expect(plataforma.tipo, 'application/pdf');
      expect(plataforma.windows?.saveExtensions, <String>['pdf']);
      expect(plataforma.windows?.enforceSaveExtension, isTrue);
      expect(plataforma.windows?.lockParentWindow, isTrue);
    });

    test('cerrar el diálogo es cancelar', () async {
      con(() async => null);

      expect(await guardarPdf(), ResultadoDeGuardado.cancelado);
    });

    test('con el archivo escrito, dice guardado', () async {
      con(() async {
        pdf().writeAsBytesSync(papel);
        return pdf().uri;
      });

      expect(await guardarPdf(), ResultadoDeGuardado.guardado);
    });

    test('si quedó a medias, falla', () async {
      con(() async {
        pdf().writeAsBytesSync(papel.sublist(0, 1));
        return pdf().uri;
      });

      await expectLater(guardarPdf(), throwsA(isA<FileSystemException>()));
    });
  });

  group('el respaldo', () {
    const String nombre = 'respaldo-ficticio.respaldo';

    File en(String cual) => File('${carpeta.path}${Platform.pathSeparator}$cual');

    Future<ResultadoDeGuardado> guardarRespaldo({bool porCarpeta = true}) =>
        GuardadorConFilePicker.deRespaldos(porCarpeta: porCarpeta).guardar(_bytes, nombre);

    test('en el teléfono propone el nombre, con su título y su extensión', () async {
      final _Plataforma plataforma = con(() async => null);

      expect(await guardarRespaldo(porCarpeta: false), ResultadoDeGuardado.cancelado);

      expect(plataforma.titulo, 'Guardar el respaldo');
      expect(plataforma.nombre, nombre);
      expect(plataforma.tipo, 'application/octet-stream');
      expect(plataforma.windows?.saveExtensions, <String>['respaldo']);
    });

    test('en Windows se elige la carpeta, y queda solo el archivo', () async {
      final _Plataforma plataforma = con(() async => null)..carpetaElegida = carpeta.path;

      expect(await guardarRespaldo(), ResultadoDeGuardado.guardado);

      expect(plataforma.llamadas, 0);
      expect(plataforma.tituloDeCarpeta, 'Elegir dónde guardar el respaldo');
      expect(en(nombre).readAsBytesSync(), _bytes);
      expect(carpeta.listSync(), hasLength(1));
    });

    test('cerrar el diálogo de la carpeta es cancelar', () async {
      con(() async => null);

      expect(await guardarRespaldo(), ResultadoDeGuardado.cancelado);
      expect(carpeta.listSync(), isEmpty);
    });

    test('no pisa los que ya estaban: agrega un número', () async {
      con(() async => null).carpetaElegida = carpeta.path;
      en(nombre).writeAsBytesSync(<int>[1]);
      en('respaldo-ficticio (2).respaldo').writeAsBytesSync(<int>[2]);

      await guardarRespaldo();

      expect(en(nombre).readAsBytesSync(), <int>[1]);
      expect(en('respaldo-ficticio (2).respaldo').readAsBytesSync(), <int>[2]);
      expect(en('respaldo-ficticio (3).respaldo').readAsBytesSync(), _bytes);
    });

    test('si no se puede escribir, falla y no toca el anterior', () async {
      con(() async => null).carpetaElegida = carpeta.path;
      en(nombre).writeAsBytesSync(<int>[1]);

      Directory(en('$nombre.parcial').path).createSync();

      await expectLater(guardarRespaldo(), throwsA(isA<FileSystemException>()));

      expect(en(nombre).readAsBytesSync(), <int>[1]);
      expect(carpeta.listSync().whereType<File>(), hasLength(1));
    });

    test('lo que quedó de un intento cortado se reemplaza', () async {
      con(() async => null).carpetaElegida = carpeta.path;
      en('$nombre.parcial').writeAsBytesSync(<int>[9, 9, 9, 9, 9, 9, 9, 9, 9]);

      await guardarRespaldo();

      expect(en(nombre).readAsBytesSync(), _bytes);
      expect(carpeta.listSync(), hasLength(1));
    });
  });
}
