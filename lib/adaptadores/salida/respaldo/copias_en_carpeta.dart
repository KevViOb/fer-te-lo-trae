import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/dart.dart';

import '../../../nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import '../../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../../nucleo/dominio/numeracion/equipo_del_negocio.dart';
import '../../../nucleo/seguridad/credencial.dart';
import '../persistencia/esquema.dart';
import '../persistencia/marca_de_tiempo.dart';
import 'contenido_en_bytes.dart';

/// Las copias del equipo, una por archivo en su carpeta.
class CopiasEnCarpeta implements AlmacenDeCopias {
  const CopiasEnCarpeta(this._carpeta);

  static const int cuantasSeGuardan = 10;

  static const List<int> _firma = <int>[0x46, 0x54, 0x4C, 0x43];
  static const int _formato = 1;
  static const int _largoDeHuella = 32;
  static const int _topeDelArchivo = 256 << 20;
  static const String _aMedias = '.parcial';

  static final RegExp _nombre =
      RegExp(r'^copia-(\d{6,15})-(\d{4})(\d\d)(\d\d)T(\d\d)(\d\d)(\d\d)(\d{3})Z\.ftlc$');

  final Directory _carpeta;

  @override
  Future<void> guardar(ContenidoDeRespaldo contenido) async {
    try {
      final String carpeta = (await _carpeta.create(recursive: true)).path;
      await _quitarLasDeAMedias();
      await _escribirAparte(contenido, '$carpeta/${await _siguiente(contenido.momento)}');
      await _quitarLasQueSobran();
    } on Object {
      throw const CopiaSinGuardar();
    }
  }

  /// Con el número que sigue al más alto que haya.
  Future<String> _siguiente(DateTime momento) async {
    final String? ultima = (await _nombres()).firstOrNull;
    final int orden = ultima == null ? 1 : _orden(ultima) + 1;
    final String fecha = MarcaDeTiempo.aFechaObligatoria(MarcaDeTiempo.aEnteroObligatorio(momento))
        .toIso8601String()
        .replaceAll(RegExp('[-:.]'), '');
    return 'copia-${'$orden'.padLeft(6, '0')}-$fecha.ftlc';
  }

  static Future<void> _escribirAparte(ContenidoDeRespaldo contenido, String ruta) =>
      Isolate.run(() => _escribir(contenido, ruta));

  /// Con otro nombre, y recién con el definitivo cuando lo que quedó en el disco se vuelve a leer
  /// bien.
  static void _escribir(ContenidoDeRespaldo contenido, String ruta) {
    final File aMedias = File('$ruta$_aMedias');
    try {
      aMedias.writeAsBytesSync(_empacar(contenido), flush: true);
      final Map<String, int> quedaron = _desempacar(aMedias.readAsBytesSync()).filasPorTabla;
      final Map<String, int> eran = contenido.filasPorTabla;
      if (quedaron.length != eran.length ||
          eran.keys.any((String tabla) => quedaron[tabla] != eran[tabla])) {
        throw const CopiaSinGuardar();
      }
      aMedias.renameSync(ruta);
    } on Object {
      if (aMedias.existsSync()) {
        aMedias.deleteSync();
      }
      throw const CopiaSinGuardar();
    }
  }

  /// Si una no se deja borrar, la copia nueva vale igual.
  Future<void> _quitarLasQueSobran() async {
    for (final String nombre in (await _nombres()).skip(cuantasSeGuardan)) {
      await _quitar(nombre);
    }
  }

  /// Lo que dejó un corte.
  Future<void> _quitarLasDeAMedias() async {
    await for (final FileSystemEntity uno in _carpeta.list()) {
      final String nombre = _nombreDe(uno);
      if (uno is File &&
          nombre.endsWith(_aMedias) &&
          _nombre.hasMatch(nombre.substring(0, nombre.length - _aMedias.length))) {
        await _quitar(nombre);
      }
    }
  }

  Future<void> _quitar(String nombre) async {
    try {
      await File('${_carpeta.path}/$nombre').delete();
    } on FileSystemException {
      // Un fallo acá no cambia el resultado.
    }
  }

  @override
  Future<List<CopiaGuardada>> listar() async => <CopiaGuardada>[
        for (final String nombre in await _nombres()) await _mirar(nombre),
      ];

