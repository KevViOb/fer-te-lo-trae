import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/historial_de_cliente.dart';
import '../../../nucleo/dominio/cliente/compras_de_cliente.dart';
import '../../../nucleo/dominio/credito/estado_de_cuenta.dart';
import '../../../nucleo/dominio/documento/factura.dart';
import '../../../nucleo/dominio/valor/colones.dart';
import 'repositorio_documentos_sqlite.dart';

class HistorialDeClienteSqlite implements HistorialDeCliente {
  const HistorialDeClienteSqlite(this._db);

  final Database _db;

  @override
  Future<List<CompraDeCliente>> de(String clienteId) async {
    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT d.id, d.serie, d.numero, d.fecha_hora, d.dia_contable, d.estado, d.total, '
      'c.nombre AS cliente, COALESCE(x.saldo, 0) AS debe '
      'FROM documentos d '
      'LEFT JOIN clientes c ON c.id = d.cliente_id '
      'LEFT JOIN cuentas_por_cobrar x ON x.documento_id = d.id AND x.estado = ? '
      'WHERE d.tipo = ? AND d.cliente_id = ? '
      'ORDER BY d.fecha_hora DESC, d.numero DESC',
      <Object?>[EstadoDeCuenta.abierta.clave, Factura.claveDeTipo, clienteId],
    );

    return <CompraDeCliente>[
      for (final Map<String, Object?> fila in filas)
        CompraDeCliente(
          factura: resumenDeFacturaDesde(fila),
          debe: Colones.de(fila['debe']! as int),
        ),
    ];
  }
}
