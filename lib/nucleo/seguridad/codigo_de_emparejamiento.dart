import 'alfabeto_sin_confusiones.dart';

/// El código que un equipo muestra y el otro escribe.
class CodigoDeEmparejamiento {
  const CodigoDeEmparejamiento._(this.paraDerivar);

  /// Lo arma desde el azar que le den.
  factory CodigoDeEmparejamiento.desdeBytes(List<int> azar) {
    if (azar.length != bytes) {
      throw ArgumentError('El código de emparejamiento se arma con $bytes bytes de azar y llegaron '
          '${azar.length}');
    }
    return CodigoDeEmparejamiento._(AlfabetoSinConfusiones.desdeBytes(azar));
  }

  /// Lo que alguien escribió, o nulo si no puede ser un código.
  static CodigoDeEmparejamiento? deTexto(String escrito) {
    final String texto = AlfabetoSinConfusiones.normalizar(escrito);
    final bool puedeSer = texto.length == largo &&
        texto.split('').every(AlfabetoSinConfusiones.caracteres.contains);
    return puedeSer ? CodigoDeEmparejamiento._(texto) : null;
  }

  /// Cuánto azar lleva.
  static const int bytes = 5;

  /// Cuántos caracteres tiene, sin el guion.
  static const int largo = 8;

  /// Los ocho caracteres seguidos.
  final String paraDerivar;

  /// Como se le muestra a la persona, `XXXX-XXXX`.
  String get presentado => AlfabetoSinConfusiones.enGrupos(paraDerivar);

  @override
  String toString() => 'CodigoDeEmparejamiento(oculto)';
}
