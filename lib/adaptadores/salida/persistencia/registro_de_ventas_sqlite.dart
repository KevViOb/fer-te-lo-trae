import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/registro_de_ventas.dart';
import '../../../nucleo/dominio/caja/dia_contable.dart';
import '../../../nucleo/dominio/caja/periodo.dart';
import '../../../nucleo/dominio/caja/venta_exportada.dart';
import '../../../nucleo/dominio/cliente/codigo_cliente.dart';
import '../../../nucleo/dominio/documento/estado_de_factura.dart';
import '../../../nucleo/dominio/documento/factura.dart';
import '../../../nucleo/dominio/linea/linea_envio.dart';
import '../../../nucleo/dominio/numeracion/numero_de_documento.dart';
import '../../../nucleo/dominio/numeracion/serie_de_numeracion.dart';
import '../../../nucleo/dominio/pago/forma_de_pago.dart';
import '../../../nucleo/dominio/valor/colones.dart';
import 'marca_de_tiempo.dart';

/// Las filas del archivo de ventas, en una sola consulta.
class RegistroDeVentasSqlite implements RegistroDeVentas {
  const RegistroDeVentasSqlite(this._db);

  final Database _db;

  /// Lo pagado al emitir más lo abonado, en una forma.
  static String _pagadoEn(FormaDePago forma) =>
      '(SELECT COALESCE(SUM(p.monto), 0) FROM pagos p '
      ' WHERE p.documento_id = d.id AND p.forma = ?) + '
      '(SELECT COALESCE(SUM(a.monto), 0) FROM abonos a '
      ' JOIN cuentas_por_cobrar x ON x.id = a.cuenta_id '
      ' WHERE x.documento_id = d.id AND a.forma = ?) AS ${forma.name}';

  @override
  Future<List<VentaExportada>> del(Periodo periodo) async {
    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT d.serie, d.numero, d.fecha_hora, d.dia_contable, d.estado, d.total, '
      'c.codigo AS codigo, c.nombre AS cliente, u.nombre AS vendio, n.motivo AS motivo, '
      'k.saldo AS saldo, '
      'd.monto_desc_total + (SELECT COALESCE(SUM(l.monto_descuento), 0) FROM lineas_documento l '
      ' WHERE l.documento_id = d.id) AS descuento, '
      '(SELECT COALESCE(SUM(l.subtotal), 0) FROM lineas_documento l '
      ' WHERE l.documento_id = d.id AND l.tipo = ?) AS envio, '
      '${FormaDePago.values.map(_pagadoEn).join(', ')} '
      'FROM documentos d '
      'LEFT JOIN clientes c ON c.id = d.cliente_id '
      'LEFT JOIN usuarios u ON u.id = d.usuario_id '
      'LEFT JOIN cuentas_por_cobrar k ON k.documento_id = d.id '
      'LEFT JOIN anulaciones n ON n.documento_id = d.id '
      'WHERE d.tipo = ? AND d.dia_contable BETWEEN ? AND ? '
      'ORDER BY d.dia_contable, d.numero',
      <Object?>[
        LineaEnvio.claveDeTipo,
        for (final FormaDePago forma in FormaDePago.values) ...<Object?>[forma.clave, forma.clave],
        Factura.claveDeTipo,
        periodo.desde.texto,
        periodo.hasta.texto,
      ],
    );

    return <VentaExportada>[for (final Map<String, Object?> fila in filas) _ventaDesde(fila)];
  }

  VentaExportada _ventaDesde(Map<String, Object?> fila) {
    final EstadoDeFactura estado = EstadoDeFactura.desdeClave(fila['estado']! as String);
    final int? codigo = fila['codigo'] as int?;
    Colones montoDe(String columna) => Colones.de(fila[columna]! as int);

    return VentaExportada(
      numero: NumeroDeDocumento(
        serie: SerieDeNumeracion.desdeClave(fila['serie']! as String),
        valor: fila['numero']! as int,
      ),
      fechaHora: MarcaDeTiempo.aFechaObligatoria(fila['fecha_hora']!),
      diaContable: DiaContable.deTexto(fila['dia_contable']! as String),
      codigoDeCliente: codigo == null ? null : CodigoCliente(codigo).presentado,
      cliente: fila['cliente'] as String?,
      estado: estado,
      descuento: montoDe('descuento'),
      envio: montoDe('envio'),
      total: montoDe('total'),
      efectivo: montoDe(FormaDePago.efectivo.name),
      sinpe: montoDe(FormaDePago.sinpe.name),
      transferencia: montoDe(FormaDePago.transferencia.name),
      saldo: Colones.de((fila['saldo'] as int?) ?? 0),
      vendio: fila['vendio'] as String?,
      motivoDeAnulacion: fila['motivo'] as String?,
    );
  }
}
