import '../valor/texto_visible.dart';

/// El motivo de una anulación o de una corrección, en un renglón y con algo que se vea.
String exigirMotivo(String texto, {required Exception siFalta}) {
  final String motivo = soloLoVisible(texto.replaceAll(_saltos, ' '));
  if (motivo.isEmpty) {
    throw siFalta;
  }
  return motivo;
}

/// Saltos de línea de cualquier clase, y el tabulador.
final RegExp _saltos = RegExp(r'[\u0009-\u000D\u0085\u2028\u2029]+');
