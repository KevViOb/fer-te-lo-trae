import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../../../nucleo/dominio/auditoria/anulacion.dart';
import '../../../nucleo/dominio/caja/cierre_de_caja.dart';
import '../../../nucleo/dominio/caja/dia_contable.dart';
import '../../../nucleo/dominio/caja/ingresos_por_forma.dart';
import '../../../nucleo/dominio/caja/lo_mas_vendido.dart';
import '../../../nucleo/dominio/caja/periodo.dart';
import '../../../nucleo/dominio/caja/total_del_periodo.dart';
import '../../../nucleo/dominio/credito/estado_de_cuenta.dart';
import '../../../nucleo/dominio/descuento/descuento.dart';
import '../../../nucleo/dominio/documento/cotizacion.dart';
import '../../../nucleo/dominio/documento/documento.dart';
import '../../../nucleo/dominio/documento/estado_de_cotizacion.dart';
import '../../../nucleo/dominio/documento/estado_de_factura.dart';
import '../../../nucleo/dominio/documento/factura.dart';
import '../../../nucleo/dominio/documento/resumen_de_cotizacion.dart';
import '../../../nucleo/dominio/documento/vencimiento.dart';
import '../../../nucleo/dominio/documento/resumen_de_factura.dart';
import '../../../nucleo/dominio/documento/tasa_de_conversion.dart';
import '../../../nucleo/dominio/linea/linea_envio.dart';
import '../../../nucleo/dominio/numeracion/numero_de_documento.dart';
import '../../../nucleo/dominio/pago/forma_de_pago.dart';
import '../../../nucleo/dominio/pago/pago.dart';
import '../../../nucleo/dominio/pago/pago_efectivo.dart';
import '../../../nucleo/dominio/pago/pago_electronico.dart';
import '../../../nucleo/dominio/numeracion/serie_de_numeracion.dart';
import '../../../nucleo/dominio/valor/colones.dart';
import 'filas_de_documento.dart';
import 'marca_de_tiempo.dart';
import 'versiones_previas.dart';

/// La fila de un listado, con las columnas de `documentos` y el nombre como `cliente`.
ResumenDeFactura resumenDeFacturaDesde(Map<String, Object?> fila) => ResumenDeFactura(
      id: fila['id']! as String,
      numero: NumeroDeDocumento(
        serie: SerieDeNumeracion.desdeClave(fila['serie']! as String),
        valor: fila['numero']! as int,
      ),
      fechaHora: MarcaDeTiempo.aFechaObligatoria(fila['fecha_hora']!),
      diaContable: DiaContable.deTexto(fila['dia_contable']! as String),
      cliente: fila['cliente'] as String?,
      estado: EstadoDeFactura.desdeClave(fila['estado']! as String),
      total: Colones.de(fila['total']! as int),
    );

/// Las facturas emitidas, sobre la base embebida.
class RepositorioDocumentosSqlite implements RepositorioDocumentos {
  const RepositorioDocumentosSqlite(this._db);

  final Database _db;

