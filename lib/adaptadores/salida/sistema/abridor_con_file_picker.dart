import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../../../nucleo/aplicacion/puertos/salida/abridor_de_archivo.dart';
import '../../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';

/// El selector de archivos del sistema, para elegir un respaldo.
class AbridorConFilePicker implements AbridorDeArchivo {
  const AbridorConFilePicker({this.tope = topeDeBytes, bool? borraLaCopia})
      : _borraLaCopia = borraLaCopia;

  static const int topeDeBytes = 256 * 1024 * 1024;

  final int tope;
  final bool? _borraLaCopia;

  @override
  Future<Uint8List?> abrir() async {
    final PlatformFile? elegido = await FilePicker.pickFile(
      dialogTitle: 'Elegir el respaldo',
      type: FileType.custom,
      allowedExtensions: const <String>['respaldo'],
      windowsOptions: const WindowsOptions(lockParentWindow: true),
    );
    if (elegido == null) {
      return null;
    }
    try {
      return await _leer(elegido);
    } finally {
      if (_borraLaCopia ?? Platform.isAndroid) {
        try {
          await FilePicker.clearTemporaryFiles();
        } catch (_) {
          // Un fallo acá no cambia el resultado.
        }
      }
    }
  }

  /// El largo que se sabe corta antes de leer; el conteo, por si no se sabe o no dice la verdad.
  Future<Uint8List> _leer(PlatformFile elegido) async {
    if ((elegido.lengthSync() ?? await elegido.length() ?? 0) > tope) {
      throw const RespaldoDemasiadoGrande();
    }
    final BytesBuilder leido = BytesBuilder(copy: false);
    await for (final Uint8List trozo in elegido.readAsByteStream()) {
      if (leido.length + trozo.length > tope) {
        throw const RespaldoDemasiadoGrande();
      }
      leido.add(trozo);
    }
    return leido.takeBytes();
  }
}
