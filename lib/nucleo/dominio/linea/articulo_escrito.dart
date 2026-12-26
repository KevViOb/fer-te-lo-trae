import '../valor/colones.dart';

/// Si lo vendido fue mercadería o trabajo hecho.
enum ClaseDeArticulo {
  producto('PRODUCTO'),
  servicio('SERVICIO');

  const ClaseDeArticulo(this.clave);

  /// La misma clave con que se guarda la línea.
  final String clave;

  static ClaseDeArticulo desdeClave(String clave) => ClaseDeArticulo.values.firstWhere(
        (ClaseDeArticulo c) => c.clave == clave,
        orElse: () => throw ArgumentError.value(clave, 'clave', 'No es un artículo'),
      );
}

/// Un artículo tal como quedó escrito en una venta.
class ArticuloEscrito {
  const ArticuloEscrito({
    required this.clase,
    required this.descripcion,
    required this.precioUnitario,
    required this.vendidoEn,
    required this.documentoId,
    required this.orden,
  });

  final ClaseDeArticulo clase;
  final String descripcion;

  /// Antes del descuento.
  final Colones precioUnitario;

  /// La emisión de la factura.
  final DateTime vendidoEn;

  /// Desempata dos ventas del mismo instante, junto con [orden].
  final String documentoId;
  final int orden;

  ArticuloEscrito conDescripcion(String otra) => ArticuloEscrito(
        clase: clase,
        descripcion: otra,
        precioUnitario: precioUnitario,
        vendidoEn: vendidoEn,
        documentoId: documentoId,
        orden: orden,
      );
}
