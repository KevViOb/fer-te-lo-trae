import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../../../nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';

/// Lo que se guarda.
enum _Archivo {
  ventas('Guardar las ventas',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 'xlsx'),
  respaldo('Guardar el respaldo', 'application/octet-stream', 'respaldo'),
  documento('Guardar el PDF', 'application/pdf', 'pdf');

  const _Archivo(this.titulo, this.tipo, this.extension);

  final String titulo;
  final String tipo;
  final String extension;
}

/// El diálogo de «guardar como» del sistema, sobre `file_picker 13.6.3`.
class GuardadorConFilePicker implements GuardadorDeArchivo {
  const GuardadorConFilePicker()
      : _archivo = _Archivo.ventas,
        _porCarpeta = null;

  /// El PDF de una factura o una cotización.
  const GuardadorConFilePicker.deDocumentos()
      : _archivo = _Archivo.documento,
        _porCarpeta = null;

  /// [porCarpeta] es cierto en Windows.
  const GuardadorConFilePicker.deRespaldos({bool? porCarpeta})
      : _archivo = _Archivo.respaldo,
        _porCarpeta = porCarpeta;

  final _Archivo _archivo;
  final bool? _porCarpeta;

  @override
  Future<ResultadoDeGuardado> guardar(Uint8List bytes, String nombre) async {
    if (_archivo == _Archivo.respaldo && (_porCarpeta ?? Platform.isWindows)) {
      return _enLaCarpetaElegida(bytes, nombre);
    }
    final Uri? destino = await FilePicker.saveFile(
      dialogTitle: _archivo.titulo,
      fileName: nombre,
      bytes: bytes,
      mimeType: _archivo.tipo,

      windowsOptions: WindowsOptions(
        saveExtensions: <String>[_archivo.extension],
        lockParentWindow: true,
      ),
    );
    if (destino == null) {
      return ResultadoDeGuardado.cancelado;
    }
    await _comprobarQueQuedo(destino, bytes.length);
    return ResultadoDeGuardado.guardado;
  }

  Future<ResultadoDeGuardado> _enLaCarpetaElegida(Uint8List bytes, String nombre) async {
    final Uri? elegida = await FilePicker.pickDirectory(
      dialogTitle: 'Elegir dónde guardar el respaldo',
      windowsOptions: const WindowsOptions(lockParentWindow: true),
    );
    if (elegida == null) {
      return ResultadoDeGuardado.cancelado;
    }
    final String carpeta = Directory.fromUri(elegida).path;
    final File aMedias = File('$carpeta${Platform.pathSeparator}$nombre.parcial');
    try {
      await aMedias.writeAsBytes(bytes, flush: true);
      await _comprobarElLargo(aMedias, bytes.length);
      await aMedias.rename(await _nombreLibre(carpeta, nombre));
    } catch (_) {
      try {
        await aMedias.delete();
      } catch (_) {
        // Un fallo acá no cambia el resultado.
      }
      rethrow;
    }
    return ResultadoDeGuardado.guardado;
  }

  /// `nombre`, o `nombre (2)` y siguientes.
  Future<String> _nombreLibre(String carpeta, String nombre) async {
    final int punto = nombre.lastIndexOf('.');
    final String base = punto < 0 ? nombre : nombre.substring(0, punto);
    final String extension = punto < 0 ? '' : nombre.substring(punto);
    String ruta = '$carpeta${Platform.pathSeparator}$nombre';
    for (int n = 2; await FileSystemEntity.type(ruta) != FileSystemEntityType.notFound; n++) {
      ruta = '$carpeta${Platform.pathSeparator}$base ($n)$extension';
    }
    return ruta;
  }

  Future<void> _comprobarElLargo(File archivo, int largo) async {
    if (await archivo.length() != largo) {
      throw FileSystemException('El archivo quedó incompleto', archivo.path);
    }
  }

  /// «Guardado» afirma que el archivo está, así que donde hay una ruta se mira.
  Future<void> _comprobarQueQuedo(Uri destino, int largo) async {
    if (Platform.isAndroid || !destino.isScheme('file')) {
      return;
    }
    await _comprobarElLargo(File.fromUri(destino), largo);
  }
}
