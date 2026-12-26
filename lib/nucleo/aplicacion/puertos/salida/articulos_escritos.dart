import '../../../dominio/linea/articulo_escrito.dart';

/// Lo que ya se vendió, una entrada por línea, para sugerirlo al escribir.
abstract interface class ArticulosEscritos {
  Future<List<ArticuloEscrito>> vendidos();
}