  /// Las que tienen el nombre propio, la más nueva primero.
  Future<List<String>> _nombres() async {
    if (!await _carpeta.exists()) {
      return <String>[];
    }
    final List<String> nombres = <String>[
      await for (final FileSystemEntity uno in _carpeta.list())
        if (uno is File && _nombre.hasMatch(_nombreDe(uno))) _nombreDe(uno),
    ];
    return nombres..sort((String a, String b) => _orden(b).compareTo(_orden(a)));
  }

  static String _nombreDe(FileSystemEntity uno) => uno.path.split(RegExp(r'[/\\]')).last;

  static DateTime _momento(String nombre) {
    final RegExpMatch partes = _nombre.firstMatch(nombre)!;
    int parte(int cual) => int.parse(partes.group(cual)!);
    return DateTime.utc(
        parte(2), parte(3), parte(4), parte(5), parte(6), parte(7), parte(8));
  }

  static int _orden(String nombre) => int.parse(_nombre.firstMatch(nombre)!.group(1)!);

  Future<CopiaGuardada> _mirar(String nombre) async {
    ({int esquema, EquipoDelNegocio? equipo, int largo})? principio;
    try {
      final RandomAccessFile archivo = await File('${_carpeta.path}/$nombre').open();
      try {
        principio = _principio(await archivo.read(_largoMaximoDelPrincipio));
      } finally {
        await archivo.close();
      }
    } on FileSystemException {
      principio = null;
    } on RespaldoRechazado {
      principio = null;
    }
    return CopiaGuardada(
      id: nombre,
      momento: _momento(nombre),
      equipo: principio?.equipo,
      esquema: principio?.esquema,
    );
  }

  @override
  Future<ContenidoDeRespaldo> leer(CopiaGuardada copia) {
    if (!_nombre.hasMatch(copia.id)) {
      throw const RespaldoDanado();
    }
    return _leerAparte('${_carpeta.path}/${copia.id}');
  }

  static Future<ContenidoDeRespaldo> _leerAparte(String ruta) => Isolate.run(() {
        try {
          final File archivo = File(ruta);
          if (archivo.lengthSync() > _topeDelArchivo) {
            throw const RespaldoDemasiadoGrande();
          }
          return _desempacar(archivo.readAsBytesSync());
        } on FileSystemException {
          throw const RespaldoDanado();
        }
      });

  static Uint8List _empacar(ContenidoDeRespaldo contenido) {
    final List<int> equipo = ascii.encode(contenido.equipo?.clave ?? '');
    final BytesBuilder junto = BytesBuilder(copy: false)
      ..add(_firma)
      ..addByte(_formato)
      ..add((ByteData(2)..setUint16(0, contenido.esquema)).buffer.asUint8List())
      ..addByte(equipo.length)
      ..add(equipo)
      ..add(ContenidoEnBytes.comprimir(contenido));
    final Uint8List hasta = junto.toBytes();
    return (junto..add(_huella(hasta))).takeBytes();
  }

  static const int _largoMaximoDelPrincipio = 8 + 255;

  static ({int esquema, EquipoDelNegocio? equipo, int largo}) _principio(Uint8List bytes) {
    for (int i = 0; i < _firma.length && i < bytes.length; i++) {
      if (bytes[i] != _firma[i]) {
        throw const NoEsUnRespaldo();
      }
    }
    if (bytes.length < 8 || bytes.length < 8 + bytes[7]) {
      throw const RespaldoDanado();
    }
    if (bytes[4] > _formato) {
      throw const RespaldoMasNuevo();
    }
    final int largo = 8 + bytes[7];
    final String clave = String.fromCharCodes(bytes, 8, largo);
    return (
      esquema: ByteData.sublistView(bytes).getUint16(5),
      equipo: EquipoDelNegocio.values
          .where((EquipoDelNegocio uno) => uno.clave == clave)
          .firstOrNull,
      largo: largo,
    );
  }

  static ContenidoDeRespaldo _desempacar(Uint8List bytes) {
    final int fin = bytes.length - _largoDeHuella;
    if (fin <= 0 ||
        !Credencial.coincide(
          _huella(Uint8List.sublistView(bytes, 0, fin)),
          Uint8List.sublistView(bytes, fin),
        )) {
      throw const RespaldoDanado();
    }
    final ({int esquema, EquipoDelNegocio? equipo, int largo}) principio =
        _principio(Uint8List.sublistView(bytes, 0, fin));
    if (principio.esquema > Esquema.version) {
      throw const RespaldoMasNuevo();
    }
    return ContenidoEnBytes.descomprimir(Uint8List.sublistView(bytes, principio.largo, fin));
  }

  static List<int> _huella(Uint8List bytes) => const DartSha256().hashSync(bytes).bytes;
}
