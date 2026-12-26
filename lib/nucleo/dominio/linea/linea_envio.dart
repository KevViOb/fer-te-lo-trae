import '../descuento/descuento.dart';
import '../valor/colones.dart';
import 'linea_documento.dart';

/// El cobro del traslado a domicilio, como una línea más del documento.
final class LineaEnvio extends LineaDocumento {
  /// Construye la línea del envío a partir de su monto.
  LineaEnvio({
    required super.id,
    required super.orden,
    required Colones monto,
    required super.descuento,
  }) : super(
          descripcion: descripcionDelEnvio,
          cantidad: 1,
          precioUnitario: monto,
        );

  /// Cómo se nombra el envío donde hace falta un texto, dentro y fuera del papel.
  static const String descripcionDelEnvio = 'Envío a domicilio';

  /// Lo que se cobra por el traslado.
  Colones get monto => precioUnitario;

  @override
  LineaEnvio conOrden(int nuevoOrden) => LineaEnvio(
        id: id,
        orden: nuevoOrden,
        monto: monto,
        descuento: descuento,
      );

  @override
  LineaEnvio conDescuento(Descuento nuevoDescuento) => LineaEnvio(
        id: id,
        orden: orden,
        monto: monto,
        descuento: nuevoDescuento,
      );

  @override
  LineaEnvio conId(String nuevoId) => LineaEnvio(
        id: nuevoId,
        orden: orden,
        monto: monto,
        descuento: descuento,
      );

  @override
  String get etiqueta => 'Envío';

  /// Cómo se guarda en `lineas_documento.tipo`.
  static const String claveDeTipo = 'ENVIO';

  @override
  String get tipoPersistido => claveDeTipo;

  /// Falso, y es la única hija que lo dice así.
  @override
  bool get admiteCantidadMultiple => false;

  @override
  bool get esLineaDeVenta => false;

  /// Un texto fijo.
  @override
  String lineaImpresa() => descripcionDelEnvio;
}
