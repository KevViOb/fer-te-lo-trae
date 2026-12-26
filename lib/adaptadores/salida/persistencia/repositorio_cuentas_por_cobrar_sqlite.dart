import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../../../nucleo/dominio/credito/abono.dart';
import '../../../nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import '../../../nucleo/dominio/credito/deuda_de_cliente.dart';
import '../../../nucleo/dominio/credito/cuenta_por_cobrar.dart';
import '../../../nucleo/dominio/credito/estado_de_cuenta.dart';
import '../../../nucleo/dominio/caja/dia_contable.dart';
import '../../../nucleo/dominio/cliente/codigo_cliente.dart';
import '../../../nucleo/dominio/numeracion/numero_de_documento.dart';
import '../../../nucleo/dominio/numeracion/serie_de_numeracion.dart';
import '../../../nucleo/dominio/pago/forma_de_pago.dart';
import '../../../nucleo/dominio/pago/pago.dart';
import '../../../nucleo/dominio/pago/pago_efectivo.dart';
import '../../../nucleo/dominio/pago/pago_electronico.dart';
import '../../../nucleo/dominio/valor/colones.dart';
import 'filas_de_documento.dart';
import 'marca_de_tiempo.dart';

/// Las cuentas por cobrar sobre la base embebida.
class RepositorioCuentasPorCobrarSqlite implements RepositorioCuentasPorCobrar {
  const RepositorioCuentasPorCobrarSqlite(this._db);

  final Database _db;

  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;

