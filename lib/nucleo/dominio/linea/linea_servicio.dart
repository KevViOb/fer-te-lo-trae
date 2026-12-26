import '../descuento/descuento.dart';
import 'linea_documento.dart';

/// Una línea de trabajo hecho.
final class LineaServicio extends LineaDocumento {
  LineaServicio({
    required super.id,
    required super.orden,
    required super.descripcion,
    required super.cantidad,
    required super.precioUnitario,
    required super.descuento,
  });

  @override
  LineaServicio conOrden(int nuevoOrden) => LineaServicio(
        id: id,
        orden: nuevoOrden,
        descripcion: descripcion,
        cantidad: cantidad,
        precioUnitario: precioUnitario,
        descuento: descuento,
      );

  @override
  LineaServicio conDescuento(Descuento nuevoDescuento) => LineaServicio(
        id: id,
        orden: orden,
        descripcion: descripcion,
        cantidad: cantidad,
        precioUnitario: precioUnitario,
        descuento: nuevoDescuento,
      );

  @override
  LineaServicio conId(String nuevoId) => LineaServicio(
        id: nuevoId,
        orden: orden,
        descripcion: descripcion,
        cantidad: cantidad,
        precioUnitario: precioUnitario,
        descuento: descuento,
      );

  /// Verdadero: es un servicio.
  @override
  bool get admiteCantidadMultiple => true;

  /// El trabajo hecho es lo que se vende, igual que la mercadería.
  @override
  bool get esLineaDeVenta => true;

  @override
  String get etiqueta => 'Servicio';

  @override
  String get tipoPersistido => 'SERVICIO';

  /// Solo la descripción.
  @override
  String lineaImpresa() => descripcion;
}
