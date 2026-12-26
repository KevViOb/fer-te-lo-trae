/// Un equipo entero sobre SQLite, que trabaja con los casos de uso de verdad, y cómo se sincronizan
/// dos.
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/comprobante/emisor_interno.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/almacen_de_sincronizacion_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_clientes_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_cuentas_por_cobrar_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_de_correcciones_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_dispositivo_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/secuencia_de_clientes_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/secuencia_de_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/anular_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/convertir_cotizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/corregir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/editar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_cotizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_abono.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_dispositivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_identificadores.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/correccion.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/confirmacion_de_devolucion.dart';
import 'package:fertelotrae/nucleo/dominio/credito/confirmacion_de_fiado.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/confirmacion_de_descuentos.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/version_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_envio.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/pago/cambios_del_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/conjunto_de_registros.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/huella.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/plan_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/validar_recibido.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';
import '../dominio/sincronizacion/registros_de_prueba.dart' show comoLlega, resumen;

const LectorDeRegistros lector = LectorDeRegistros(MarcaDeTiempo.aFechaObligatoria);

final PersonaDelNegocio _rafael = PersonaDelNegocio.propietario;

class _IdsDe implements GeneradorIdentificadores {
  _IdsDe(this._equipo);

  final String _equipo;
  int _cuantos = 0;

  @override
  String nuevo() => '$_equipo-${_cuantos++}';
}

class _SinPapel implements GeneradorPDF {
  const _SinPapel();

  @override
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) async => Uint8List(0);
}

class EquipoSqlite {
  EquipoSqlite._(this.db, this.ids);

  /// [nombre] arma los identificadores.
  static Future<EquipoSqlite> nuevo(
    EquipoDelNegocio cual, {
    String? nombre,
    String ruta = inMemoryDatabasePath,
    DatabaseFactory? fabrica,
  }) async {
    final EquipoSqlite equipo = EquipoSqlite._(
      await abrir(ruta, fabrica: fabrica),
      _IdsDe(nombre ?? cual.name),
    );
    await RegistrarDispositivo(
      repositorio: RepositorioDispositivoSqlite(equipo.db),
      secuencias: SecuenciaDeDocumentosSqlite(equipo.db),
      secuenciaDeClientes: const SecuenciaDeClientesSqlite(),
      ejecutor: equipo._ejecutor,
      bitacora: BitacoraSqlite(equipo.db),
      reloj: equipo.reloj,
      identificadores: equipo.ids,
    ).ejecutar(cual);
    addTearDown(equipo.db.close);
    return equipo;
  }

  /// Uno que ya venía andando, con lo que haya en [ruta].
  static Future<EquipoSqlite> deAntes(String ruta, {String nombre = 'deAntes'}) async {
    final EquipoSqlite equipo = EquipoSqlite._(await abrir(ruta), _IdsDe(nombre));
    addTearDown(equipo.db.close);
    return equipo;
  }