    await donde.insert('cuentas_por_cobrar', <String, Object?>{
      'id': cuenta.id,
      'documento_id': cuenta.documentoId,
      'cliente_id': cuenta.clienteId,

      'monto_original': cuenta.montoOriginal.monto,
      'saldo': cuenta.saldo.monto,
      'cobrado_de_mas': cuenta.cobradoDeMas.monto,

      'estado': cuenta.estado.clave,
    });
  }

  @override
  Future<Colones> saldoDe(String clienteId) async {
    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT COALESCE(SUM(saldo), 0) AS saldo '
      'FROM cuentas_por_cobrar WHERE cliente_id = ? AND estado = ?',
      <Object?>[clienteId, EstadoDeCuenta.abierta.clave],
    );

    return Colones.de(filas.single['saldo']! as int);
  }

  @override
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId) async {
    final List<Map<String, Object?>> filas = await _db.query(
      'cuentas_por_cobrar',
      where: 'documento_id = ?',
      whereArgs: <Object?>[documentoId],
    );

    if (filas.isEmpty) {
      return null;
    }

    final Map<String, Object?> f = filas.single;

    return CuentaPorCobrar.rehidratada(
      id: f['id']! as String,
      documentoId: f['documento_id']! as String,
      clienteId: f['cliente_id']! as String,
      montoOriginal: Colones.de(f['monto_original']! as int),
      saldo: Colones.de(f['saldo']! as int),
      cobradoDeMas: Colones.de(f['cobrado_de_mas']! as int),
      estado: EstadoDeCuenta.desdeClave(f['estado']! as String),
    );
  }

  @override
  Future<List<Abono>> abonosDe(String documentoId) async {
    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT a.* FROM abonos a JOIN cuentas_por_cobrar x ON x.id = a.cuenta_id '
      'WHERE x.documento_id = ? ORDER BY a.fecha_hora, a.id',
      <Object?>[documentoId],
    );
    return filas.map(_abonoDe).toList();
  }

  /// Deja la cuenta `ANULADA` si sigue como se leyó.
  @override
  Future<void> anular(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;
    final int tocadas = await donde.update(
      'cuentas_por_cobrar',
      <String, Object?>{'estado': EstadoDeCuenta.anulada.clave},
      where: 'id = ? AND saldo = ? AND monto_original = ? AND cobrado_de_mas = ? AND estado <> ?',
      whereArgs: <Object?>[
        cuenta.id,
        cuenta.saldo.monto,
        cuenta.montoOriginal.monto,
        cuenta.cobradoDeMas.monto,
        EstadoDeCuenta.anulada.clave,
      ],
    );
    if (tocadas != 1) {
      throw CuentaQueCambio(cuenta.id);
    }
  }

  @override
  Future<void> registrarAbono(
    Abono abono,
    CuentaPorCobrar cuenta,
    UnidadDeTrabajo uow,
  ) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;

    final int tocadas = await donde.update(
      'cuentas_por_cobrar',
      <String, Object?>{
        'saldo': cuenta.saldo.monto,
        'estado': cuenta.estado.clave,
      },
      where: 'id = ? AND cliente_id = ? AND estado = ? AND saldo = ?',
      whereArgs: <Object?>[
        cuenta.id,
        cuenta.clienteId,
        EstadoDeCuenta.abierta.clave,
        (cuenta.saldo + abono.monto).monto,
      ],
    );
    if (tocadas != 1) {
      throw CuentaQueCambio(cuenta.id);
    }

    await donde.insert('abonos', filaDeAbono(abono, clienteId: cuenta.clienteId));
  }

  @override
  Future<List<DeudaDeCliente>> quienesDeben() async {
    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT c.id AS id, c.codigo AS codigo, c.nombre AS nombre, '
      'SUM(x.saldo) AS saldo, COUNT(*) AS cuentas '
      'FROM cuentas_por_cobrar x '
      'JOIN clientes c ON c.id = x.cliente_id '
      'WHERE x.estado = ? '
      'GROUP BY c.id, c.codigo, c.nombre '
      'ORDER BY saldo DESC, c.nombre ASC',
      <Object?>[EstadoDeCuenta.abierta.clave],
    );

    return filas
        .map((Map<String, Object?> f) => DeudaDeCliente(
              clienteId: f['id']! as String,
              codigo: CodigoCliente(f['codigo']! as int),
              nombre: f['nombre']! as String,
              saldo: Colones.de(f['saldo']! as int),
              cuentas: f['cuentas']! as int,
            ))
        .toList();
  }

  @override
  Future<List<CuentaDeLaDeuda>> deudaDe(String clienteId) async {
    final List<Map<String, Object?>> cuentas = await _db.rawQuery(
      'SELECT x.id AS id, x.documento_id AS documento_id, '
      'x.monto_original AS monto_original, x.saldo AS saldo, '
      'd.serie AS serie, d.numero AS numero, d.fecha_hora AS fecha_hora '
      'FROM cuentas_por_cobrar x '
      'JOIN documentos d ON d.id = x.documento_id '
      'WHERE x.cliente_id = ? AND x.estado = ? '
      'ORDER BY d.fecha_hora DESC',
      <Object?>[clienteId, EstadoDeCuenta.abierta.clave],
    );

    if (cuentas.isEmpty) {
      return const <CuentaDeLaDeuda>[];
    }

    final List<String> ids =
        cuentas.map((Map<String, Object?> f) => f['id']! as String).toList();
    final String huecos = List<String>.filled(ids.length, '?').join(', ');

    final List<Map<String, Object?>> abonos = await _db.rawQuery(
      'SELECT * FROM abonos WHERE cuenta_id IN ($huecos) ORDER BY fecha_hora DESC',
      ids,
    );

    final Map<String, List<Abono>> porCuenta = <String, List<Abono>>{};
    for (final Map<String, Object?> a in abonos) {
      porCuenta.putIfAbsent(a['cuenta_id']! as String, () => <Abono>[]).add(_abonoDe(a));
    }

    return cuentas
        .map((Map<String, Object?> f) => CuentaDeLaDeuda(
              cuentaId: f['id']! as String,
              facturaId: f['documento_id']! as String,
              numero: NumeroDeDocumento(
                serie: SerieDeNumeracion.desdeClave(f['serie']! as String),
                valor: f['numero']! as int,
              ),
              fechaHora: MarcaDeTiempo.aFechaObligatoria(f['fecha_hora']!),
              montoOriginal: Colones.de(f['monto_original']! as int),
              saldo: Colones.de(f['saldo']! as int),
              abonos: porCuenta[f['id']] ?? const <Abono>[],
            ))
        .toList();
  }

  /// Reconstruye un abono desde su fila.
  Abono _abonoDe(Map<String, Object?> f) {
    final FormaDePago forma = FormaDePago.desdeClave(f['forma']! as String);
    final Colones monto = Colones.de(f['monto']! as int);
    final DateTime cuando = MarcaDeTiempo.aFechaObligatoria(f['fecha_hora']!);
    final String id = f['id']! as String;

    final Pago pago = forma == FormaDePago.efectivo
        ? PagoEfectivo(
            id: id,
            monto: monto,
            fechaHora: cuando,
            efectivoEntregado: Colones.de(f['efectivo_entregado']! as int),
          )
        : PagoElectronico(
            id: id,
            monto: monto,
            fechaHora: cuando,
            canal: forma == FormaDePago.sinpe
                ? CanalElectronico.sinpe
                : CanalElectronico.transferencia,
            referencia: f['referencia'] as String?,
          );

    return Abono.rehidratado(
      pago: pago,
      cuentaId: f['cuenta_id']! as String,
      diaContable: DiaContable.deTexto(f['dia_contable']! as String),
      usuarioId: f['usuario_id'] as String?,
    );
  }
}
