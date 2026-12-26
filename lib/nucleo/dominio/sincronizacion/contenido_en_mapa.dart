/// Las líneas y los descuentos, escritos como mapa y leídos de vuelta.
library;

import '../descuento/descuento.dart';
import '../linea/linea_desde_clave.dart';
import '../linea/linea_documento.dart';
import '../linea/linea_producto.dart';
import '../valor/colones.dart';
import 'lector_de_mapa.dart';

Map<String, Object?> descuentoAMapa(Descuento descuento) => <String, Object?>{
      'tipo': descuento.tipoPersistido,
      'valor': descuento.valorPersistido,
    };

Descuento descuentoDesdeMapa(LectorDeMapa mapa) =>
    Descuento.desdeClave(mapa.texto('tipo'), mapa.entero('valor'));

/// Sin el orden.
Map<String, Object?> lineaAMapa(LineaDocumento linea) {
  final LineaProducto? producto = linea is LineaProducto ? linea : null;
  return <String, Object?>{
    'id': linea.id,
    'tipo': linea.tipoPersistido,
    'descripcion': linea.descripcion,
    'talla': producto?.talla,
    'color': producto?.color,
    'marca': producto?.marca,
    'detalle': producto?.detalle,
    'cantidad': linea.cantidad,
    'precioUnitario': linea.precioUnitario.monto,
    'descuento': descuentoAMapa(linea.descuento),
  };
}

LineaDocumento lineaDesdeMapa(LectorDeMapa mapa, {required int orden}) => lineaDesdeClave(
      mapa.texto('tipo'),
      id: mapa.identificador('id'),
      orden: orden,
      descripcion: mapa.texto('descripcion'),
      cantidad: mapa.entero('cantidad'),
      precioUnitario: Colones.de(mapa.entero('precioUnitario')),
      descuento: descuentoDesdeMapa(mapa.mapa('descuento')),
      talla: mapa.textoONulo('talla'),
      color: mapa.textoONulo('color'),
      marca: mapa.textoONulo('marca'),
      detalle: mapa.textoONulo('detalle'),
    );