  /// Una prueba de pantalla pasa la fábrica sin hilo aparte, que contesta dentro de su reloj.
  static Future<Database> abrir(String ruta,
          {int version = Esquema.version, DatabaseFactory? fabrica}) =>
      (fabrica ?? databaseFactoryFfi).openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
          singleInstance: false,
        ),
      );

  final Database db;
  final GeneradorIdentificadores ids;

  /// En hora local, como la del equipo.
  final RelojFijo reloj = RelojFijo(DateTime(2026, 12, 1, 10));

  late final AlmacenDeSincronizacionSqlite almacen =
      AlmacenDeSincronizacionSqlite(db, identificadores: ids);
  late final RepositorioDocumentosSqlite documentos = RepositorioDocumentosSqlite(db);
  late final RepositorioCuentasPorCobrarSqlite cuentas = RepositorioCuentasPorCobrarSqlite(db);
  late final RepositorioClientesSqlite clientes = RepositorioClientesSqlite(db);
  late final EjecutorDeTransacciones _ejecutor =
      EjecutorDeTransacciones(MotorTransaccionalSqlite(db));

  void pasan(Duration cuanto) => reloj.ahora = reloj.ahora.add(cuanto);

  Future<Permiso> _permiso(Accion accion) => ControlDeAcceso(
        repositorioUsuarios: RepositorioUsuariosEnMemoria(),
        segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
        bitacora: BitacoraSqlite(db),
        reloj: reloj,
        identificadores: ids,
        autenticacion: Autenticacion(DerivadorFalso()),
      ).autorizar(Sesion(idUsuario: _rafael.id, nombre: 'Rafael', rol: _rafael.rol), accion);

  Future<PermisoSimple> _simple(Accion accion) async => await _permiso(accion) as PermisoSimple;
  Future<PermisoSensible> _sensible(Accion accion) async =>
      await _permiso(accion) as PermisoSensible;

  Future<Cliente> registrarCliente(String nombre, {String? whatsapp, String? correo}) async =>
      RegistrarCliente(
        repositorio: clientes,
        secuencia: const SecuenciaDeClientesSqlite(),
        ejecutor: _ejecutor,
        reloj: reloj,
        identificadores: ids,
      ).ejecutar(
        await _simple(Accion.administrarClientes),
        _rafael.id,
        DatosDeCliente(nombre: nombre, whatsapp: whatsapp, correo: correo),
      );

  Future<void> editarCliente(String id, String nombre, {String? whatsapp}) async => EditarCliente(
        repositorio: clientes,
        bitacora: BitacoraSqlite(db),
        ejecutor: _ejecutor,
        reloj: reloj,
        identificadores: ids,
      ).ejecutar(
        await _simple(Accion.administrarClientes),
        _rafael.id,
        (await clientes.porId(id))!,
        DatosDeCliente(nombre: nombre, whatsapp: whatsapp),
      );

  LineaProducto producto(int precio, {String descripcion = 'Tenis', int cantidad = 1}) =>
      LineaProducto(
        id: ids.nuevo(),
        orden: 1,
        descripcion: descripcion,
        cantidad: cantidad,
        precioUnitario: Colones.de(precio),
        descuento: const SinDescuento(),
        talla: '38',
      );

  LineaServicio servicio(int precio) => LineaServicio(
        id: ids.nuevo(),
        orden: 1,
        descripcion: 'Arreglo de ruedo',
        cantidad: 1,
        precioUnitario: Colones.de(precio),
        descuento: DescuentoMonto(100),
      );

  LineaEnvio envio(int monto) => LineaEnvio(
        id: ids.nuevo(),
        orden: 1,
        monto: Colones.de(monto),
        descuento: const SinDescuento(),
      );

  Pago pago(int monto, {FormaDePago forma = FormaDePago.efectivo}) => switch (forma) {
        FormaDePago.efectivo => PagoEfectivo(
            id: ids.nuevo(),
            monto: Colones.de(monto),
            fechaHora: reloj.ahora,
            efectivoEntregado: Colones.de(monto + 500),
          ),
        FormaDePago.sinpe || FormaDePago.transferencia => PagoElectronico(
            id: ids.nuevo(),
            monto: Colones.de(monto),
            fechaHora: reloj.ahora,
            canal: forma == FormaDePago.sinpe
                ? CanalElectronico.sinpe
                : CanalElectronico.transferencia,
            referencia: '12345',
          ),
      };

  /// Cobra [pagado] en [forma], y el resto queda fiado.
  void _cobrar(BorradorDeFactura borrador, int? pagado, FormaDePago forma) {
    final int entra = pagado ?? borrador.total.monto;
    if (entra > 0) {
      borrador.agregarPago(pago(entra, forma: forma));
    }
    borrador.marcarFiada(fiada: entra < borrador.total.monto);
  }

  /// Sin [pagado], de contado.
  Future<Factura> emitir({
    List<LineaDocumento>? lineas,
    List<Pago>? pagos,
    int precio = 10000,
    int? pagado,
    String? cliente,
    FormaDePago forma = FormaDePago.efectivo,
    Descuento descuento = const SinDescuento(),
  }) async {
    final BorradorDeFactura borrador = BorradorDeFactura()..clienteId = cliente;
    (lineas ?? <LineaDocumento>[producto(precio)]).forEach(borrador.agregar);
    borrador.descuentoTotal = descuento;
    if (pagos == null) {
      _cobrar(borrador, pagado, forma);
    } else {
      pagos.forEach(borrador.agregarPago);
    }
    return _emitir(borrador);
  }

  Future<Factura> _emitir(BorradorDeFactura borrador, {Cotizacion? origen}) async {
    final String? cliente = borrador.clienteId;
    return (await EmitirFactura(
      documentos: documentos,
      cuentas: cuentas,
      secuencias: SecuenciaDeDocumentosSqlite(db),
      ejecutor: _ejecutor,
      pdf: const _SinPapel(),
      clientes: clientes,
      emisor: const EmisorInterno(),
      reloj: reloj,
      identificadores: ids,
    ).ejecutar(
      permiso: await _simple(Accion.emitirFacturaYCotizacion),
      idUsuario: _rafael.id,
      dispositivoId: 'equipo',
      borrador: borrador,
      confirmacion: ConfirmacionDeDescuentos(borrador.descuentosExcesivos),
      origen: origen,
      permisoDeFiado: await _simple(Accion.registrarVentaFiada),
      confirmacionDeFiado:
          cliente == null ? null : ConfirmacionDeFiado(await cuentas.saldoDe(cliente)),
    ))
        .documento as Factura;
  }

  Future<Cotizacion> cotizar({int precio = 10000, String? cliente}) async {
    final BorradorDeCotizacion borrador =
        BorradorDeCotizacion(venceEl: Vencimiento.porOmision(reloj.ahora))..clienteId = cliente;
    <LineaDocumento>[producto(precio), envio(1500)].forEach(borrador.agregar);
    return (await EmitirCotizacion(
      documentos: documentos,
      secuencias: SecuenciaDeDocumentosSqlite(db),
      ejecutor: _ejecutor,
      pdf: const _SinPapel(),
      clientes: clientes,
      reloj: reloj,
      identificadores: ids,
    ).ejecutar(
      permiso: await _simple(Accion.emitirFacturaYCotizacion),
      idUsuario: _rafael.id,
      dispositivoId: 'equipo',
      borrador: borrador,
    ))
        .documento as Cotizacion;
  }

  Future<Factura> convertir(String cotizacionId) async {
    final ConversionPreparada lista = await ConvertirCotizacion(
      documentos: documentos,
      clientes: clientes,
      reloj: reloj,
      identificadores: ids,
    ).preparar(
      permiso: await _simple(Accion.emitirFacturaYCotizacion),
      idUsuario: _rafael.id,
      idCotizacion: cotizacionId,
      confirmoVencimiento: true,
    );
    _cobrar(lista.borrador, null, FormaDePago.sinpe);
    return _emitir(lista.borrador, origen: lista.cotizacion);
  }

  Future<void> abonar(String facturaId, int monto, {FormaDePago forma = FormaDePago.sinpe}) async =>
      RegistrarAbono(
        cuentas: cuentas,
        documentos: documentos,
        ejecutor: _ejecutor,
        reloj: reloj,
      ).ejecutar(
        permiso: await _simple(Accion.registrarAbonos),
        idUsuario: _rafael.id,
        facturaId: facturaId,
        clienteId: (await cuentas.cuentaDeFactura(facturaId))!.clienteId,
        saldoALaVista: (await cuentas.cuentaDeFactura(facturaId))!.saldo,
        abonoId: ids.nuevo(),
        forma: forma,
        monto: Colones.de(monto),
      );

  /// La deja en [precio], con [pagado] cobrado y el resto fiado.
  Future<void> corregir(
    String facturaId, {
    int precio = 10000,
    int? pagado,
    String? cliente,
    FormaDePago forma = FormaDePago.sinpe,
  }) async {
    final Factura actual = (await documentos.porId(facturaId))!;
    final CuentaPorCobrar? cuenta = await cuentas.cuentaDeFactura(facturaId);
    final BorradorDeFactura borrador = BorradorDeFactura()
      ..clienteId = cliente
      ..agregar(producto(precio, descripcion: 'Bolso'));
    _cobrar(borrador, pagado, forma);
    final Colones debe = cliente == null ? Colones.cero : await cuentas.saldoDe(cliente);
    final Colones propio =
        cuenta != null && cuenta.clienteId == cliente ? cuenta.saldo : Colones.cero;
    await CorregirFactura(
      documentos: documentos,
      cuentas: cuentas,
      correcciones: const RepositorioDeCorreccionesSqlite(),
      clientes: clientes,
      bitacora: BitacoraSqlite(db),
      ejecutor: _ejecutor,
      reloj: reloj,
      identificadores: ids,
    ).ejecutar(
      permiso: await _sensible(Accion.editarFacturaEmitida),
      idUsuario: _rafael.id,
      facturaId: facturaId,
      version: VersionDeFactura.de(actual, cuenta),
      borrador: borrador,
      motivo: 'Se escribió mal',
      confirmacion: ConfirmacionDeCorreccion(
        totalAnterior: actual.total,
        totalNuevo: borrador.total,
        cobro: cambiosDelCobro(
          pagosAntes: actual.pagos,
          fiadoAntes: cuenta?.montoOriginal ?? Colones.cero,
          pagosDespues: borrador.pagos,
          fiadoDespues: borrador.montoFiado,
        ),
        cliente: cambioDeCliente(actual.clienteId, cliente),
      ),
      permisoDeFiado: await _simple(Accion.registrarVentaFiada),
      confirmacionDeFiado: ConfirmacionDeFiado(debe - propio),
    );
  }

  Future<void> anular(String facturaId) async {
    final CuentaPorCobrar? cuenta = await cuentas.cuentaDeFactura(facturaId);
    await AnularFactura(
      documentos: documentos,
      cuentas: cuentas,
      bitacora: BitacoraSqlite(db),
      ejecutor: _ejecutor,
      reloj: reloj,
      identificadores: ids,
    ).ejecutar(
      permiso: await _sensible(Accion.anularFactura),
      idUsuario: _rafael.id,
      facturaId: facturaId,
      motivo: 'El cliente la devolvió',
      devolucion: cuenta == null ? null : ConfirmacionDeDevolucion(cuenta.abonado),
    );
  }

  /// Un asiento de los que deja sincronizar, que no viaja.
  AsientoBitacora asientoPropio() => AsientoBitacora(
        id: ids.nuevo(),
        momento: reloj.ahora,
        tipo: AsientoDeSincronizacion.equiposConectados,
        detalle: 'Datos sincronizados',
        idAutor: _rafael.id,
      );

  Future<int> ultimo(String serie) async => (await db.query(
        'secuencias',
        where: 'serie = ?',
        whereArgs: <Object?>[serie],
      ))
          .single['ultimo_asignado']! as int;

  /// Toda la base, para ver que nada cambió.
  Future<Map<String, List<Map<String, Object?>>>> todo() async =>
      <String, List<Map<String, Object?>>>{
        for (final String tabla in <String>[
          'clientes',
          'documentos',
          'lineas_documento',
          'pagos',
          'cuentas_por_cobrar',
          'abonos',
          'anulaciones',
          'bitacora',
        ])
          tabla: await db.query(tabla, orderBy: 'id'),
        'secuencias': await db.query('secuencias', orderBy: 'serie'),
      };
}

