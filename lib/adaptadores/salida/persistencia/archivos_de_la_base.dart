import 'dart:io';
import 'dart:typed_data';

import 'marca_de_tiempo.dart';

/// Los archivos de la base y los que se le ponen al lado al recuperarla.
class ArchivosDeLaBase {
  const ArchivosDeLaBase(this.ruta);

  final String ruta;

  String get armando => '$ruta.armando';
  String get lista => '$ruta.lista';
  String get ensayo => '$ruta.ensayo';
  String get _recuperando => '$ruta.recuperando';

  /// Los que SQLite deja al lado.
  static const List<String> _diarios = <String>['-journal', '-wal', '-shm'];

  Future<bool> hayBase() => File(ruta).exists();

  /// Si quedó algo a medio escribir de la última vez.
  Future<bool> hayDiario() async {
    for (final String cual in const <String>['-journal', '-wal']) {
      final File diario = File('$ruta$cual');
      if (await diario.exists() && await diario.length() > 0) {
        return true;
      }
    }
    return false;
  }

  /// La armada pasa a estar lista.
  Future<void> darPorLista() async {
    final File diario = File('$armando-wal');
    if (await diario.exists() && await diario.length() > 0) {
      throw const FileSystemException('Quedó sin terminar de escribir');
    }
    await File(armando).rename(lista);
  }

  /// Si el corte fue mientras se creaba la base.
  Future<bool> quedoACrear() async {
    final File diario = File('$ruta-journal');
    if (!await diario.exists()) {
      return false;
    }
    final RandomAccessFile abierto = await diario.open();
    try {
      final Uint8List cabecera = await abierto.read(20);
      const List<int> marca = <int>[0xd9, 0xd5, 0x05, 0xf9, 0x20, 0xa1, 0x63, 0xd7];
      if (cabecera.length < 20) {
        return false;
      }
      for (int i = 0; i < marca.length; i++) {
        if (cabecera[i] != marca[i]) {
          return false;
        }
      }
      return ByteData.sublistView(cabecera).getUint32(16) == 0;
    } finally {
      await abierto.close();
    }
  }

  /// Si la base llegó a tener una versión, que se escribe al terminar de crearla.
  Future<bool> tieneVersion() async {
    final List<int> cabecera = await _principioDe(ruta);
    return cabecera.length >= 64 && cabecera.sublist(60, 64).any((int byte) => byte != 0);
  }

  /// Cambia cada vez que alguien escribe.
  Future<String> senas() async {
    final List<Object> senas = <Object>[];
    for (final String cual in const <String>['', '-journal', '-wal']) {
      final FileStat archivo = await File('$ruta$cual').stat();
      if (archivo.type != FileSystemEntityType.notFound) {
        senas.addAll(<Object>[
          cual,
          archivo.size,
          archivo.modified.microsecondsSinceEpoch,
          await _principioDe('$ruta$cual'),
        ]);
      }
    }
    return senas.join(' ');
  }

  static Future<List<int>> _principioDe(String cual) async {
    final RandomAccessFile abierto;
    try {
      abierto = await File(cual).open();
    } on PathNotFoundException {
      return const <int>[];
    }
    try {
      return await abierto.read(100);
    } finally {
      await abierto.close();
    }
  }

  /// Hace [algo] si nadie más está recuperando esta base, ni en esta ventana ni en otra, y si no
  /// lanza [FileSystemException].
  Future<void> sinNadieMas(Future<void> Function() algo) async {
    if (!_enCurso.add(ruta)) {
      throw const FileSystemException('Ya hay otra recuperación en curso');
    }
    try {
      final RandomAccessFile candado = await File(_recuperando).open(mode: FileMode.write);
      bool mio = false;
      try {
        await candado.lock();
        mio = true;
        await algo();
      } finally {
        await candado.close();
        if (mio) {
          await _quitarElCandado();
        }
      }
    } finally {
      _enCurso.remove(ruta);
    }
  }

  /// En Android el candado de un archivo no frena al mismo proceso, y un doble toque es eso.
  static final Set<String> _enCurso = <String>{};

  Future<void> _quitarElCandado() async {
    try {
      await File(_recuperando).delete();
    } on FileSystemException {
      // Un fallo acá no cambia el resultado.
    }
  }

  /// Si empieza como toda base de SQLite.
  Future<bool> pareceBase() async {
    final RandomAccessFile abierto = await File(ruta).open();
    try {
      return String.fromCharCodes(await abierto.read(16)) == 'SQLite format 3\u0000';
    } finally {
      await abierto.close();
    }
  }

  /// Le cambia el nombre a la base y a sus diarios, y no borra nada.
  Future<void> apartar(DateTime momento) async {
    final String destino = await _paraLaDanada(momento);
    if (await hayBase()) {
      await File(ruta).rename(destino);
    }
    for (final String cual in _diarios) {
      final File diario = File('$ruta$cual');
      if (await diario.exists()) {
        await diario.rename('$destino$cual');
      }
    }
  }

  Future<String> _paraLaDanada(DateTime momento) async {
    final String base = ruta.endsWith('.db') ? ruta.substring(0, ruta.length - 3) : ruta;
    final String fecha = MarcaDeTiempo.aFechaObligatoria(MarcaDeTiempo.aEnteroObligatorio(momento))
        .toIso8601String()
        .replaceAll(RegExp('[-:.]'), '');
    String destino = '$base-danada-$fecha.db';
    for (int i = 2; await _ocupado(destino); i++) {
      destino = '$base-danada-$fecha-$i.db';
    }
    return destino;
  }

  static Future<bool> _ocupado(String destino) async {
    for (final String cual in <String>['', ..._diarios]) {
      if (await File('$destino$cual').exists()) {
        return true;
      }
    }
    return false;
  }

  /// Pone la armada en el lugar de la base.
  Future<void> ponerLaLista(DateTime momento) async {
    await apartar(momento);
    await File(lista).rename(ruta);
  }

  /// Termina una recuperación que se cortó entre los dos cambios de nombre, y tira lo que quedó a
  /// medias.
  Future<void> terminarLoPendiente(DateTime momento) async {
    try {
      await quitar(armando);
      await quitar(ensayo);
    } on FileSystemException {
      // Un fallo acá no cambia el resultado.
    }
    if (!await File(lista).exists()) {
      return;
    }
    if (await hayBase()) {
      await quitar(lista);
    } else {
      await ponerLaLista(momento);
    }
  }

  /// Borra uno de los que la recuperación arma, con sus diarios.
  Future<void> quitar(String cual) async {
    assert(<String>[armando, lista, ensayo].contains(cual), 'Ése no es de los que se tiran.');
    for (final String nombre in <String>[cual, for (final String d in _diarios) '$cual$d']) {
      final File archivo = File(nombre);
      if (await archivo.exists()) {
        await archivo.delete();
      }
    }
  }

  /// Copia la base con sus diarios a [ensayo].
  Future<void> copiarParaEnsayar() async {
    await quitar(ensayo);
    await File(ruta).copy(ensayo);
    for (final String cual in const <String>['-journal', '-wal']) {
      final File diario = File('$ruta$cual');
      if (await diario.exists()) {
        await diario.copy('$ensayo$cual');
      }
    }
  }
}
