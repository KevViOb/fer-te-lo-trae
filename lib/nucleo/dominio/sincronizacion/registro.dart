import 'dart:convert';

/// Lo que viaja entre dos equipos.
enum TipoDeRegistro {
  cliente('cliente', tope: 4000000),
  cotizacion('cotizacion', tope: 4000000),
  venta('venta', tope: 4000000),

  /// Un asiento de corrección lleva adentro la factura dos veces, con las comillas escapadas.
  asiento('asiento', tope: 20000000);

  const TipoDeRegistro(this.clave, {required this.tope});

  /// Cómo se escribe al mandarlo.
  final String clave;

  /// Lo más larga que puede ser su [Registro.escritura].
  final int tope;
}

/// Con qué se nombra un registro entre los equipos.
typedef ClaveDeRegistro = ({TipoDeRegistro tipo, String id});

/// Un registro tal como viaja y como se compara.
abstract class Registro {
  Registro();

  TipoDeRegistro get tipo;
  String get id;

  ClaveDeRegistro get clave => (tipo: tipo, id: id);

  /// Apto para JSON, con las claves siempre en el mismo orden y los nulos escritos.
  Map<String, Object?> aMapa();

  /// La única forma de escribirlo.
  late final String escritura = jsonEncode(aMapa());

  /// Si algún equipo se lo recibiría.
  bool get cabe => escritura.length <= tipo.tope;

  @override
  bool operator ==(Object other) => other is Registro && other.escritura == escritura;

  @override
  int get hashCode => escritura.hashCode;

  /// Sin el contenido.
  @override
  String toString() => 'Registro de ${tipo.clave}';
}

/// Lo que llegó no se pudo leer o no cuadra.
final class RegistroIlegible implements Exception {
  const RegistroIlegible(this.tipo);

  final TipoDeRegistro? tipo;

  @override
  String toString() => 'RegistroIlegible: ${tipo?.clave ?? 'de un tipo desconocido'}';
}

/// Un registro que se corrige, y que por eso lleva la marca de cada versión.
abstract class RegistroConVersiones extends Registro {
  int get marca;

  /// Las marcas de las versiones que ésta reemplazó, sin la suya, sin repetidas y en orden.
  List<int> get versionesPrevias;

  /// Todas las versiones que este registro ya vio, la suya incluida.
  Set<int> get conocidas => <int>{...versionesPrevias, marca};

  static List<int> previas(Iterable<int> marcas, {required int sin}) =>
      List<int>.unmodifiable((marcas.toSet()..remove(sin)).toList()..sort());
}
