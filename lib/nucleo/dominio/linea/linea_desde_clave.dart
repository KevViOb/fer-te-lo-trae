import '../descuento/descuento.dart';
import '../valor/colones.dart';
import 'linea_documento.dart';
import 'linea_envio.dart';
import 'linea_producto.dart';
import 'linea_servicio.dart';

/// La línea que dice [tipo] (`tipoPersistido`), leída de la base o de lo que manda otro equipo.
LineaDocumento lineaDesdeClave(
  String tipo, {
  required String id,
  required int orden,
  required String descripcion,
  required int cantidad,
  required Colones precioUnitario,
  required Descuento descuento,
  String? talla,
  String? color,
  String? marca,
  String? detalle,
}) =>
    switch (tipo) {
      'PRODUCTO' => LineaProducto(
          id: id,
          orden: orden,
          descripcion: descripcion,
          cantidad: cantidad,
          precioUnitario: precioUnitario,
          descuento: descuento,
          talla: talla,
          color: color,
          marca: marca,
          detalle: detalle,
        ),
      'SERVICIO' => LineaServicio(
          id: id,
          orden: orden,
          descripcion: descripcion,
          cantidad: cantidad,
          precioUnitario: precioUnitario,
          descuento: descuento,
        ),

      LineaEnvio.claveDeTipo =>
        LineaEnvio(id: id, orden: orden, monto: precioUnitario, descuento: descuento),
      _ => throw ArgumentError.value(tipo, 'tipo', 'No hay ninguna clase de línea con esa clave'),
    };
