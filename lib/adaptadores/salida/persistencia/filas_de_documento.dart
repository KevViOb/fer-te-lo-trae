/// Cómo se escribe un documento y cómo se lee de vuelta.
library;

import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/dominio/auditoria/anulacion.dart';
import '../../../nucleo/dominio/credito/abono.dart';
import '../../../nucleo/dominio/descuento/descuento.dart';
import '../../../nucleo/dominio/documento/cotizacion.dart';
import '../../../nucleo/dominio/documento/documento.dart';
import '../../../nucleo/dominio/documento/factura.dart';
import '../../../nucleo/dominio/linea/linea_desde_clave.dart';
import '../../../nucleo/dominio/linea/linea_documento.dart';
import '../../../nucleo/dominio/linea/linea_producto.dart';
import '../../../nucleo/dominio/pago/pago.dart';
import '../../../nucleo/dominio/pago/pago_efectivo.dart';
import '../../../nucleo/dominio/pago/pago_electronico.dart';
import '../../../nucleo/dominio/valor/colones.dart';
import 'marca_de_tiempo.dart';

/// Las columnas de `documentos` que dicen qué se vendió, a quién y por cuánto.
Map<String, Object?> contenidoDeDocumento(Documento documento) => <String, Object?>{
      'cliente_id': documento.clienteId,
      'subtotal': documento.subtotal.monto,
      'tipo_desc_total': documento.descuentoTotal.tipoPersistido,
      'valor_desc_total': documento.descuentoTotal.valorPersistido,
      'monto_desc_total': documento.montoDescuentoTotal.monto,
      'total': documento.total.monto,
    };

/// Guarda [documento] entero, con sus líneas y sus pagos, en la transacción de [donde].
Future<void> insertarDocumento(
  DatabaseExecutor donde,
  Documento documento, {
  String? versionesPrevias,
}) async {
  await donde.insert('documentos', <String, Object?>{
    'id': documento.id,
    'tipo': documento.tipoPersistido,
    'serie': documento.numero.serie.clave,
    'numero': documento.numero.valor,
    'usuario_id': documento.usuarioId,
    'dispositivo_id': documento.dispositivoId,
    'fecha_hora': MarcaDeTiempo.aEnteroObligatorio(documento.fechaHora),
    ...contenidoDeDocumento(documento),
    ..._columnasPropiasDe(documento),
    'versiones_previas': versionesPrevias,
  });

  await insertarLineasYPagos(donde, documento);
}

/// Las columnas que dependen de qué documento es.
Map<String, Object?> _columnasPropiasDe(Documento documento) {
  if (documento is Factura) {
    return <String, Object?>{
      'dia_contable': documento.diaContable.texto,
      'estado': documento.estado.clave,
      'vence_el': null,
      'cotizacion_origen_id': documento.cotizacionOrigenId,
      'corregida_en': MarcaDeTiempo.aEntero(documento.corregidaEn),
    };
  }
  if (documento is Cotizacion) {
    return <String, Object?>{
      'dia_contable': null,
      'estado': documento.estado.clave,
      'vence_el': MarcaDeTiempo.aEnteroObligatorio(documento.venceEl.cuando),

      'cotizacion_origen_id': null,

      'corregida_en': null,
    };
  }
  throw ArgumentError.value(
    documento.runtimeType,
    'documento',
    'No es ninguno de los dos hijos que la decisión declara, así que no se sabe con qué día '
        'contable, estado ni vencimiento guardarlo',
  );
}

/// Escribe las líneas de [documento] y, si es una factura, sus pagos, en la transacción de [donde].
Future<void> insertarLineasYPagos(DatabaseExecutor donde, Documento documento) async {
  for (final LineaDocumento linea in documento.lineas) {
    await donde.insert('lineas_documento', _filaDeLinea(documento.id, linea));
  }

  if (documento is Factura) {
    for (int i = 0; i < documento.pagos.length; i++) {
      await donde.insert('pagos', _filaDePago(documento.id, i + 1, documento.pagos[i]));
    }
  }
}

