import 'serie_de_numeracion.dart';

/// El número que lleva un documento emitido.
class NumeroDeDocumento {
  const NumeroDeDocumento({required this.serie, required this.valor});

  final SerieDeNumeracion serie;
  final int valor;

  /// Cuántos dígitos lleva el número.
  static const int digitos = 4;

  String get presentado => '${serie.prefijo}-${valor.toString().padLeft(digitos, '0')}';

  /// Dos números con el mismo entero y distinta serie no son el mismo número.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NumeroDeDocumento && other.serie == serie && other.valor == valor;

  @override
  int get hashCode => Object.hash(serie, valor);

  @override
  String toString() => presentado;
}