/// Lo que [aca] haría con lo que [alla] le manda, pasando por el lector.
PlanDeFusion planDe(ConjuntoDeRegistros aca, ConjuntoDeRegistros alla) {
  final Indice mio = aca.indice(resumen);
  return PlanDeFusion.entre(
    propio: aca,
    indicePropio: mio,
    recibido: ConjuntoDeRegistros.de(<Registro>[
      for (final MapEntry<ClaveDeRegistro, String> uno in alla.indice(resumen).entries)
        if (mio[uno.key] != uno.value) lector.leer(comoLlega(alla.buscar(uno.key)!.aMapa())),
    ]),
    resumen: resumen,
  );
}

String huellaDeTodo(ConjuntoDeRegistros conjunto) =>
    huellaDelConjunto(conjunto.indice(resumen), resumen);

/// Los dos planes, ya guardados.
Future<(PlanDeFusion, PlanDeFusion)> sincronizar(EquipoSqlite uno, EquipoSqlite otro) async {
  final ConjuntoDeRegistros deUno = await uno.almacen.foto();
  final ConjuntoDeRegistros deOtro = await otro.almacen.foto();
  final PlanDeFusion planDeUno = planDe(deUno, deOtro);
  final PlanDeFusion planDeOtro = planDe(deOtro, deUno);
  expect(planDeUno.huellaFinal, planDeOtro.huellaFinal);
  expect(planDeUno.numerosRepetidos, isEmpty);
  await uno.almacen.incorporar(planDeUno, asientos: <AsientoBitacora>[uno.asientoPropio()]);
  await otro.almacen.incorporar(planDeOtro, asientos: <AsientoBitacora>[otro.asientoPropio()]);

  expect(huellaDeTodo(await uno.almacen.foto()), planDeUno.huellaFinal);
  expect(huellaDeTodo(await otro.almacen.foto()), planDeUno.huellaFinal);
  return (planDeUno, planDeOtro);
}
