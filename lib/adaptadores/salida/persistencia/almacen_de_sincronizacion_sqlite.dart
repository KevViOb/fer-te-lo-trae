import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/almacen_de_sincronizacion.dart';
import '../../../nucleo/aplicacion/puertos/salida/generador_identificadores.dart';
import '../../../nucleo/dominio/auditoria/anulacion.dart';
import '../../../nucleo/dominio/auditoria/asiento_bitacora.dart';
import '../../../nucleo/dominio/credito/abono.dart';
import '../../../nucleo/dominio/credito/estado_de_cuenta.dart';
import '../../../nucleo/dominio/documento/cotizacion.dart';
import '../../../nucleo/dominio/documento/factura.dart';
import '../../../nucleo/dominio/documento/vencimiento.dart';
import '../../../nucleo/dominio/numeracion/numero_de_documento.dart';
import '../../../nucleo/dominio/numeracion/serie_de_numeracion.dart';
import '../../../nucleo/dominio/sincronizacion/conjunto_de_registros.dart';
import '../../../nucleo/dominio/sincronizacion/plan_de_fusion.dart';
import '../../../nucleo/dominio/sincronizacion/registro.dart';
import '../../../nucleo/dominio/sincronizacion/registro_de_asiento.dart';
import '../../../nucleo/dominio/sincronizacion/registro_de_cliente.dart';
import '../../../nucleo/dominio/sincronizacion/registro_de_cobro.dart';
import '../../../nucleo/dominio/sincronizacion/registro_de_cotizacion.dart';
import '../../../nucleo/dominio/sincronizacion/registro_de_venta.dart';
import '../../../nucleo/dominio/sincronizacion/validar_recibido.dart';
import 'bitacora_sqlite.dart';
import 'filas_de_documento.dart';
import 'lectura_de_registros.dart';
import 'marca_de_tiempo.dart';
import 'versiones_previas.dart';

/// Lo que se manda y lo que se recibe al sincronizar, sobre la base embebida.
class AlmacenDeSincronizacionSqlite implements AlmacenDeSincronizacion {
  const AlmacenDeSincronizacionSqlite(
    this._db, {
    required GeneradorIdentificadores identificadores,
  }) : _identificadores = identificadores;

  final Database _db;

  /// Para las cuentas por cobrar, que no viajan.
  final GeneradorIdentificadores _identificadores;

  @override
  Future<ConjuntoDeRegistros> foto() => _db.transaction((Transaction txn) async {
        final LecturaDeRegistros lectura = LecturaDeRegistros(txn);
        return ConjuntoDeRegistros(
          clientes: await lectura.clientes(),
          cotizaciones: await lectura.cotizaciones(),
          ventas: await lectura.ventas(),
          asientos: await lectura.asientos(),
        );
      });

  @override
  Future<bool> conoce(String idDelEquipo) async => (await _db.query('equipos_conocidos',
          columns: <String>['id'], where: 'id = ?', whereArgs: <Object?>[idDelEquipo]))
      .isNotEmpty;