/// Cambia las líneas y los pagos de [documento] por los que trae.
Future<void> reemplazarLineasYPagos(DatabaseExecutor donde, Documento documento) async {
  for (final String tabla in <String>['lineas_documento', 'pagos']) {
    await donde.delete(tabla, where: 'documento_id = ?', whereArgs: <Object?>[documento.id]);
  }
  await insertarLineasYPagos(donde, documento);
}

/// La constancia de una anulación.
Map<String, Object?> filaDeAnulacion(Anulacion anulacion) => <String, Object?>{
      'id': anulacion.id,
      'documento_id': anulacion.facturaId,
      'usuario_id': anulacion.usuarioId,
      'motivo': anulacion.motivo.texto,
      'fecha_hora': MarcaDeTiempo.aEnteroObligatorio(anulacion.fechaHora),
      'monto_por_devolver': anulacion.montoPorDevolver?.monto,
    };

Map<String, Object?> _filaDeLinea(String documentoId, LineaDocumento linea) {
  final LineaProducto? producto = linea is LineaProducto ? linea : null;

  return <String, Object?>{
    'id': linea.id,
    'documento_id': documentoId,
    'orden': linea.orden,
    'tipo': linea.tipoPersistido,
    'descripcion': linea.descripcion,
    'talla': producto?.talla,
    'color': producto?.color,
    'marca': producto?.marca,
    'detalle': producto?.detalle,
    'cantidad': linea.cantidad,
    'precio_unitario': linea.precioUnitario.monto,
    'tipo_descuento': linea.descuento.tipoPersistido,
    'valor_descuento': linea.descuento.valorPersistido,
    'monto_descuento': linea.montoDescuento.monto,
    'subtotal': linea.subtotal.monto,
  };
}

Map<String, Object?> _filaDePago(String documentoId, int orden, Pago pago) => <String, Object?>{
      ..._cobro(pago),
      'documento_id': documentoId,
      'orden': orden,
    };

Map<String, Object?> filaDeAbono(Abono abono, {required String clienteId}) => <String, Object?>{
      ..._cobro(abono.pago),
      'cuenta_id': abono.cuentaId,
      'dia_contable': abono.diaContable.texto,
      'usuario_id': abono.usuarioId,
      'cliente_id': clienteId,
    };

/// Lo que un pago y un abono guardan igual, porque son lo mismo.
Map<String, Object?> _cobro(Pago pago) {
  final PagoEfectivo? enEfectivo = pago is PagoEfectivo ? pago : null;
  final PagoElectronico? electronico = pago is PagoElectronico ? pago : null;

  return <String, Object?>{
    'id': pago.id,
    'forma': pago.forma.clave,
    'monto': pago.monto.monto,
    'efectivo_entregado': enEfectivo?.efectivoEntregado.monto,
    'referencia': electronico?.referencia,
    'fecha_hora': MarcaDeTiempo.aEnteroObligatorio(pago.fechaHora),
  };
}

/// La cabecera de una factura con su anulación, si la tiene.
const String cabeceraConAnulacion =
    'SELECT d.*, a.id AS anulacion_id, a.usuario_id AS anulacion_usuario_id, '
    'a.motivo AS anulacion_motivo, a.fecha_hora AS anulacion_fecha_hora, '
    'a.monto_por_devolver AS anulacion_monto_por_devolver '
    'FROM documentos d LEFT JOIN anulaciones a ON a.documento_id = d.id';

/// La línea que guardó [_filaDeLinea].
LineaDocumento lineaDesde(Map<String, Object?> fila) => lineaDesdeClave(
      fila['tipo']! as String,
      id: fila['id']! as String,
      orden: fila['orden']! as int,
      descripcion: fila['descripcion']! as String,
      cantidad: fila['cantidad']! as int,
      precioUnitario: Colones.de(fila['precio_unitario']! as int),
      descuento: Descuento.desdeClave(
        fila['tipo_descuento']! as String,
        fila['valor_descuento']! as int,
      ),
      talla: fila['talla'] as String?,
      color: fila['color'] as String?,
      marca: fila['marca'] as String?,
      detalle: fila['detalle'] as String?,
    );
