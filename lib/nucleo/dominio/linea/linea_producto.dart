import '../descuento/descuento.dart';
import 'linea_documento.dart';

/// Una línea de mercadería.
final class LineaProducto extends LineaDocumento {
  LineaProducto({
    required super.id,
    required super.orden,
    required super.descripcion,
    required super.cantidad,
    required super.precioUnitario,
    required super.descuento,
    String? talla,
    String? color,
    String? marca,
    String? detalle,
  })  : talla = LineaDocumento.opcional(talla),
        color = LineaDocumento.opcional(color),
        marca = LineaDocumento.opcional(marca),
        detalle = LineaDocumento.opcional(detalle);

  final String? talla;
  final String? color;
  final String? marca;
  final String? detalle;

  @override
  LineaProducto conOrden(int nuevoOrden) => LineaProducto(
        id: id,
        orden: nuevoOrden,
        descripcion: descripcion,
        cantidad: cantidad,
        precioUnitario: precioUnitario,
        descuento: descuento,
        talla: talla,
        color: color,
        marca: marca,
        detalle: detalle,
      );

  @override
  LineaProducto conDescuento(Descuento nuevoDescuento) => LineaProducto(
        id: id,
        orden: orden,
        descripcion: descripcion,
        cantidad: cantidad,
        precioUnitario: precioUnitario,
        descuento: nuevoDescuento,
        talla: talla,
        color: color,
        marca: marca,
        detalle: detalle,
      );

  @override
  LineaProducto conId(String nuevoId) => LineaProducto(
        id: nuevoId,
        orden: orden,
        descripcion: descripcion,
        cantidad: cantidad,
        precioUnitario: precioUnitario,
        descuento: descuento,
        talla: talla,
        color: color,
        marca: marca,
        detalle: detalle,
      );

  /// Dos pares de tenis en la misma venta son una línea con cantidad dos, o dos líneas si son
  /// distintos.
  @override
  bool get admiteCantidadMultiple => true;

  /// La mercadería es lo que el negocio vende.
  @override
  bool get esLineaDeVenta => true;

  @override
  String get etiqueta => 'Producto';

  @override
  String get tipoPersistido => 'PRODUCTO';

  @override
  String lineaImpresa() {
    final List<String> partes = <String>[
      descripcion,
      ...<String?>[talla, color, marca, detalle].whereType<String>(),
    ];
    return partes.join(' · ');
  }
}
