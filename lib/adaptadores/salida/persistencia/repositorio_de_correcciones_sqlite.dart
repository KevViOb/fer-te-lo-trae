import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import '../../../nucleo/aplicacion/puertos/salida/repositorio_de_correcciones.dart';
import '../../../nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../../../nucleo/dominio/credito/cuenta_por_cobrar.dart';
import '../../../nucleo/dominio/documento/factura.dart';
import 'filas_de_documento.dart';
import 'marca_de_tiempo.dart';
import 'versiones_previas.dart';

/// Las correcciones de una factura emitida, sobre la base embebida.
class RepositorioDeCorreccionesSqlite implements RepositorioDeCorrecciones {
  const RepositorioDeCorreccionesSqlite();

  @override
  Future<void> corregir({
    required Factura leida,
    required Factura corregida,
    required ({CuentaPorCobrar leida, CuentaPorCobrar corregida})? cuenta,
    required UnidadDeTrabajo uow,
  }) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;

    final int? corregidaAntes = MarcaDeTiempo.aEntero(leida.corregidaEn);
    final int tocadas = await donde.update(
      'documentos',
      <String, Object?>{
        ...contenidoDeDocumento(corregida),
        'estado': corregida.estado.clave,
        'corregida_en': MarcaDeTiempo.aEntero(corregida.corregidaEn),
        'versiones_previas': await VersionesPrevias.sumando(
          leida.marca,
          tabla: 'documentos',
          id: leida.id,
          donde: donde,
        ),
      },
      where: 'id = ? AND tipo = ? AND estado = ? AND total = ? AND '
          '${corregidaAntes == null ? 'corregida_en IS NULL' : 'corregida_en = ?'}',
      whereArgs: <Object?>[
        leida.id,
        Factura.claveDeTipo,
        leida.estado.clave,
        leida.total.monto,
        ?corregidaAntes,
      ],
    );
    if (tocadas != 1) {
      throw FacturaQueCambio(leida.id);
    }

    await reemplazarLineasYPagos(donde, corregida);

    if (cuenta != null) {
      await _corregirCuenta(donde, cuenta.leida, cuenta.corregida);
    }
  }

  /// Condicionada a lo fiado, el saldo, lo cobrado de más y el estado que se leyeron.
  Future<void> _corregirCuenta(
    DatabaseExecutor donde,
    CuentaPorCobrar leida,
    CuentaPorCobrar corregida,
  ) async {
    final int tocadas = await donde.update(
      'cuentas_por_cobrar',
      <String, Object?>{
        'cliente_id': corregida.clienteId,
        'monto_original': corregida.montoOriginal.monto,
        'saldo': corregida.saldo.monto,
        'cobrado_de_mas': corregida.cobradoDeMas.monto,
        'estado': corregida.estado.clave,
      },
      where: 'id = ? AND monto_original = ? AND saldo = ? AND cobrado_de_mas = ? AND estado = ?',
      whereArgs: <Object?>[
        leida.id,
        leida.montoOriginal.monto,
        leida.saldo.monto,
        leida.cobradoDeMas.monto,
        leida.estado.clave,
      ],
    );
    if (tocadas != 1) {
      throw CuentaQueCambio(leida.id);
    }
  }
}
