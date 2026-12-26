import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/articulos_escritos.dart';
import '../../../nucleo/dominio/documento/estado_de_factura.dart';
import '../../../nucleo/dominio/documento/factura.dart';
import '../../../nucleo/dominio/linea/articulo_escrito.dart';
import '../../../nucleo/dominio/valor/colones.dart';
import 'marca_de_tiempo.dart';

/// Las líneas de producto y de servicio de las facturas que cuentan como venta.
class ArticulosEscritosSqlite implements ArticulosEscritos {
  const ArticulosEscritosSqlite(this._db);

  final Database _db;

  @override
  Future<List<ArticuloEscrito>> vendidos() async {
    final List<String> estados = <String>[
      for (final EstadoDeFactura e in EstadoDeFactura.values)
        if (e.cuentaComoVenta) e.clave,
    ];
    final List<String> clases = <String>[
      for (final ClaseDeArticulo c in ClaseDeArticulo.values) c.clave,
    ];
    String huecos(List<String> valores) => List<String>.filled(valores.length, '?').join(', ');

    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT l.tipo, l.descripcion, l.precio_unitario, l.orden, d.id, d.fecha_hora '
      'FROM lineas_documento l JOIN documentos d ON d.id = l.documento_id '
      'WHERE d.tipo = ? AND d.estado IN (${huecos(estados)}) '
      'AND l.tipo IN (${huecos(clases)})',
      <Object?>[Factura.claveDeTipo, ...estados, ...clases],
    );

    return <ArticuloEscrito>[
      for (final Map<String, Object?> fila in filas)
        ArticuloEscrito(
          clase: ClaseDeArticulo.desdeClave(fila['tipo']! as String),
          descripcion: fila['descripcion']! as String,
          precioUnitario: Colones.de(fila['precio_unitario']! as int),
          vendidoEn: MarcaDeTiempo.aFechaObligatoria(fila['fecha_hora']! as int),
          documentoId: fila['id']! as String,
          orden: fila['orden']! as int,
        ),
    ];
  }
}
