/// La dirección que muestra el otro equipo, escrita a mano.
class DireccionDeEquipo {
  const DireccionDeEquipo._(this._octetos, this.puerto);

  /// Lo que alguien escribió —`192.168.1.20` o `192.168.1.20:5000`—, o nulo si no es una dirección.
  static DireccionDeEquipo? deTexto(String escrito) {
    final RegExpMatch? partes = _forma.firstMatch(escrito.trim());
    if (partes == null) {
      return null;
    }
    final List<int> octetos = <int>[for (int i = 1; i <= 4; i++) int.parse(partes.group(i)!)];
    final String? puertoEscrito = partes.group(5);
    final int? puerto = puertoEscrito == null ? null : int.parse(puertoEscrito);
    if (octetos.any((int o) => o > 255) || (puerto != null && (puerto < 1 || puerto > 65535))) {
      return null;
    }
    return DireccionDeEquipo._(octetos, puerto);
  }

  /// Sin ceros adelante.
  static final RegExp _forma = RegExp(r'^(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.(0|[1-9]\d{0,2})\.'
      r'(0|[1-9]\d{0,2})(?::(\d{1,5}))?$');

  final List<int> _octetos;

  /// El que se escribió, o nulo si se usa el de siempre.
  final int? puerto;

  String get anfitrion => _octetos.join('.');

  /// Si es de las que reparte un router o un teléfono que comparte su conexión, y no de internet.
  bool get esDeRedPrivada {
    final int primero = _octetos[0];
    final int segundo = _octetos[1];
    return primero == 10 ||
        (primero == 172 && segundo >= 16 && segundo <= 31) ||
        (primero == 192 && segundo == 168);
  }

  @override
  String toString() => puerto == null ? anfitrion : '$anfitrion:$puerto';
}
