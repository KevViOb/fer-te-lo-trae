import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../../nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import '../../../nucleo/dominio/numeracion/equipo_del_negocio.dart';
import '../persistencia/esquema.dart';
import '../persistencia/marca_de_tiempo.dart';

/// De un [ContenidoDeRespaldo] a bytes comprimidos, y de vuelta.
class ContenidoEnBytes {
  const ContenidoEnBytes._();

  static const int _porPedazo = 1 << 16;

  /// Cómo va un binario, que JSON no tiene.
  static const String _binario = 'b';

  /// Lanza [RespaldoDemasiadoGrande] si [descomprimir] no lo aceptaría con los mismos topes.
  static Uint8List comprimir(ContenidoDeRespaldo contenido, {int? tope, int? topeDeListas}) {
    final List<int> escrito = JsonUtf8Encoder().convert(<String, Object?>{
      'esquema': contenido.esquema,
      'equipo': contenido.equipo?.clave,
      'tramo': switch (contenido.tramo) {
        null => null,
        final BloqueDeNumeracion tramo => <int>[tramo.desde, tramo.hasta],
      },
      'momento': MarcaDeTiempo.aEnteroObligatorio(contenido.momento),
      'conAcceso': contenido.conAcceso,
      'tablas': contenido.tablas.map(
        (String tabla, List<Map<String, Object?>> filas) =>
            MapEntry<String, Object?>(tabla, _tabla(filas)),
      ),
    });
    _ConTope(tope, topeDeListas).add(escrito);
    return _bytes(zlib.encode(escrito));
  }

  static Uint8List _bytes(List<int> bytes) =>
      bytes is Uint8List ? bytes : Uint8List.fromList(bytes);

  static Map<String, Object?> _tabla(List<Map<String, Object?>> filas) {
    final List<String> columnas = filas.isEmpty ? const <String>[] : filas.first.keys.toList();
    return <String, Object?>{
      'columnas': columnas,
      'filas': <List<Object?>>[
        for (final Map<String, Object?> fila in filas)
          <Object?>[for (final String columna in columnas) _aJson(fila[columna])],
      ],
    };
  }

  static Object? _aJson(Object? valor) =>
      valor is List<int> ? <String, String>{_binario: base64Encode(valor)} : valor;

  /// Lanza un [RespaldoRechazado] si lo que trae no se sostiene.
  static ContenidoDeRespaldo descomprimir(Uint8List bytes, {int? tope, int? topeDeListas}) {
    final _ConTope salida = _ConTope(tope, topeDeListas);
    final Object? leido;
    try {
      final ByteConversionSink entrada = zlib.decoder.startChunkedConversion(salida);
      for (int i = 0; i < bytes.length; i += _porPedazo) {
        final int fin = i + _porPedazo < bytes.length ? i + _porPedazo : bytes.length;
        entrada.add(Uint8List.sublistView(bytes, i, fin));
      }
      entrada.close();
      leido = const Utf8Decoder().fuse(const JsonDecoder()).convert(salida.tomar());
    } on FormatException {
      throw const RespaldoDanado();
    }
    return _contenido(leido);
  }

  static ContenidoDeRespaldo _contenido(Object? leido) {
    if (leido case {'esquema': final int esquema} when esquema > Esquema.version) {
      throw const RespaldoMasNuevo();
    }
    if (leido
        case {
          'esquema': final int esquema,
          'equipo': final String? equipo,
          'tramo': final List<Object?>? tramo,
          'momento': final int momento,
          'conAcceso': final bool conAcceso,
          'tablas': final Map<String, Object?> tablas,
        }
        when esquema >= 1 &&
            momento >= -_ultimoMomento &&
            momento <= _ultimoMomento &&
            (equipo == null) == (tramo == null)) {
      return ContenidoDeRespaldo(
        esquema: esquema,
        equipo: equipo == null ? null : _equipo(equipo),
        tramo: tramo == null ? null : _tramo(tramo),
        momento: MarcaDeTiempo.aFechaObligatoria(momento),
        conAcceso: conAcceso,
        tablas: tablas.map((String tabla, Object? datos) =>
            MapEntry<String, List<Map<String, Object?>>>(tabla, _filas(datos))),
      );
    }
    throw const RespaldoDanado();
  }

  /// Pasado este, `DateTime` lanza.
  static const int _ultimoMomento = 8640000000000000;

  static EquipoDelNegocio _equipo(String clave) => EquipoDelNegocio.values.firstWhere(
        (EquipoDelNegocio uno) => uno.clave == clave,
        orElse: () => throw const RespaldoDanado(),
      );

  static BloqueDeNumeracion _tramo(List<Object?> tramo) => switch (tramo) {
        [final int desde, final int hasta] when desde <= hasta =>
          BloqueDeNumeracion(desde: desde, hasta: hasta),
        _ => throw const RespaldoDanado(),
      };

  static List<Map<String, Object?>> _filas(Object? datos) {
    if (datos
        case {
          'columnas': final List<Object?> columnas,
          'filas': final List<Object?> filas,
        } when columnas.every((Object? columna) => columna is String)) {
      final List<String> nombres = columnas.cast<String>();
      return <Map<String, Object?>>[
        for (final Object? fila in filas)
          if (fila is List<Object?> && fila.length == nombres.length)
            <String, Object?>{for (int i = 0; i < nombres.length; i++) nombres[i]: _deJson(fila[i])}
          else
            throw const RespaldoDanado(),
      ];
    }
    throw const RespaldoDanado();
  }

  static Object? _deJson(Object? valor) {
    switch (valor) {
      case null || num() || String():
        return valor;
      case {_binario: final String texto}:
        try {
          return base64Decode(texto);
        } on FormatException {
          throw const RespaldoDanado();
        }
      default:
        throw const RespaldoDanado();
    }
  }
}

/// Junta lo que sale, y corta apenas pasa de un tope.
class _ConTope implements Sink<List<int>> {
  _ConTope(this._tope, this._topeDeListas);

  final int? _tope;
  final int? _topeDeListas;

  int _listas = 0;
  bool _enTexto = false;
  bool _escapado = false;

  final BytesBuilder _junto = BytesBuilder(copy: false);

  @override
  void add(List<int> pedazo) {
    if (_tope case final int tope when _junto.length + pedazo.length > tope) {
      throw const RespaldoDemasiadoGrande();
    }
    if (_topeDeListas case final int tope) {
      _contar(pedazo, tope);
    }
    _junto.add(pedazo);
  }

  /// Las que se abren en el JSON, fuera de un texto.
  void _contar(List<int> pedazo, int tope) {
    for (final int byte in pedazo) {
      if (_escapado) {
        _escapado = false;
      } else if (byte == 0x22) {
        _enTexto = !_enTexto;
      } else if (_enTexto) {
        _escapado = byte == 0x5c;
      } else if ((byte == 0x5b || byte == 0x7b) && ++_listas > tope) {
        throw const RespaldoDemasiadoGrande();
      }
    }
  }

  @override
  void close() {}

  Uint8List tomar() => _junto.takeBytes();
}