  @override
  Future<void> incorporar(PlanDeFusion plan,
          {required List<AsientoBitacora> asientos, String? recordar}) =>
      _db.transaction((Transaction txn) async {
        await _exigirLoLeido(txn, plan);
        for (final Cambio<RegistroDeCliente> cambio in plan.clientes) {
          await _guardarCliente(txn, cambio);
        }
        for (final Cambio<RegistroDeCotizacion> cambio in plan.cotizaciones) {
          await _guardarCotizacion(txn, cambio);
        }
        for (final Cambio<RegistroDeVenta> cambio in plan.ventas) {
          await _guardarVenta(txn, cambio);
        }
        for (final Cambio<RegistroDeAsiento> cambio in plan.asientos) {
          await BitacoraSqlite.insertar(txn, _asientoDe(cambio.despues));
        }
        for (final AsientoBitacora asiento in asientos) {
          await BitacoraSqlite.insertarPropio(txn, asiento);
        }
        if (recordar != null) {
          await txn.insert('equipos_conocidos', <String, Object?>{'id': recordar},
              conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      });

  /// Lanza [LoPropioCambio] si la base ya no es la que se miró para armar [plan].
  static Future<void> _exigirLoLeido(Transaction txn, PlanDeFusion plan) async {
    final LecturaDeRegistros lectura = LecturaDeRegistros(txn);
    await _exigirIguales(plan.clientes, lectura.clientes);
    await _exigirIguales(plan.cotizaciones, lectura.cotizaciones);
    await _exigirIguales(plan.ventas, lectura.ventas);
    await _exigirIguales(plan.asientos, lectura.asientos);

    await _exigirLibres(txn, 'SELECT id FROM clientes WHERE codigo', <int>[
      for (final Cambio<RegistroDeCliente> uno in plan.clientes)
        if (uno.esNuevo) uno.despues.codigo,
    ]);
    await _exigirLibres(txn, _deLaSerie(SerieDeNumeracion.cotizaciones), <int>[
      for (final Cambio<RegistroDeCotizacion> una in plan.cotizaciones)
        if (una.esNuevo) una.despues.numero,
    ]);
    await _exigirLibres(txn, _deLaSerie(SerieDeNumeracion.facturas), <int>[
      for (final Cambio<RegistroDeVenta> una in plan.ventas)
        if (una.esNuevo) una.despues.numero,
    ]);
  }

  static Future<void> _exigirIguales<T extends Registro>(
    List<Cambio<T>> cambios,
    Future<Map<String, T>> Function([Iterable<String>? ids]) leer,
  ) async {
    for (final List<Cambio<T>> tanda in LecturaDeRegistros.tandas(cambios)) {
      final Map<String, T> guardados =
          await leer(tanda.map((Cambio<T> cambio) => cambio.despues.id));
      if (tanda.any((Cambio<T> cambio) => guardados[cambio.despues.id] != cambio.antes)) {
        throw const LoPropioCambio();
      }
    }
  }

  static String _deLaSerie(SerieDeNumeracion serie) =>
      "SELECT id FROM documentos WHERE serie = '${serie.clave}' AND numero";

  static Future<void> _exigirLibres(Transaction txn, String consulta, List<int> numeros) async {
    for (final List<int> tanda in LecturaDeRegistros.tandas(numeros)) {
      if ((await txn.rawQuery('$consulta IN (${LecturaDeRegistros.huecos(tanda.length)})', tanda))
          .isNotEmpty) {
        throw const LoPropioCambio();
      }
    }
  }

  static Future<void> _guardarCliente(Transaction txn, Cambio<RegistroDeCliente> cambio) async {
    final RegistroDeCliente cliente = cambio.despues;
    final Map<String, Object?> datos = <String, Object?>{
      'nombre': cliente.nombre,
      'whatsapp': cliente.whatsapp,
      'correo': cliente.correo,
      'modificado_en': cliente.modificadoEn,
      'versiones_previas': _previasDe(cliente),
    };
    if (cambio.esNuevo) {
      await txn.insert('clientes', <String, Object?>{
        ...datos,
        'id': cliente.id,
        'codigo': cliente.codigo,
        'creado_en': cliente.creadoEn,
      });
    } else {
      await txn.update('clientes', datos, where: 'id = ?', whereArgs: <Object?>[cliente.id]);
    }
  }

  static Future<void> _guardarCotizacion(
    Transaction txn,
    Cambio<RegistroDeCotizacion> cambio,
  ) async {
    final RegistroDeCotizacion una = cambio.despues;
    if (!cambio.esNuevo) {
      await txn.update(
        'documentos',
        <String, Object?>{'estado': una.estado.clave},
        where: 'id = ?',
        whereArgs: <Object?>[una.id],
      );
      return;
    }
    await insertarDocumento(
      txn,
      Cotizacion(
        id: una.id,
        numero: NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: una.numero),
        fechaHora: MarcaDeTiempo.aFechaObligatoria(una.fechaHora),
        clienteId: una.clienteId,
        usuarioId: una.usuarioId,
        dispositivoId: una.dispositivoId,
        lineas: una.lineas,
        descuentoTotal: una.descuentoTotal,
        venceEl: Vencimiento.leido(MarcaDeTiempo.aFechaObligatoria(una.venceEl)),
        estado: una.estado,
      ),
    );
  }

  Future<void> _guardarVenta(Transaction txn, Cambio<RegistroDeVenta> cambio) async {
    final RegistroDeVenta venta = cambio.despues;
    final Factura factura = facturaDe(venta, MarcaDeTiempo.aFechaObligatoria);
    if (cambio.esNuevo) {
      await insertarDocumento(txn, factura, versionesPrevias: _previasDe(venta));
    } else {
      await txn.update(
        'documentos',
        <String, Object?>{
          ...contenidoDeDocumento(factura),
          'estado': factura.estado.clave,
          'corregida_en': venta.version.corregidaEn,
          'versiones_previas': _previasDe(venta),
        },
        where: 'id = ?',
        whereArgs: <Object?>[venta.id],
      );
      await reemplazarLineasYPagos(txn, factura);
    }
    if (factura.anulacion case final Anulacion anulacion?) {
      await txn.insert(
        'anulaciones',
        filaDeAnulacion(anulacion),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await _guardarCuenta(txn, cambio);
  }

  /// La cuenta por cobrar y los abonos que falten.
  Future<void> _guardarCuenta(Transaction txn, Cambio<RegistroDeVenta> cambio) async {
    final RegistroDeVenta venta = cambio.despues;
    final String? guardada = cambio.esNuevo ? null : await _cuentaDe(txn, venta.id);
    if (guardada == null && !venta.tieneCuenta) {
      return;
    }
    final String id = guardada ?? _identificadores.nuevo();
    final Map<String, Object?> cuenta = <String, Object?>{
      'cliente_id': ?venta.clienteDeLaCuenta,
      'monto_original': venta.version.fiado.monto,
      'saldo': venta.saldo.monto,
      'cobrado_de_mas': venta.cobradoDeMas.monto,
      'estado': (venta.estadoDeLaCuenta ?? _enCero(venta)).clave,
    };
    if (guardada == null) {
      await txn.insert(
        'cuentas_por_cobrar',
        <String, Object?>{...cuenta, 'id': id, 'documento_id': venta.id},
      );
    } else {
      await txn.update('cuentas_por_cobrar', cuenta, where: 'id = ?', whereArgs: <Object?>[id]);
    }
    final Set<String> estaban = <String>{
      for (final RegistroDeAbono abono in cambio.antes?.abonos ?? const <RegistroDeAbono>[]) abono.id,
    };
    for (final RegistroDeAbono abono in venta.abonos) {
      if (!estaban.contains(abono.id)) {
        await txn.insert(
          'abonos',
          filaDeAbono(
            Abono.rehidratado(
              pago: abono.cobro.aPago(MarcaDeTiempo.aFechaObligatoria(abono.cobro.fechaHora)),
              cuentaId: id,
              diaContable: abono.diaContable,
              usuarioId: abono.usuarioId,
            ),
            clienteId: abono.clienteId,
          ),
        );
      }
    }
  }

  static Future<String?> _cuentaDe(Transaction txn, String ventaId) async =>
      (await txn.query(
        'cuentas_por_cobrar',
        columns: <String>['id'],
        where: 'documento_id = ?',
        whereArgs: <Object?>[ventaId],
      ))
          .firstOrNull?['id'] as String?;

  /// La venta pasó a contado y nadie había abonado.
  static EstadoDeCuenta _enCero(RegistroDeVenta venta) =>
      venta.version.estaAnulada ? EstadoDeCuenta.anulada : EstadoDeCuenta.saldada;

  static AsientoBitacora _asientoDe(RegistroDeAsiento asiento) => AsientoBitacora(
        id: asiento.id,
        momento: MarcaDeTiempo.aFechaObligatoria(asiento.momento),
        tipo: asiento.tipoDeAsiento,
        detalle: asiento.detalle,
        idAutor: asiento.idAutor,
        valorAnterior: asiento.valorAnterior,
        valorNuevo: asiento.valorNuevo,
        equipo: asiento.equipo,
      );

  static String? _previasDe(RegistroConVersiones registro) =>
      VersionesPrevias.escribir(registro.versionesPrevias.map(MarcaDeTiempo.aFechaObligatoria));
}
