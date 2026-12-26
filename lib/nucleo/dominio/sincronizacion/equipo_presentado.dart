import '../numeracion/bloque_de_numeracion.dart';

/// Lo que un equipo le dice al otro cuando ya se probaron que tienen el mismo código.
class EquipoPresentado {
  const EquipoPresentado({
    required this.id,
    required this.equipo,
    required this.bloque,
    required this.versionDeLaBase,
    required this.persona,
  });

  /// El que presentó el otro.
  factory EquipoPresentado.recibido({
    required String id,
    required String equipo,
    required int desde,
    required int hasta,
    required int versionDeLaBase,
    required String persona,
  }) {
    final String equipoLimpio = _limpio(equipo);
    final String personaLimpia = _limpio(persona);
    if (!_identificador.hasMatch(id) ||
        desde < 1 ||
        hasta < desde ||
        versionDeLaBase < 1 ||
        !_letraONumero.hasMatch(equipoLimpio) ||
        !_letraONumero.hasMatch(personaLimpia)) {
      throw const PresentacionIlegible();
    }
    return EquipoPresentado(
      id: id,
      equipo: equipoLimpio,
      bloque: BloqueDeNumeracion(desde: desde, hasta: hasta),
      versionDeLaBase: versionDeLaBase,
      persona: personaLimpia,
    );
  }

  /// Hasta dónde se muestra y se asienta un nombre ajeno.
  static const int largoMaximo = 40;

  static final RegExp _identificador = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  /// Sin una, un nombre no dice con quién se está por conectar.
  static final RegExp _letraONumero = RegExp(r'[\p{L}\p{N}]', unicode: true);

  /// Lo que no se ve o da vuelta el texto.
  static final RegExp _invisible =
      RegExp(r'[\p{C}\p{Default_Ignorable_Code_Point}]', unicode: true);

  /// En español una letra lleva una marca sola, y dos alcanzan de sobra.
  static final RegExp _marcasDeMas = RegExp(r'(\p{M}{2})\p{M}+', unicode: true);

  /// Un solo renglón, sin nada [_invisible], con las marcas que puede llevar una letra, y
  /// recortado.
  static String _limpio(String ajeno) {
    final String visible = ajeno
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(_invisible, '')
        .replaceAllMapped(_marcasDeMas, (Match marcas) => marcas.group(1)!)
        .trim();
    return String.fromCharCodes(visible.runes.take(largoMaximo)).trim();
  }

  /// El identificador de la instalación, el de `Dispositivo`.
  final String id;

  final String equipo;

  final BloqueDeNumeracion bloque;

  /// La versión del esquema.
  final int versionDeLaBase;

  /// El nombre de quien tiene la sesión abierta.
  final String persona;
}

/// El otro equipo mandó una presentación que no se entiende.
final class PresentacionIlegible implements Exception {
  const PresentacionIlegible();
}
