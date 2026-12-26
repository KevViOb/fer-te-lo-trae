import 'alfabeto_sin_confusiones.dart';

/// El código con que entra el desarrollador mientras el modo soporte está activo.
class CodigoDeSoporte {
  const CodigoDeSoporte._(this.paraDerivar);

  /// Lo arma desde el azar que le den.
  factory CodigoDeSoporte.desdeBytes(List<int> azar) {
    if (azar.length != bytes) {
      throw ArgumentError(
          'El código de soporte se arma con $bytes bytes de azar y llegaron ${azar.length}');
    }
    return CodigoDeSoporte._(AlfabetoSinConfusiones.desdeBytes(azar));
  }

  /// Cinco bytes son ocho caracteres justos, sin bits de relleno.
  static const int bytes = 5;

  /// Lo que se escribió a mano, llevado a la forma en que se deriva.
  static String normalizar(String escrito) => AlfabetoSinConfusiones.normalizar(escrito);

  final String paraDerivar;

  /// Como se le muestra a la persona, `XXXX-XXXX`.
  String get presentado => AlfabetoSinConfusiones.enGrupos(paraDerivar);

  @override
  String toString() => 'CodigoDeSoporte(oculto)';
}
