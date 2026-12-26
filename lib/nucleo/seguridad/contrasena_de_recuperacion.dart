import 'alfabeto_sin_confusiones.dart';

/// La contraseña de recuperación de un equipo, en claro.
class ContrasenaDeRecuperacion {
  const ContrasenaDeRecuperacion._(this.paraDerivar);

  /// La arma desde el azar que le den.
  factory ContrasenaDeRecuperacion.desdeBytes(List<int> azar) {
    if (azar.length != bytes) {
      throw ArgumentError('La contraseña de recuperación se arma con $bytes bytes de azar y '
          'llegaron ${azar.length}');
    }
    return ContrasenaDeRecuperacion._(AlfabetoSinConfusiones.desdeBytes(azar));
  }

  /// Cuánto azar lleva.
  static const int bytes = 10;

  /// Lo que se escribe a mano, llevado a la forma en que se deriva.
  static String normalizar(String escrita) => AlfabetoSinConfusiones.normalizar(escrita);

  /// Los dieciséis caracteres seguidos.
  final String paraDerivar;

  /// Como se le muestra a la persona, en cuatro grupos.
  String get presentada => AlfabetoSinConfusiones.enGrupos(paraDerivar);

  /// `true` si [escrito] es el último grupo, que es lo que la pantalla pide para confirmar que se
  /// anotó.
  bool esElUltimoGrupo(String escrito) =>
      normalizar(escrito) ==
      paraDerivar.substring(paraDerivar.length - AlfabetoSinConfusiones.largoDelGrupo);

  @override
  String toString() => 'ContrasenaDeRecuperacion(oculta)';
}
