/// Lee lo que mandó el otro equipo sin creerle nada.
class LectorDeMapa {
  factory LectorDeMapa(Object? json) => json is Map<String, Object?>
      ? LectorDeMapa._(json)
      : throw const FormatException('No es un mapa');

  const LectorDeMapa._(this._mapa);

  final Map<String, Object?> _mapa;

  /// Lo más largo que puede ser algo escrito a mano.
  static const int topeDeTexto = 200000;

  /// Del 1970 al 9999, con dos días de margen.
  static const int ultimaMarca = 253402300800000 + 2 * milisegundosPorDia;

  static const int milisegundosPorDia = 24 * 60 * 60 * 1000;

  static final RegExp _identificador = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  /// Media pareja de UTF-16.
  static final RegExp _mediaPareja = RegExp(r'[\uD800-\uDFFF]', unicode: true);

  /// Lanza si falta alguno de [obligatorios], o si hay un dato que no es de ésos ni de [optativos].
  LectorDeMapa soloCon(Set<String> obligatorios, {Set<String> optativos = const <String>{}}) =>
      obligatorios.every(_mapa.containsKey) &&
              _mapa.keys.every((String c) => obligatorios.contains(c) || optativos.contains(c))
          ? this
          : throw const FormatException('Falta un dato, o hay uno que no se conoce');

  String texto(String clave, {int tope = topeDeTexto}) =>
      textoONulo(clave, tope: tope) ?? (throw const FormatException('Falta un texto'));

  String? textoONulo(String clave, {int tope = topeDeTexto}) {
    final Object? valor = _mapa[clave];
    if (valor == null) {
      return null;
    }
    if (valor is! String || valor.length > tope || _mediaPareja.hasMatch(valor)) {
      throw const FormatException('No es un texto posible');
    }
    return valor;
  }

  String identificador(String clave) =>
      identificadorONulo(clave) ?? (throw const FormatException('Falta un identificador'));

  String? identificadorONulo(String clave) {
    final String? valor = textoONulo(clave);
    if (valor != null && !_identificador.hasMatch(valor)) {
      throw const FormatException('No es un identificador');
    }
    return valor;
  }

  int entero(String clave) => enteroONulo(clave) ?? (throw const FormatException('Falta un número'));

  int? enteroONulo(String clave) {
    final Object? valor = _mapa[clave];
    return valor == null || valor is int
        ? valor as int?
        : throw const FormatException('No es un número entero');
  }

  /// Un instante en milisegundos UTC.
  int marca(String clave) => esMarcaPosible(entero(clave))
      ? entero(clave)
      : throw const FormatException('No es una fecha posible');

  bool siONo(String clave) {
    final Object? valor = _mapa[clave];
    return valor is bool ? valor : throw const FormatException('No es un sí o un no');
  }

  LectorDeMapa mapa(String clave) => LectorDeMapa(_mapa[clave]);

  LectorDeMapa? mapaONulo(String clave) => _mapa[clave] == null ? null : mapa(clave);

  List<LectorDeMapa> mapas(String clave) =>
      <LectorDeMapa>[for (final Object? uno in _lista(clave)) LectorDeMapa(uno)];

  List<int> enteros(String clave) => <int>[
        for (final Object? uno in _lista(clave))
          uno is int ? uno : throw const FormatException('No es un número entero'),
      ];

  List<Object?> _lista(String clave) {
    final Object? valor = _mapa[clave];
    return valor is List<Object?> ? valor : throw const FormatException('No es una lista');
  }

  static bool esMarcaPosible(int marca) => marca >= 0 && marca <= ultimaMarca;
}
