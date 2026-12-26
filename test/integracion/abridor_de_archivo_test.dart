import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/sistema/abridor_con_file_picker.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';

final class _Archivo extends PlatformFile {
  _Archivo(this.trozos, {this.declarado});

  final List<List<int>> trozos;
  final int? declarado;
  bool leido = false;

  @override
  String get name => 'ficticio.respaldo';

  @override
  Uri get uri => Uri.parse('file:///ficticio.respaldo');

  /// Lo que no se usa (`xFile`) queda sin escribir.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  int? lengthSync() => declarado;

  @override
  Future<int?> length() async => declarado;

  @override
  Future<Uint8List> readAsBytes() => throw UnimplementedError('se lee por trozos');

  @override
  Stream<Uint8List> readAsByteStream() {
    leido = true;
    return Stream<Uint8List>.fromIterable(trozos.map(Uint8List.fromList));
  }
}

class _Plataforma extends FilePickerPlatform {
  _Plataforma(this.elegido);

  final PlatformFile? elegido;
  String? titulo;
  List<String>? extensiones;
  FileType? tipo;
  int borrados = 0;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    titulo = dialogTitle;
    tipo = type;
    extensiones = allowedExtensions;
    return elegido;
  }

  @override
  Future<bool?> clearTemporaryFiles() async {
    borrados++;
    return true;
  }
}

void main() {
  late FilePickerPlatform original;

  setUp(() => original = FilePickerPlatform.instance);
  tearDown(() => FilePickerPlatform.instance = original);

  _Plataforma con(PlatformFile? archivo) {
    final _Plataforma plataforma = _Plataforma(archivo);
    FilePickerPlatform.instance = plataforma;
    return plataforma;
  }

  Future<Uint8List?> abrir({int tope = 6, bool borra = false}) =>
      AbridorConFilePicker(tope: tope, borraLaCopia: borra).abrir();

  test('pide un .respaldo y trae sus bytes', () async {
    final _Plataforma plataforma = con(_Archivo(<List<int>>[
      <int>[1, 2, 3],
      <int>[4, 5, 6],
    ], declarado: 6));

    expect(await abrir(), <int>[1, 2, 3, 4, 5, 6]);
    expect(plataforma.titulo, 'Elegir el respaldo');
    expect(plataforma.tipo, FileType.custom);
    expect(plataforma.extensiones, <String>['respaldo']);
  });

  test('cancelar no es un fallo', () async {
    con(null);

    expect(await abrir(), isNull);
  });

  test('pasado el tope se rechaza sin leerlo', () async {
    final _Archivo archivo = _Archivo(<List<int>>[<int>[1]], declarado: 7);
    con(archivo);

    await expectLater(abrir(), throwsA(isA<RespaldoDemasiadoGrande>()));
    expect(archivo.leido, isFalse);
  });

  test('si no se sabe el largo, o miente, se corta mientras se lee', () async {
    for (final int? declarado in <int?>[null, 2]) {
      con(_Archivo(<List<int>>[
        <int>[1, 2, 3, 4],
        <int>[5, 6, 7],
      ], declarado: declarado));

      await expectLater(abrir(), throwsA(isA<RespaldoDemasiadoGrande>()),
          reason: '$declarado');
    }
  });

  test('en el teléfono borra la copia que dejó el selector, también si falla', () async {
    final _Plataforma bien = con(_Archivo(<List<int>>[<int>[1]]));
    await abrir(borra: true);
    expect(bien.borrados, 1);

    final _Plataforma mal = con(_Archivo(<List<int>>[<int>[1]], declarado: 99));
    await expectLater(abrir(borra: true), throwsA(isA<RespaldoDemasiadoGrande>()));
    expect(mal.borrados, 1);
  });

  test('el tope de la aplicación son 256 MiB', () {
    expect(const AbridorConFilePicker().tope, 268435456);
  });
}