  @override
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow) async {
    await insertarDocumento(uow.contexto as DatabaseExecutor, documento);
  }

  @override
  Future<Factura?> porId(String id) async {
    final List<Map<String, Object?>> cabecera = await _db.rawQuery(
      '$cabeceraConAnulacion WHERE d.id = ? AND d.tipo = ? LIMIT 1',
      <Object?>[id, Factura.claveDeTipo],
    );
    return cabecera.isEmpty ? null : _completar(cabecera.first);
  }

  /// La factura entera a partir de su [cabecera].
  Future<Factura> _completar(Map<String, Object?> cabecera) async {
    final String id = cabecera['id']! as String;

    final List<Map<String, Object?>> lineas = await _db.query(
      'lineas_documento',
      where: 'documento_id = ?',
      whereArgs: <Object?>[id],
      orderBy: 'orden',
    );

    final List<Map<String, Object?>> pagos = await _db.query(
      'pagos',
      where: 'documento_id = ?',
      whereArgs: <Object?>[id],
      orderBy: 'orden',
    );

    return _facturaDesde(cabecera, lineas, pagos);
  }

  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) async {
    final (int desde, int hastaExclusivo) =
        MarcaDeTiempo.rangoLocalDe(periodo.desde, periodo.hasta);

    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT d.id, d.serie, d.numero, d.fecha_hora, d.vence_el, d.total, '
      'c.nombre AS cliente '
      'FROM documentos d '
      'LEFT JOIN clientes c ON c.id = d.cliente_id '
      'WHERE d.tipo = ? AND d.fecha_hora >= ? AND d.fecha_hora < ? '
      'ORDER BY d.fecha_hora DESC, d.numero DESC',
      <Object?>[Cotizacion.claveDeTipo, desde, hastaExclusivo],
    );

    return filas.map(_resumenDeCotizacionDesde).toList();
  }

  ResumenDeCotizacion _resumenDeCotizacionDesde(Map<String, Object?> fila) =>
      ResumenDeCotizacion(
        id: fila['id']! as String,
        numero: NumeroDeDocumento(
          serie: SerieDeNumeracion.desdeClave(fila['serie']! as String),
          valor: fila['numero']! as int,
        ),
        fechaHora: MarcaDeTiempo.aFechaObligatoria(fila['fecha_hora']!),
        cliente: fila['cliente'] as String?,

        venceEl: Vencimiento.leido(MarcaDeTiempo.aFechaObligatoria(fila['vence_el']!)),
        total: Colones.de(fila['total']! as int),
      );

  @override
  Future<Cotizacion?> cotizacionPorId(String id) async {
    final List<Map<String, Object?>> cabecera = await _db.query(
      'documentos',
      where: 'id = ? AND tipo = ?',
      whereArgs: <Object?>[id, Cotizacion.claveDeTipo],
      limit: 1,
    );
    if (cabecera.isEmpty) {
      return null;
    }

    final List<Map<String, Object?>> lineas = await _db.query(
      'lineas_documento',
      where: 'documento_id = ?',
      whereArgs: <Object?>[id],
      orderBy: 'orden',
    );

    final Map<String, Object?> fila = cabecera.first;

    return Cotizacion(
      id: fila['id']! as String,
      numero: NumeroDeDocumento(
        serie: SerieDeNumeracion.desdeClave(fila['serie']! as String),
        valor: fila['numero']! as int,
      ),
      fechaHora: MarcaDeTiempo.aFechaObligatoria(fila['fecha_hora']!),
      clienteId: fila['cliente_id'] as String?,
      usuarioId: fila['usuario_id']! as String,
      dispositivoId: fila['dispositivo_id']! as String,
      lineas: lineas.map(lineaDesde).toList(),
      descuentoTotal: Descuento.desdeClave(
        fila['tipo_desc_total']! as String,
        fila['valor_desc_total']! as int,
      ),
      venceEl: Vencimiento.leido(MarcaDeTiempo.aFechaObligatoria(fila['vence_el']!)),
      estado: EstadoDeCotizacion.desdeClave(fila['estado']! as String),
    );
  }

  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) async {
    final List<Map<String, Object?>> cabeceras = await _db.rawQuery(
      '$cabeceraConAnulacion WHERE d.cotizacion_origen_id = ? ORDER BY d.fecha_hora, d.numero',
      <Object?>[cotizacionId],
    );
    return <Factura>[
      for (final Map<String, Object?> cabecera in cabeceras) await _completar(cabecera),
    ];
  }

  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;

    final int tocadas = await donde.update(
      'documentos',
      <String, Object?>{'estado': EstadoDeCotizacion.convertida.clave},
      where: 'id = ? AND tipo = ? AND estado = ?',
      whereArgs: <Object?>[
        cotizacionId,
        Cotizacion.claveDeTipo,
        EstadoDeCotizacion.vigente.clave,
      ],
    );
    if (tocadas == 1) {
      return;
    }
    final List<Map<String, Object?>> filas = await donde.query(
      'documentos',
      columns: <String>['serie', 'numero'],
      where: 'id = ? AND tipo = ?',
      whereArgs: <Object?>[cotizacionId, Cotizacion.claveDeTipo],
    );
    if (filas.isEmpty) {
      throw ArgumentError.value(
        cotizacionId,
        'cotizacionId',
        'No hay ninguna cotización con ese identificador',
      );
    }
    final NumeroDeDocumento numero = NumeroDeDocumento(
      serie: SerieDeNumeracion.desdeClave(filas.single['serie']! as String),
      valor: filas.single['numero']! as int,
    );
    throw CotizacionYaConvertida('La cotización ${numero.presentado} ya se convirtió en venta');
  }

  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;

    await donde.update(
      'documentos',
      <String, Object?>{'estado': EstadoDeFactura.pagada.clave},
      where: 'id = ? AND tipo = ?',
      whereArgs: <Object?>[facturaId, Factura.claveDeTipo],
    );
  }

  /// Las dos mitades de la anulación, en la transacción que llega.
  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;

    final List<Map<String, Object?>> filas = await donde.query(
      'documentos',
      columns: <String>['fecha_hora', 'corregida_en'],
      where: 'id = ? AND tipo = ?',
      whereArgs: <Object?>[anulacion.facturaId, Factura.claveDeTipo],
    );
    if (filas.isEmpty) {
      throw ArgumentError.value(
        anulacion.facturaId,
        'anulacion.facturaId',
        'No hay ninguna factura con ese identificador',
      );
    }
    final DateTime reemplazada = MarcaDeTiempo.aFechaObligatoria(
      filas.single['corregida_en'] ?? filas.single['fecha_hora']!,
    );
    if (!anulacion.fechaHora.isAfter(reemplazada)) {
      throw FacturaQueCambio(anulacion.facturaId);
    }
    await donde.update(
      'documentos',
      <String, Object?>{
        'estado': EstadoDeFactura.anulada.clave,
        'versiones_previas': await VersionesPrevias.sumando(
          reemplazada,
          tabla: 'documentos',
          id: anulacion.facturaId,
          donde: donde,
        ),
      },
      where: 'id = ?',
      whereArgs: <Object?>[anulacion.facturaId],
    );
    if (anulacion.montoPorDevolver == null) {
      final List<Map<String, Object?>> cuentas = await donde.query(
        'cuentas_por_cobrar',
        columns: <String>['id'],
        where: 'documento_id = ?',
        whereArgs: <Object?>[anulacion.facturaId],
        limit: 1,
      );
      if (cuentas.isNotEmpty) {
        throw FacturaQueCambio(anulacion.facturaId);
      }
    }

    await donde.insert('anulaciones', filaDeAnulacion(anulacion));
  }

  @override
  Future<CierreCaja> cierreDe(DiaContable dia) async {
    final List<String> estados = _estadosQueCuentan;
    final String huecos = _huecosPara(estados);

    const String delDia = 'd.tipo = ? AND d.dia_contable = ? AND d.estado IN';
    final List<Object?> args = <Object?>[Factura.claveDeTipo, dia.texto, ...estados];

    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT '
      '(SELECT COUNT(*) FROM documentos d WHERE $delDia ($huecos)) AS facturas, '
      '(SELECT COALESCE(SUM(d.total), 0) FROM documentos d WHERE $delDia ($huecos)) AS vendido, '
      '(SELECT COALESCE(SUM(p.monto), 0) FROM pagos p '
      ' JOIN documentos d ON d.id = p.documento_id WHERE $delDia ($huecos)) AS de_pagos, '
      '(SELECT COALESCE(SUM(a.monto), 0) FROM $_abonosQueCuentan WHERE a.dia_contable = ?) AS de_abonos',
      <Object?>[...args, ...args, ...args, ..._estadosDeCuentaQueCuentan, dia.texto],
    );

    final Map<String, Object?> fila = filas.first;

    return CierreCaja(
      dia: dia,
      facturas: fila['facturas']! as int,
      vendido: Colones.de(fila['vendido']! as int),

      recibido: Colones.de((fila['de_pagos']! as int) + (fila['de_abonos']! as int)),
    );
  }

  /// Las claves de los estados que cuentan como venta.
  static List<String> get _estadosQueCuentan => EstadoDeFactura.values
      .where((EstadoDeFactura e) => e.cuentaComoVenta)
      .map((EstadoDeFactura e) => e.clave)
      .toList();

  static String _huecosPara(List<String> valores) =>
      List<String>.filled(valores.length, '?').join(', ');

  /// De dónde leen los abonos las cuatro consultas de dinero.
  static String get _abonosQueCuentan =>
      'abonos a JOIN cuentas_por_cobrar c ON c.id = a.cuenta_id '
      'AND c.estado IN (${_huecosPara(_estadosDeCuentaQueCuentan)})';

  /// Las claves de los estados de cuenta cuyos abonos cuentan.
  static List<String> get _estadosDeCuentaQueCuentan => EstadoDeCuenta.values
      .where((EstadoDeCuenta e) => e.cuentanSusAbonos)
      .map((EstadoDeCuenta e) => e.clave)
      .toList();

  @override
  Future<TotalDelPeriodo> totalDe(Periodo periodo) async {
    final List<String> estados = _estadosQueCuentan;
    final String huecos = _huecosPara(estados);

    const String enRango =
        'd.tipo = ? AND d.dia_contable BETWEEN ? AND ? AND d.estado IN';
    final List<Object?> args = <Object?>[
      Factura.claveDeTipo,
      periodo.desde.texto,
      periodo.hasta.texto,
      ...estados,
    ];

    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT '
      '(SELECT COUNT(*) FROM documentos d WHERE $enRango ($huecos)) AS facturas, '
      '(SELECT COALESCE(SUM(d.total), 0) FROM documentos d WHERE $enRango ($huecos)) AS vendido, '
      '(SELECT COALESCE(SUM(p.monto), 0) FROM pagos p '
      ' JOIN documentos d ON d.id = p.documento_id WHERE $enRango ($huecos)) AS de_pagos, '
      '(SELECT COALESCE(SUM(a.monto), 0) FROM $_abonosQueCuentan '
      ' WHERE a.dia_contable BETWEEN ? AND ?) AS de_abonos',
      <Object?>[
        ...args,
        ...args,
        ...args,
        ..._estadosDeCuentaQueCuentan,
        periodo.desde.texto,
        periodo.hasta.texto,
      ],
    );

    final Map<String, Object?> fila = filas.first;

    return TotalDelPeriodo(
      periodo: periodo,
      facturas: fila['facturas']! as int,
      vendido: Colones.de(fila['vendido']! as int),

      recibido: Colones.de((fila['de_pagos']! as int) + (fila['de_abonos']! as int)),
    );
  }

  @override
  Future<List<TotalDelPeriodo>> serieMensualDe(int anio) async {
    final List<String> estados = _estadosQueCuentan;
    final String huecos = _huecosPara(estados);
    final String desde = '$anio-01-01';
    final String hasta = '$anio-12-31';

    const String enElAnio =
        'd.tipo = ? AND d.dia_contable BETWEEN ? AND ? AND d.estado IN';
    final List<Object?> args = <Object?>[Factura.claveDeTipo, desde, hasta, ...estados];

    final List<Map<String, Object?>> ventas = await _db.rawQuery(
      'SELECT substr(d.dia_contable, 1, 7) AS mes, COUNT(*) AS facturas, '
      'SUM(d.total) AS vendido FROM documentos d '
      'WHERE $enElAnio ($huecos) GROUP BY mes',
      args,
    );

    final List<Map<String, Object?>> pagos = await _db.rawQuery(
      'SELECT substr(d.dia_contable, 1, 7) AS mes, SUM(p.monto) AS monto FROM pagos p '
      'JOIN documentos d ON d.id = p.documento_id '
      'WHERE $enElAnio ($huecos) GROUP BY mes',
      args,
    );

    final List<Map<String, Object?>> abonos = await _db.rawQuery(
      'SELECT substr(a.dia_contable, 1, 7) AS mes, SUM(a.monto) AS monto '
      'FROM $_abonosQueCuentan WHERE a.dia_contable BETWEEN ? AND ? GROUP BY mes',
      <Object?>[..._estadosDeCuentaQueCuentan, desde, hasta],
    );

    Map<String, int> porMes(List<Map<String, Object?>> filas, String columna) =>
        <String, int>{
          for (final Map<String, Object?> f in filas)
            f['mes']! as String: (f[columna] as int?) ?? 0,
        };

    final Map<String, int> facturas = porMes(ventas, 'facturas');
    final Map<String, int> vendido = porMes(ventas, 'vendido');
    final Map<String, int> dePagos = porMes(pagos, 'monto');
    final Map<String, int> deAbonos = porMes(abonos, 'monto');

    return <TotalDelPeriodo>[
      for (int mes = 1; mes <= 12; mes++)
        () {
          final String clave = '$anio-${mes.toString().padLeft(2, '0')}';
          final Periodo delMes = Periodo.mes(DiaContable.deTexto('$clave-01'));

          return TotalDelPeriodo(
            periodo: delMes,
            facturas: facturas[clave] ?? 0,
            vendido: Colones.de(vendido[clave] ?? 0),
            recibido: Colones.de((dePagos[clave] ?? 0) + (deAbonos[clave] ?? 0)),
          );
        }(),
    ];
  }

  @override
  Future<IngresosPorForma> ingresosPorFormaDe(Periodo periodo) async {
    final List<String> estados = _estadosQueCuentan;
    final String huecos = _huecosPara(estados);

    final List<Map<String, Object?>> dePagos = await _db.rawQuery(
      'SELECT p.forma AS forma, SUM(p.monto) AS monto FROM pagos p '
      'JOIN documentos d ON d.id = p.documento_id '
      'WHERE d.tipo = ? AND d.dia_contable BETWEEN ? AND ? AND d.estado IN ($huecos) '
      'GROUP BY p.forma',
      <Object?>[Factura.claveDeTipo, periodo.desde.texto, periodo.hasta.texto, ...estados],
    );

    final List<Map<String, Object?>> deAbonos = await _db.rawQuery(
      'SELECT a.forma AS forma, SUM(a.monto) AS monto FROM $_abonosQueCuentan '
      'WHERE a.dia_contable BETWEEN ? AND ? GROUP BY a.forma',
      <Object?>[..._estadosDeCuentaQueCuentan, periodo.desde.texto, periodo.hasta.texto],
    );

    final Map<FormaDePago, Colones> montos = <FormaDePago, Colones>{};
    for (final Map<String, Object?> fila in <Map<String, Object?>>[...dePagos, ...deAbonos]) {
      final FormaDePago forma = FormaDePago.desdeClave(fila['forma']! as String);
      final Colones monto = Colones.de((fila['monto'] as int?) ?? 0);
      montos[forma] = (montos[forma] ?? Colones.cero) + monto;
    }

    return IngresosPorForma(periodo: periodo, montos: montos);
  }

  @override
  Future<LoMasVendido> loMasVendidoDe(Periodo periodo) async {
    final List<String> estados = _estadosQueCuentan;
    final String huecos = _huecosPara(estados);

    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT l.tipo AS tipo, l.descripcion AS descripcion, SUM(l.cantidad) AS cantidad '
      'FROM lineas_documento l '
      'JOIN documentos d ON d.id = l.documento_id '
      'WHERE d.tipo = ? AND d.dia_contable BETWEEN ? AND ? AND d.estado IN ($huecos) '
      'AND l.tipo <> ? '
      'GROUP BY l.tipo, l.descripcion',
      <Object?>[
        Factura.claveDeTipo,
        periodo.desde.texto,
        periodo.hasta.texto,
        ...estados,
        LineaEnvio.claveDeTipo,
      ],
    );

    return LoMasVendido.de(
      periodo,
      filas
          .map((Map<String, Object?> f) => ArticuloVendido(
                descripcion: f['descripcion']! as String,
                tipo: TipoDeArticulo.desdeClave(f['tipo']! as String),
                cantidad: (f['cantidad'] as int?) ?? 0,
              ))
          .toList(),
    );
  }

  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) async {
    final (int desde, int hastaExclusivo) =
        MarcaDeTiempo.rangoLocalDe(periodo.desde, periodo.hasta);

    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT COUNT(*) AS entregadas, '
      'SUM(CASE WHEN estado = ? THEN 1 ELSE 0 END) AS convertidas '
      'FROM documentos '
      'WHERE tipo = ? AND fecha_hora >= ? AND fecha_hora < ?',
      <Object?>[
        EstadoDeCotizacion.convertida.clave,
        Cotizacion.claveDeTipo,
        desde,
        hastaExclusivo,
      ],
    );

    final Map<String, Object?> fila = filas.first;

    return TasaDeConversion(
      entregadas: fila['entregadas']! as int,
      convertidas: (fila['convertidas'] as int?) ?? 0,
    );
  }

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) async {
    final List<Map<String, Object?>> filas = await _db.rawQuery(
      'SELECT d.id, d.serie, d.numero, d.fecha_hora, d.dia_contable, d.estado, d.total, '
      'c.nombre AS cliente '
      'FROM documentos d '
      'LEFT JOIN clientes c ON c.id = d.cliente_id '
      'WHERE d.tipo = ? AND d.dia_contable BETWEEN ? AND ? '
      'ORDER BY d.dia_contable DESC, d.numero DESC',
      <Object?>[Factura.claveDeTipo, periodo.desde.texto, periodo.hasta.texto],
    );

    return filas.map(resumenDeFacturaDesde).toList();
  }

  Pago _pagoDesde(Map<String, Object?> fila) {
    final String id = fila['id']! as String;
    final Colones monto = Colones.de(fila['monto']! as int);
    final DateTime fechaHora = MarcaDeTiempo.aFechaObligatoria(fila['fecha_hora']!);

    switch (FormaDePago.desdeClave(fila['forma']! as String)) {
      case FormaDePago.efectivo:
        return PagoEfectivo(
          id: id,
          monto: monto,
          fechaHora: fechaHora,
          efectivoEntregado: Colones.de(fila['efectivo_entregado']! as int),
        );
      case FormaDePago.sinpe:
        return PagoElectronico(
          id: id,
          monto: monto,
          fechaHora: fechaHora,
          canal: CanalElectronico.sinpe,
          referencia: fila['referencia'] as String?,
        );
      case FormaDePago.transferencia:
        return PagoElectronico(
          id: id,
          monto: monto,
          fechaHora: fechaHora,
          canal: CanalElectronico.transferencia,
          referencia: fila['referencia'] as String?,
        );
    }
  }

  Factura _facturaDesde(
    Map<String, Object?> fila,
    List<Map<String, Object?>> filasDeLineas,
    List<Map<String, Object?>> filasDePagos,
  ) =>
      Factura(
        id: fila['id']! as String,
        numero: NumeroDeDocumento(
          serie: SerieDeNumeracion.desdeClave(fila['serie']! as String),
          valor: fila['numero']! as int,
        ),
        fechaHora: MarcaDeTiempo.aFechaObligatoria(fila['fecha_hora']!),
        diaContable: DiaContable.deTexto(fila['dia_contable']! as String),
        clienteId: fila['cliente_id'] as String?,
        usuarioId: fila['usuario_id']! as String,
        dispositivoId: fila['dispositivo_id']! as String,
        lineas: filasDeLineas.map(lineaDesde).toList(),
        descuentoTotal: Descuento.desdeClave(
          fila['tipo_desc_total']! as String,
          fila['valor_desc_total']! as int,
        ),
        estado: EstadoDeFactura.desdeClave(fila['estado']! as String),
        pagos: filasDePagos.map(_pagoDesde).toList(),
        cotizacionOrigenId: fila['cotizacion_origen_id'] as String?,
        anulacion: _anulacionDesde(fila),
        corregidaEn: MarcaDeTiempo.aFecha(fila['corregida_en'] as int?),
      );

  /// La anulación que trajo el `LEFT JOIN` de [cabeceraConAnulacion], o `null` si no la hay.
  Anulacion? _anulacionDesde(Map<String, Object?> fila) {
    final String? id = fila['anulacion_id'] as String?;
    if (id == null) {
      return null;
    }
    final int? monto = fila['anulacion_monto_por_devolver'] as int?;
    return Anulacion(
      id: id,
      facturaId: fila['id']! as String,
      usuarioId: fila['anulacion_usuario_id']! as String,
      motivo: MotivoDeAnulacion.rehidratado(fila['anulacion_motivo']! as String),
      fechaHora: MarcaDeTiempo.aFechaObligatoria(fila['anulacion_fecha_hora']!),
      montoPorDevolver: monto == null ? null : Colones.de(monto),
    );
  }
}
