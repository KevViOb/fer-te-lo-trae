import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/adaptadores/salida/comprobante/emisor_interno.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_dispositivo_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_cuentas_por_cobrar_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/secuencia_de_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/documento_emitido.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/fallos_de_emision.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_clientes_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/producir_papel.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/confirmacion_de_descuentos.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento_excesivo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/desglose_impreso.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/suma_de_pagos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_envio.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/credito/confirmacion_de_fiado.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/dispositivo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';

/// Las 15:00 y no las 22:30.
final DateTime _ahora = DateTime.utc(2026, 8, 24, 15, 30);

Future<Database> _abrir() => databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: Esquema.version,
        onCreate: Esquema.crear,
        onUpgrade: Esquema.migrar,
      ),
    );

class _PdfNulo implements GeneradorPDF {
  int veces = 0;

  @override
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) async {
    veces++;
    return Uint8List.fromList(<int>[37, 80, 68, 70]);
  }
}

/// Falla al guardar, para comprobar que la transacción se deshace de verdad sobre el archivo.
class _RepositorioQueFalla implements RepositorioDocumentos {
  @override
  Future<IngresosPorForma> ingresosPorFormaDe(Periodo periodo) =>
      throw UnimplementedError('este doble no desglosa los ingresos por forma de pago');

  @override
  Future<LoMasVendido> loMasVendidoDe(Periodo periodo) =>
      throw UnimplementedError('este doble no arma el reporte de lo mas vendido');

  @override
  Future<TotalDelPeriodo> totalDe(Periodo periodo) =>
      throw UnimplementedError('este doble no calcula el total de un periodo');

  @override
  Future<List<TotalDelPeriodo>> serieMensualDe(int anio) =>
      throw UnimplementedError('este doble no calcula la serie mensual');

  @override
  Future<CierreCaja> cierreDe(DiaContable dia) =>
      throw UnimplementedError('este doble no calcula el cierre del dia');

  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca facturas como pagadas');

  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula facturas');

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista facturas');

  _RepositorioQueFalla(this._real);

  final RepositorioDocumentos _real;

  @override
  Future<void> guardar(Documento factura, UnidadDeTrabajo uow) async {
    await _real.guardar(factura, uow);
    throw StateError('falla despues de escribir');
  }

  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');

  @override
  Future<Cotizacion?> cotizacionPorId(String id) =>
      throw UnimplementedError('este doble no lee cotizaciones');

  @override
  Future<Factura?> porId(String id) => _real.porId(id);

  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) =>
      throw UnimplementedError('este doble no busca la factura de una cotizacion');

  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) =>
      throw UnimplementedError('este doble no cuenta conversiones');

  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca cotizaciones convertidas');
}

/// Cada borrador estrena identificadores de línea.
int _serieDeLineas = 0;

BorradorDeFactura _borrador({String? clienteId}) {
  final int n = ++_serieDeLineas;
  return BorradorDeFactura()
  ..clienteId = clienteId
  ..agregar(
    LineaProducto(
      id: 'l-$n-1',
      orden: 0,
      descripcion: 'Tenis',
      cantidad: 1,
      precioUnitario: Colones.de(30000),
      descuento: const SinDescuento(),
      talla: '42',
      marca: 'adidas',
    ),
  )
  ..agregar(
    LineaProducto(
      id: 'l-$n-2',
      orden: 0,
      descripcion: 'Sudadera',
      cantidad: 1,
      precioUnitario: Colones.de(23000),
      descuento: const SinDescuento(),
    ),
  )
  ..agregar(
    LineaServicio(
      id: 'l-$n-3',
      orden: 0,
      descripcion: 'Arreglo de ruedo',
      cantidad: 1,
      precioUnitario: Colones.de(10000),
      descuento: const SinDescuento(),
      ),
    );
}

LineaEnvio _lineaDeEnvio(int monto) => LineaEnvio(
      id: 'l-envio-${++_serieDeLineas}',
      orden: 0,
      monto: Colones.de(monto),
      descuento: const SinDescuento(),
    );

BorradorDeFactura _cobrado(BorradorDeFactura borrador) {
  if (borrador.total == Colones.cero) {
    return borrador;
  }
  return borrador..agregarPago(_sinpe(borrador.total.monto));
}

PagoElectronico _sinpe(int monto) => PagoElectronico(
      id: 'p-${++_serieDeLineas}',
      monto: Colones.de(monto),
      fechaHora: _ahora,
      canal: CanalElectronico.sinpe,
    );

PagoEfectivo _enEfectivo({required int monto, required int entregado}) => PagoEfectivo(
      id: 'p-${++_serieDeLineas}',
      monto: Colones.de(monto),
      fechaHora: _ahora,
      efectivoEntregado: Colones.de(entregado),
    );

/// Un borrador con precios que no son múltiplos de cien, para que el porcentaje produzca fracción.
BorradorDeFactura _borradorConFracciones() {
  final int n = ++_serieDeLineas;
  return BorradorDeFactura()
    ..agregar(
      LineaProducto(
        id: 'f-$n-1',
        orden: 0,
        descripcion: 'Gorra',
        cantidad: 1,
        precioUnitario: Colones.de(333),
        descuento: const SinDescuento(),
      ),
    )
    ..agregar(
      LineaProducto(
        id: 'f-$n-2',
        orden: 0,
        descripcion: 'Medias',
        cantidad: 1,
        precioUnitario: Colones.de(777),
        descuento: const SinDescuento(),
      ),
    );
}

void main() {
  setUpAll(sqfliteFfiInit);

  late Database db;
  late RepositorioDocumentosSqlite documentos;
  late SecuenciaDeDocumentosSqlite secuencias;
  late EjecutorDeTransacciones ejecutor;
  late _PdfNulo pdf;

  late GeneradorEnSecuencia identificadores;

  setUp(() async {
    db = await _abrir();
    documentos = RepositorioDocumentosSqlite(db);
    secuencias = SecuenciaDeDocumentosSqlite(db);
    ejecutor = EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
    pdf = _PdfNulo();
    identificadores = GeneradorEnSecuencia();

    final RepositorioDispositivoSqlite dispositivos = RepositorioDispositivoSqlite(db);
    await ejecutor.en((UnidadDeTrabajo uow) async {
      final Dispositivo dispositivo = Dispositivo.recienInstalado(
        id: 'uuid-computadora',
        equipo: EquipoDelNegocio.computadora,
      );
      await dispositivos.registrar(dispositivo, uow);
      await secuencias.iniciar(dispositivo.bloque, uow);

      final RepositorioClientesSqlite clientes = RepositorioClientesSqlite(db);
      for (final (String id, int codigo) in <(String, int)>[('c-ana', 1), ('uuid-cliente-7', 7)]) {
        await clientes.guardar(
          Cliente(id: id, codigo: CodigoCliente(codigo), nombre: 'Cliente $id', creadoEn: _ahora),
          uow,
        );
      }
    });
  });

  tearDown(() async => db.close());

  Future<PermisoSimple> permiso() async {
    final ControlDeAcceso control = ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    );
    return await control.autorizar(
      const Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario),
      Accion.emitirFacturaYCotizacion,
    ) as PermisoSimple;
  }

  EmitirFactura caso({RepositorioDocumentos? repositorio}) => EmitirFactura(
        documentos: repositorio ?? documentos,
        cuentas: RepositorioCuentasPorCobrarSqlite(db),
        secuencias: secuencias,
        ejecutor: ejecutor,
        pdf: pdf,
        clientes: RepositorioClientesSqlite(db),
        emisor: const EmisorInterno(),
        reloj: RelojFijo(_ahora),
        identificadores: identificadores,
      );

  Future<DocumentoEmitido> emitir({
    String? clienteId,
    RepositorioDocumentos? repositorio,
  }) async =>
      caso(repositorio: repositorio).ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(_borrador(clienteId: clienteId)),
      );

  Future<PermisoSimple> permisoDeFiado() async {
    final ControlDeAcceso control = ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    );
    return await control.autorizar(
      const Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario),
      Accion.registrarVentaFiada,
    ) as PermisoSimple;
  }

  /// Emite una venta fiada contra la base real.
  Future<DocumentoEmitido> emitirFiada({int? abonaAntes}) async {
    final BorradorDeFactura borrador = _borrador(clienteId: 'c-ana');
    if (abonaAntes != null) {
      borrador.agregarPago(
        PagoElectronico(
          id: 'p-abono',
          monto: Colones.de(abonaAntes),
          fechaHora: _ahora,
          canal: CanalElectronico.sinpe,
        ),
      );
    }
    borrador.marcarFiada(fiada: true);
    return caso().ejecutar(
      permiso: await permiso(),
      idUsuario: 'id-rafael',
      dispositivoId: 'uuid-computadora',
      borrador: borrador,
      permisoDeFiado: await permisoDeFiado(),
    );
  }

  group('dos conversiones de la misma cotización, leída vigente por las dos', () {
    final Cotizacion leida = Cotizacion(
      id: 'cot-1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: 8000),
      fechaHora: _ahora,
      clienteId: 'c-ana',
      usuarioId: 'id-rafael',
      dispositivoId: 'uuid-computadora',
      lineas: <LineaDocumento>[_lineaDeEnvio(5000)],
      descuentoTotal: const SinDescuento(),
      venceEl: Vencimiento.leido(_ahora.add(const Duration(days: 3))),
      estado: EstadoDeCotizacion.vigente,
    );

    setUp(() => ejecutor.en((UnidadDeTrabajo uow) => documentos.guardar(leida, uow)));

    /// Fiada, que es la que más escribe.
    Future<DocumentoEmitido> convertir() async => caso().ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: _borrador(clienteId: 'c-ana')..marcarFiada(fiada: true),
          permisoDeFiado: await permisoDeFiado(),
          confirmacionDeFiado: ConfirmacionDeFiado(Colones.de(63000)),
          origen: leida,
        );

    Future<Map<String, Object?>> foto() async => <String, Object?>{
          for (final String tabla in <String>[
            'documentos',
            'lineas_documento',
            'cuentas_por_cobrar',
            'secuencias',
          ])
            tabla: await db.query(tabla),
        };

    test('la segunda se rechaza entera: ni factura, ni deuda, ni número gastado', () async {
      final DocumentoEmitido primera = await convertir();
      final Map<String, Object?> antes = await foto();

      await expectLater(
        convertir(),
        throwsA(isA<CotizacionYaConvertida>()
            .having((CotizacionYaConvertida e) => e.motivo, 'motivo', contains('C-8000'))),
      );

      expect(await foto(), antes);
      expect(
        (await documentos.facturasDeCotizacion('cot-1')).single.id,
        primera.documento.id,
      );
    });

    test('a la vez, entra una sola', () async {
      final List<Object> salidas = await Future.wait(<Future<Object>>[
        for (int i = 0; i < 2; i++)
          convertir().then<Object>((DocumentoEmitido d) => d, onError: (Object fallo) => fallo),
      ]);

      expect(salidas.whereType<DocumentoEmitido>(), hasLength(1));
      expect(await documentos.facturasDeCotizacion('cot-1'), hasLength(1));
      expect(await db.query('cuentas_por_cobrar'), hasLength(1));
    });
  });

  group('la venta fiada sobre la base real', () {
    test('la deuda queda escrita en su tabla, contra esa factura y ese cliente', () async {
      final DocumentoEmitido emitida = await emitirFiada();

      final Map<String, Object?> fila = (await db.query('cuentas_por_cobrar')).single;
      expect(fila['documento_id'], emitida.documento.id);
      expect(fila['cliente_id'], 'c-ana');
      expect(fila['monto_original'], 63000);
      expect(fila['saldo'], 63000);
      expect(fila['estado'], 'ABIERTA');
    });

    test('la factura queda FIADA en la base, no PAGADA', () async {
      await emitirFiada();

      expect((await db.query('documentos')).single['estado'], 'FIADA');
    });

    test('fiar una parte deja la deuda por el faltante', () async {
      await emitirFiada(abonaAntes: 20000);

      expect((await db.query('cuentas_por_cobrar')).single['monto_original'], 43000);
      expect((await db.query('pagos')).single['monto'], 20000);
    });

    test('una venta totalmente fiada suma a lo vendido y nada a lo recibido', () async {
      await emitirFiada();

      final Map<String, Object?> venta = (await db.query('documentos')).single;
      expect(venta['total'], 63000);
      expect(await db.query('pagos'), isEmpty);
    });

    test('fiando una parte, lo recibido es solo lo que se pagó', () async {
      await emitirFiada(abonaAntes: 20000);

      final Map<String, Object?> venta = (await db.query('documentos')).single;
      expect(venta['total'], 63000);
      final int recibido = (await db.query('pagos'))
          .map((Map<String, Object?> f) => f['monto']! as int)
          .reduce((int a, int b) => a + b);
      expect(recibido, 20000);
    });

    test('una venta que no se fía no deja ninguna deuda', () async {
      await emitir(clienteId: 'c-ana');

      expect(await db.query('cuentas_por_cobrar'), isEmpty);
      expect((await db.query('documentos')).single['estado'], 'PAGADA');
    });

    test('fiar sin cliente no deja nada escrito, ni consume número', () async {
      final BorradorDeFactura borrador = _borrador()..marcarFiada(fiada: true);

      await expectLater(
        caso().ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: borrador,
          permisoDeFiado: await permisoDeFiado(),
        ),
        throwsA(isA<FiadoSinCliente>()),
      );

      expect(await db.query('documentos'), isEmpty);
      expect(await db.query('cuentas_por_cobrar'), isEmpty);

      final DocumentoEmitido despues = await emitir();
      expect(despues.documento.numero.presentado, 'F-8000');
    });
  });

  group('emitir sobre la base real', () {
    test('la primera factura de la computadora es la 8000', () async {
      final DocumentoEmitido emitida = await emitir();

      expect(emitida.documento.numero.presentado, 'F-8000');
      expect(emitida.documento.total, Colones.de(63000));
    });

    test('guarda la cabecera y sus tres líneas', () async {
      await emitir();

      expect(
        (await db.query('documentos')).length,
        1,
      );
      expect((await db.query('lineas_documento')).length, 3);
    });

    test('las líneas quedan con su orden consecutivo desde uno', () async {
      await emitir();

      final List<Map<String, Object?>> filas =
          await db.query('lineas_documento', orderBy: 'orden');

      expect(filas.map((Map<String, Object?> f) => f['orden']), <int>[1, 2, 3]);
    });

    test('la factura se puede volver a leer entera', () async {
      final DocumentoEmitido emitida = await emitir();

      final Factura? leida = await documentos.porId(emitida.documento.id);

      expect(leida, isNotNull);
      expect(leida!.numero.presentado, 'F-8000');
      expect(leida.total, Colones.de(63000));
      expect(leida.lineas, hasLength(3));
      expect(leida.lineas.first.lineaImpresa(), 'Tenis · 42 · adidas');
      expect(leida.lineas.last.lineaImpresa(), 'Arreglo de ruedo');
    });

    test('emitir dos veces da números consecutivos, sin hueco', () async {
      final DocumentoEmitido primera = await emitir();
      final DocumentoEmitido segunda = await emitir();

      expect(primera.documento.numero.valor, 8000);
      expect(segunda.documento.numero.valor, 8001);
    });
  });

  group('lo que se guarda, leído de las columnas', () {
    test('el número va como entero y la serie aparte, nunca como F-8000', () async {
      await emitir();

      final Map<String, Object?> fila = (await db.query('documentos')).single;

      expect(fila['numero'], 8000);
      expect(fila['numero'], isA<int>());
      expect(fila['serie'], 'factura');
      expect(fila.values.whereType<String>(), isNot(contains('F-8000')));
    });

    test('el día contable va como texto AAAA-MM-DD y no como epoch', () async {
      await emitir();

      final Map<String, Object?> fila = (await db.query('documentos')).single;

      expect(fila['dia_contable'], '2026-08-24');
      expect(fila['dia_contable'], isA<String>());
    });

    test('los importes van como enteros, sin el símbolo adentro', () async {
      await emitir();

      final Map<String, Object?> fila = (await db.query('documentos')).single;

      expect(fila['subtotal'], 63000);
      expect(fila['total'], 63000);
      expect(fila['subtotal'], isA<int>());
      expect(fila.values.whereType<String>().join(), isNot(contains('₡')));
    });

    test('sin descuento se guarda NINGUNO con valor cero, no NULL', () async {
      await emitir();

      final Map<String, Object?> cabecera = (await db.query('documentos')).single;
      final Map<String, Object?> linea = (await db.query('lineas_documento')).first;

      expect(cabecera['tipo_desc_total'], 'NINGUNO');
      expect(cabecera['valor_desc_total'], 0);
      expect(linea['tipo_descuento'], 'NINGUNO');
      expect(linea['monto_descuento'], 0);
    });

    test('la fecha y hora vuelve igual, comparada con ==', () async {
      final DocumentoEmitido emitida = await emitir();

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.fechaHora, _ahora);
      expect(leida.fechaHora.isUtc, isTrue);
    });

    test('el día contable vuelve igual, comparado con ==', () async {
      final DocumentoEmitido emitida = await emitir();

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.diaContable, (emitida.documento as Factura).diaContable);
    });

    test('los atributos que no se escribieron quedan en nulo', () async {
      await emitir();

      final List<Map<String, Object?>> lineas =
          await db.query('lineas_documento', orderBy: 'orden');

      expect(lineas[0]['talla'], '42');
      expect(lineas[0]['color'], isNull);

      expect(lineas[2]['talla'], isNull);
      expect(lineas[2]['marca'], isNull);
    });
  });

  group('el cobro es obligatorio', () {
    test('emitir sin ningun pago se rechaza', () async {
      await expectLater(
        caso().ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: _borrador(),
        ),
        throwsA(isA<FacturaSinCobrar>()),
      );
    });

    test('emitir con pagos que no llegan al total se rechaza diciendo cuanto falta',
        () async {
      final BorradorDeFactura borrador = _borrador()
        ..agregarPago(_sinpe(40000));

      await expectLater(
        caso().ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: borrador,
        ),
        throwsA(
          isA<FacturaSinCobrar>().having(
            (FacturaSinCobrar e) => e.motivo,
            'motivo',
            contains('23 000'),
          ),
        ),
      );
    });

    test('el rechazo del faltante no consume ningun numero', () async {
      final BorradorDeFactura borrador = _borrador()..agregarPago(_sinpe(40000));

      await expectLater(
        caso().ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: borrador,
        ),
        throwsA(isA<FacturaSinCobrar>()),
      );

      final DocumentoEmitido despues = await emitir();
      expect(despues.documento.numero.presentado, 'F-8000');
    });

    test('un pago electronico que supera el total se rechaza', () async {
      final BorradorDeFactura borrador = _borrador()..agregarPago(_sinpe(70000));

      await expectLater(
        caso().ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: borrador,
        ),
        throwsA(isA<FacturaSinCobrar>()),
      );
    });

    test('con los pagos igualando el total, la factura queda pagada', () async {
      final BorradorDeFactura borrador = _borrador()..agregarPago(_sinpe(63000));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: borrador,
      );

      final Factura factura = emitida.documento as Factura;
      expect(factura.estado, EstadoDeFactura.pagada);
      expect(factura.pagos, hasLength(1));
      expect(factura.vuelto, Colones.cero);
    });

    test('el ejemplo de la tabla de decisión, emitido y releido de la base', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoPorcentaje(10))
        ..descuentoTotal = DescuentoPorcentaje(10);

      expect(borrador.total, Colones.de(54000));

      borrador
        ..agregarPago(_sinpe(30000))
        ..agregarPago(_enEfectivo(monto: 24000, entregado: 25000));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: borrador,
      );

      expect((emitida.documento as Factura).vuelto, Colones.de(1000));
      expect((emitida.documento as Factura).vuelto, isNot(Colones.de(25000)));

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.pagos, hasLength(2));
      expect(leida.pagos.first.forma, FormaDePago.sinpe);
      expect(leida.pagos.last.forma, FormaDePago.efectivo);
      expect(leida.pagos.montoPagado, Colones.de(54000));
      expect(leida.pagos.vuelto, Colones.de(1000));
      expect(leida.estado, EstadoDeFactura.pagada);
    });

    test('una transferencia con referencia vuelve de la base como transferencia', () async {
      final BorradorDeFactura borrador = _borrador()
        ..agregarPago(
          PagoElectronico(
            id: 'p-transferencia',
            monto: Colones.de(63000),
            fechaHora: _ahora,
            canal: CanalElectronico.transferencia,
            referencia: 'BAC-99120',
          ),
        );

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: borrador,
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;
      final PagoElectronico pago = leida.pagos.single as PagoElectronico;

      expect(pago.forma, FormaDePago.transferencia);
      expect(pago.canal, CanalElectronico.transferencia);
      expect(pago.referencia, 'BAC-99120');
    });

    test('el instante de cada pago vuelve identico', () async {
      final BorradorDeFactura borrador = _borrador()..agregarPago(_sinpe(63000));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: borrador,
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.pagos.single.fechaHora,
          (emitida.documento as Factura).pagos.single.fechaHora);
    });

    test('cada pago guarda su forma y su monto por separado', () async {
      final BorradorDeFactura borrador = _borrador()
        ..agregarPago(_sinpe(40000))
        ..agregarPago(_enEfectivo(monto: 23000, entregado: 23000));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: borrador,
      );

      final List<Map<String, Object?>> filas = await db.query(
        'pagos',
        where: 'documento_id = ?',
        whereArgs: <Object?>[emitida.documento.id],
        orderBy: 'orden',
      );

      expect(filas.map((Map<String, Object?> f) => f['forma']), <String>['SINPE', 'EFECTIVO']);
      expect(filas.map((Map<String, Object?> f) => f['monto']), <int>[40000, 23000]);
      expect(filas.first['efectivo_entregado'], isNull);
      expect(filas.last['efectivo_entregado'], 23000);
    });

    test('una clave de forma que el codigo no conoce lanza nombrandola', () async {
      final BorradorDeFactura borrador = _borrador()..agregarPago(_sinpe(63000));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: borrador,
      );

      await db.update(
        'pagos',
        <String, Object?>{'forma': 'CRIPTO'},
        where: 'documento_id = ?',
        whereArgs: <Object?>[emitida.documento.id],
      );

      await expectLater(
        () => documentos.porId(emitida.documento.id),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.toString(),
            'menciona la clave',
            contains('CRIPTO'),
          ),
        ),
      );
    });

    test('si el guardado falla despues de escribir, no quedan ni los pagos', () async {
      final BorradorDeFactura borrador = _borrador()..agregarPago(_sinpe(63000));

      await expectLater(
        caso(repositorio: _RepositorioQueFalla(documentos)).ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: borrador,
        ),
        throwsA(isA<StateError>()),
      );

      expect(await db.query('pagos'), isEmpty);
      expect(await db.query('documentos'), isEmpty);
    });
  });

  group('el envío llega hasta la base y vuelve', () {
    test('una factura con envío se relee como LineaEnvio, con su monto', () async {
      final BorradorDeFactura borrador = _borrador()..agregar(_lineaDeEnvio(3000));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.lineas, hasLength(4));
      expect(leida.lineas[3], isA<LineaEnvio>());
      expect(leida.lineas[3].subtotal, Colones.de(3000));
      expect(leida.total, Colones.de(66000));
    });

    test('la columna tipo guarda ENVIO', () async {
      final BorradorDeFactura borrador = _borrador()..agregar(_lineaDeEnvio(3000));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      final List<Map<String, Object?>> filas = await db.query(
        'lineas_documento',
        where: 'documento_id = ? AND orden = ?',
        whereArgs: <Object?>[emitida.documento.id, 4],
      );

      expect(filas.single['tipo'], 'ENVIO');
      expect(filas.single['cantidad'], 1);
      expect(filas.single['precio_unitario'], 3000);
    });

    test('el descuento del envío sobrevive a guardar y leer', () async {
      final BorradorDeFactura borrador = _borrador()
        ..agregar(_lineaDeEnvio(3450))
        ..aplicarDescuento(4, DescuentoPorcentaje(7));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.lineas[3].descuento, DescuentoPorcentaje(7));
      expect(leida.lineas[3].montoDescuento, Colones.de(242));
      expect(leida.lineas[3].subtotal, Colones.de(3208));
    });

    test('el envío entra al desglose impreso con su resta cerrada', () async {
      final BorradorDeFactura borrador = _borrador()
        ..agregar(_lineaDeEnvio(3450))
        ..aplicarDescuento(4, DescuentoPorcentaje(7));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;
      final DesgloseImpreso desglose = DesgloseImpreso.de(leida);
      final RenglonImpreso renglon = desglose.renglones[3];

      expect(renglon.detalle, 'Envío a domicilio');
      expect(renglon.cantidad, '1');
      expect(renglon.precio, '₡3 450');
      expect(renglon.descuento, '₡242');
      expect(renglon.importe, '₡3 208');
    });

    test('un 41 % sobre el envío bloquea la emisión', () async {
      final BorradorDeFactura borrador = _borrador()
        ..agregar(_lineaDeEnvio(5000))
        ..aplicarDescuento(4, DescuentoPorcentaje(41));

      await expectLater(
        caso().ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: _cobrado(borrador),
        ),
        throwsA(isA<DescuentosSinConfirmar>()),
      );
    });

    test('un 40 % exacto sobre el envío emite sin pedir nada', () async {
      final BorradorDeFactura borrador = _borrador()
        ..agregar(_lineaDeEnvio(5000))
        ..aplicarDescuento(4, DescuentoPorcentaje(40));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      expect(emitida.documento.total, Colones.de(66000));
    });
  });

  group('el descuento vuelve de la base tal como se guardó', () {
    test('un monto fijo y un porcentaje sobreviven a guardar y leer', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoMonto(5000))
        ..aplicarDescuento(2, DescuentoPorcentaje(10));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.lineas[0].descuento, DescuentoMonto(5000));
      expect(leida.lineas[1].descuento, DescuentoPorcentaje(10));
      expect(leida.lineas[2].descuento, const SinDescuento());
    });

    test('y con ellos el monto de cada línea', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoMonto(5000))
        ..aplicarDescuento(2, DescuentoPorcentaje(10));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.lineas[0].montoDescuento, Colones.de(5000));
      expect(leida.lineas[0].subtotal, Colones.de(25000));
      expect(leida.lineas[1].montoDescuento, Colones.de(2300));
      expect(leida.lineas[1].subtotal, Colones.de(20700));
    });

    test('las columnas guardan tipo, valor y monto', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoMonto(5000))
        ..aplicarDescuento(2, DescuentoPorcentaje(10));

      await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      final List<Map<String, Object?>> lineas =
          await db.query('lineas_documento', orderBy: 'orden');

      expect(lineas[0]['tipo_descuento'], 'MONTO');
      expect(lineas[0]['valor_descuento'], 5000);
      expect(lineas[0]['monto_descuento'], 5000);

      expect(lineas[1]['tipo_descuento'], 'PORCENTAJE');

      expect(lineas[1]['valor_descuento'], 10);
      expect(lineas[1]['monto_descuento'], 2300);
    });

    test('el total leído es la suma de las líneas leídas, con fracciones', () async {
      final BorradorDeFactura borrador = _borradorConFracciones()
        ..aplicarDescuento(1, DescuentoPorcentaje(33))
        ..aplicarDescuento(2, DescuentoPorcentaje(7));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.lineas[0].montoDescuento, Colones.de(110));
      expect(leida.lineas[1].montoDescuento, Colones.de(54));

      Colones suma = Colones.cero;
      for (final LineaDocumento linea in leida.lineas) {
        suma = suma + linea.subtotal;
      }

      expect(suma, leida.total);
      expect(leida.total, emitida.documento.total);

      final List<Map<String, Object?>> cabeceras = await db.query('documentos');
      expect(cabeceras.single['total'], leida.total.monto);
    });

    test('una clase de línea que el código no conoce lanza nombrándola', () async {
      final DocumentoEmitido emitida = await emitir();

      await db.update(
        'lineas_documento',
        <String, Object?>{'tipo': 'COMBO'},
        where: 'documento_id = ?',
        whereArgs: <Object?>[emitida.documento.id],
      );

      await expectLater(
        () => documentos.porId(emitida.documento.id),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.toString(),
            'menciona la clave',
            contains('COMBO'),
          ),
        ),
      );
    });

    test('una clave de descuento que el código no conoce lanza nombrándola', () async {
      final DocumentoEmitido emitida = await emitir();

      await db.update(
        'lineas_documento',
        <String, Object?>{'tipo_descuento': 'DOS_POR_UNO'},
        where: 'documento_id = ?',
        whereArgs: <Object?>[emitida.documento.id],
      );

      await expectLater(
        () => documentos.porId(emitida.documento.id),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.toString(),
            'menciona la clave',
            contains('DOS_POR_UNO'),
          ),
        ),
      );
    });

    test('una factura con todo al 100 % se emite con total cero', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoPorcentaje(100))
        ..aplicarDescuento(2, DescuentoPorcentaje(100))
        ..aplicarDescuento(3, DescuentoPorcentaje(100));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
        confirmacion: ConfirmacionDeDescuentos(borrador.descuentosExcesivos),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.total, Colones.cero);
      expect(leida.subtotal, Colones.cero);
    });
  });

  group('el desglose impreso coincide con lo persistido', () {
    test('los importes de la línea salen de las columnas', () async {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(
          LineaServicio(
            id: 'desglose-1',
            orden: 0,
            descripcion: 'Sudadera',
            cantidad: 2,
            precioUnitario: Colones.de(23475),
            descuento: DescuentoPorcentaje(41),
          ),
        );

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
        confirmacion: ConfirmacionDeDescuentos(borrador.descuentosExcesivos),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;
      final DesgloseImpreso desglose = DesgloseImpreso.de(leida);

      final List<Map<String, Object?>> filas = await db.query(
        'lineas_documento',
        where: 'documento_id = ?',
        whereArgs: <Object?>[emitida.documento.id],
      );
      final Map<String, Object?> fila = filas.single;

      expect(desglose.renglones.single.precio, Colones.de(fila['precio_unitario']! as int).presentado);
      expect(desglose.renglones.single.descuento, Colones.de(fila['monto_descuento']! as int).presentado);
      expect(
        fila['monto_descuento'],
        19250,
        reason: 'El 41 % de ₡46 950 es ₡19 249,5 y el medio colón sube.',
      );
      expect(desglose.renglones.single.descuento, '₡19 250');

      expect(desglose.renglones.single.importe, '₡27 700');
    });

    test('el bloque de totales sale de la cabecera, y la resta cierra', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoPorcentaje(10))
        ..descuentoTotal = DescuentoPorcentaje(10);

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;
      final DesgloseImpreso desglose = DesgloseImpreso.de(leida);

      final Map<String, Object?> cabecera = (await db.query(
        'documentos',
        where: 'id = ?',
        whereArgs: <Object?>[emitida.documento.id],
      ))
          .single;

      expect(cabecera['subtotal'], 60000);
      expect(cabecera['monto_desc_total'], 6000);
      expect(desglose.subtotal, '₡60 000');
      expect(desglose.descuentoDelTotal!.importe, '−₡6 000');
      expect(desglose.total, '₡54 000');
    });
  });

  group('el descuento sobre el total llega hasta la base', () {
    test('el tipo, el valor y el monto sobreviven a guardar y leer', () async {
      final BorradorDeFactura borrador = _borrador()
        ..descuentoTotal = DescuentoPorcentaje(10);

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.descuentoTotal, DescuentoPorcentaje(10));
      expect(leida.montoDescuentoTotal, Colones.de(6300));
      expect(leida.total, Colones.de(56700));
    });

    test('el caso de los 54 000, emitido y releído de la base', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoPorcentaje(10))
        ..descuentoTotal = DescuentoPorcentaje(10);

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      expect(emitida.documento.total, Colones.de(54000));

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.subtotal, Colones.de(60000));
      expect(leida.montoDescuentoTotal, Colones.de(6000));
      expect(leida.total, Colones.de(54000));

      final List<Map<String, Object?>> cabeceras = await db.query('documentos');
      expect(cabeceras.single['total'], 54000);
      expect(cabeceras.single['subtotal'], 60000);
      expect(cabeceras.single['tipo_desc_total'], 'PORCENTAJE');
      expect(cabeceras.single['valor_desc_total'], 10);
      expect(cabeceras.single['monto_desc_total'], 6000);
    });

    test('un descuento al total mayor que el subtotal deja el total en cero', () async {
      final BorradorDeFactura borrador = _borrador()
        ..descuentoTotal = DescuentoMonto(80000);

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
        confirmacion: ConfirmacionDeDescuentos(borrador.descuentosExcesivos),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;

      expect(leida.total, Colones.cero);
      expect(leida.montoDescuentoTotal, Colones.de(63000));
    });
  });

  group('la alerta del 40 % bloquea la emisión', () {
    test('sin confirmar, un 41 % en una línea no emite', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoPorcentaje(41));

      await expectLater(
        caso().ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: _cobrado(borrador),
        ),
        throwsA(isA<DescuentosSinConfirmar>()),
      );

      expect(await db.query('documentos'), isEmpty);
    });

    test('…y no consume ningún número', () async {
      final EstadoDeTramo antes = await secuencias.estado(SerieDeNumeracion.facturas);

      final BorradorDeFactura borrador = _borrador()
        ..descuentoTotal = DescuentoPorcentaje(60);

      await expectLater(
        caso().ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: _cobrado(borrador),
        ),
        throwsA(isA<DescuentosSinConfirmar>()),
      );

      final EstadoDeTramo despues = await secuencias.estado(SerieDeNumeracion.facturas);
      expect(despues.restantes, antes.restantes);
    });

    test('el descuento del total dispara sin ninguna línea rebajada', () async {
      final BorradorDeFactura borrador = _borrador()
        ..descuentoTotal = DescuentoPorcentaje(60);

      await expectLater(
        caso().ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: _cobrado(borrador),
        ),
        throwsA(
          isA<DescuentosSinConfirmar>().having(
            (DescuentosSinConfirmar e) => e.excesos.single.ordenDeLinea,
            'no es de ninguna linea: es el del total',
            isNull,
          ),
        ),
      );
    });

    test('exactamente 40 % emite sin pedir nada', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoPorcentaje(40))
        ..descuentoTotal = DescuentoPorcentaje(40);

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      expect(emitida.documento.numero.presentado, isNotEmpty);
    });

    test('el caso de los ₡54 000 emite sin pedir nada', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoPorcentaje(10))
        ..descuentoTotal = DescuentoPorcentaje(10);

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;
      expect(leida.total, Colones.de(54000));
    });

    test('con la confirmación emite y el descuento queda tal como se puso', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoPorcentaje(41));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
        confirmacion: ConfirmacionDeDescuentos(borrador.descuentosExcesivos),
      );

      final Factura leida = (await documentos.porId(emitida.documento.id))!;
      expect(leida.lineas[0].descuento, DescuentoPorcentaje(41));
      expect(leida.lineas[0].montoDescuento, Colones.de(12300));
    });

    test('una confirmación vieja no cubre un exceso distinto', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoPorcentaje(41));

      final ConfirmacionDeDescuentos vieja =
          ConfirmacionDeDescuentos(borrador.descuentosExcesivos);

      borrador.aplicarDescuento(1, DescuentoPorcentaje(90));

      await expectLater(
        caso().ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: _cobrado(borrador),
          confirmacion: vieja,
        ),
        throwsA(isA<DescuentosSinConfirmar>()),
      );
    });

    test('y tampoco cubre si aparece un exceso más', () async {
      final BorradorDeFactura borrador = _borrador()
        ..aplicarDescuento(1, DescuentoPorcentaje(41));

      final ConfirmacionDeDescuentos vieja =
          ConfirmacionDeDescuentos(borrador.descuentosExcesivos);

      borrador.descuentoTotal = DescuentoPorcentaje(60);

      await expectLater(
        caso().ejecutar(
          permiso: await permiso(),
          idUsuario: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          borrador: _cobrado(borrador),
          confirmacion: vieja,
        ),
        throwsA(isA<DescuentosSinConfirmar>()),
      );
    });

    test('emitir con un descuento excesivo no deja rastro en la bitácora', () async {
      final BitacoraEnMemoria bitacora = BitacoraEnMemoria();

      Future<PermisoSimple> permisoConBitacora() async => await ControlDeAcceso(
            repositorioUsuarios: RepositorioUsuariosEnMemoria(),
            segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
            bitacora: bitacora,
            reloj: RelojFijo(_ahora),
            identificadores: GeneradorEnSecuencia(),
            autenticacion: Autenticacion(DerivadorFalso()),
          ).autorizar(
            const Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario),
            Accion.emitirFacturaYCotizacion,
          ) as PermisoSimple;

      await caso().ejecutar(
        permiso: await permisoConBitacora(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(_borrador()),
      );
      final int sinExceso = bitacora.asientos.length;

      final BorradorDeFactura conExceso = _borrador()
        ..aplicarDescuento(1, DescuentoPorcentaje(41));
      await caso().ejecutar(
        permiso: await permisoConBitacora(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(conExceso),
        confirmacion: ConfirmacionDeDescuentos(conExceso.descuentosExcesivos),
      );

      expect(
        bitacora.asientos.length,
        sinExceso * 2,
        reason: 'Emitir con un descuento excesivo escribió asientos de más. La decisión le quitó '
            'a la tabla de decisión su acción de bitácora porque ningún requisito la respalda: el requisito '
            'pide constancia de anulaciones y ediciones, no de descuentos.',
      );
    });

    test('el monto que la alerta muestra es el que se persiste', () async {
      final BorradorDeFactura borrador = BorradorDeFactura()
        ..agregar(
          LineaServicio(
            id: 'rnf15-1',
            orden: 0,
            descripcion: 'Sudadera',
            cantidad: 1,
            precioUnitario: Colones.de(23450),
            descuento: DescuentoPorcentaje(41),
          ),
        );

      final DescuentoExcesivo exceso = borrador.descuentosExcesivos.single;
      expect(exceso.monto, Colones.de(9615));

      final DocumentoEmitido emitida = await caso().ejecutar(
        permiso: await permiso(),
        idUsuario: 'id-rafael',
        dispositivoId: 'uuid-computadora',
        borrador: _cobrado(borrador),
        confirmacion: ConfirmacionDeDescuentos(borrador.descuentosExcesivos),
      );

      final List<Map<String, Object?>> lineas = await db.query(
        'lineas_documento',
        where: 'documento_id = ?',
        whereArgs: <Object?>[emitida.documento.id],
      );
      expect(lineas.single['monto_descuento'], 9615);
    });
  });

  group('el cliente', () {
    test('sin cliente, la columna queda en nulo y se emite igual', () async {
      await emitir();

      expect((await db.query('documentos')).single['cliente_id'], isNull);
    });

    test('con cliente, queda su identificador', () async {
      final DocumentoEmitido emitida = await emitir(clienteId: 'uuid-cliente-7');

      expect((await db.query('documentos')).single['cliente_id'], 'uuid-cliente-7');
      expect((await documentos.porId(emitida.documento.id))!.clienteId, 'uuid-cliente-7');
    });

    test('un cliente que todavía no existe no impide guardar, y el papel lo dice', () async {
      await expectLater(
        emitir(clienteId: 'uuid-que-llega-despues'),
        throwsA(
          isA<DocumentoNoProducido>().having(
            (DocumentoNoProducido fallo) => fallo.causa,
            'causa',
            isA<ClienteAusente>(),
          ),
        ),
      );

      expect((await db.query('documentos')).single['cliente_id'], 'uuid-que-llega-despues');
    });
  });

  group('si algo falla, no queda nada — criterio de aceptación, requisito no funcional', () {
    test('falla después de escribir: ni la fila queda ni el consecutivo avanza', () async {
      await expectLater(
        emitir(repositorio: _RepositorioQueFalla(documentos)),
        throwsA(isA<StateError>()),
      );

      expect(await db.query('documentos'), isEmpty);
      expect(await db.query('lineas_documento'), isEmpty);

      final Map<String, Object?> cuenta = (await db.query(
        'secuencias',
        where: 'serie = ?',
        whereArgs: <Object?>['factura'],
      ))
          .single;
      expect(
        cuenta['ultimo_asignado'],
        7999,
        reason: 'El consecutivo tiene que haber vuelto a bloque_desde - 1. Si avanzó, el '
            'número quedó quemado: nada lo hace retroceder y la decisión '
            'rechazó ampliar los rangos.',
      );
    });

    test('después de fallar, la siguiente emisión toma el mismo número', () async {
      await expectLater(
        emitir(repositorio: _RepositorioQueFalla(documentos)),
        throwsA(isA<StateError>()),
      );

      final DocumentoEmitido emitida = await emitir();

      expect(emitida.documento.numero.valor, 8000);
    });

    test('si falla, no se genera el PDF', () async {
      await expectLater(
        emitir(repositorio: _RepositorioQueFalla(documentos)),
        throwsA(isA<StateError>()),
      );

      expect(pdf.veces, 0);
    });
  });

  group('marcarPagada contra SQLite — lo pidió el informe de cobertura', () {
    late Directory carpeta;
    late Database db;
    late RepositorioDocumentosSqlite documentos;
    late EjecutorDeTransacciones ejecutor;

    setUp(() async {
      carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba');
      db = await databaseFactoryFfi.openDatabase(
        '${carpeta.path}/marcar.db',
        options: OpenDatabaseOptions(
          version: Esquema.version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
        ),
      );
      documentos = RepositorioDocumentosSqlite(db);
      ejecutor = EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
    });

    tearDown(() async {
      await db.close();
      await carpeta.delete(recursive: true);
    });

    Future<void> sembrar({
      required String id,
      required int numero,
      String tipo = Factura.claveDeTipo,
      String serie = 'factura',
      String estado = 'FIADA',
    }) =>
        db.insert('documentos', <String, Object?>{
          'id': id,
          'tipo': tipo,
          'serie': serie,
          'numero': numero,
          'usuario_id': 'id-rafael',
          'dispositivo_id': 'eq-1',
          'fecha_hora': DateTime.utc(2026, 9, 6, 10).millisecondsSinceEpoch,
          'dia_contable': '2026-09-06',
          'estado': estado,
          'subtotal': 45000,
          'tipo_desc_total': 'NINGUNO',
          'valor_desc_total': 0,
          'monto_desc_total': 0,
          'total': 45000,
        });

    test('marca la factura como PAGADA', () async {
      await sembrar(id: 'f-1', numero: 9001);

      await ejecutor.en((UnidadDeTrabajo uow) => documentos.marcarPagada('f-1', uow));

      expect(
        (await db.query('documentos', where: 'id = ?', whereArgs: <Object?>['f-1']))
            .single['estado'],
        EstadoDeFactura.pagada.clave,
      );
    });

    test('NO toca una cotización, aunque le pasen su identificador', () async {
      await sembrar(
        id: 'c-1',
        numero: 5001,
        tipo: Cotizacion.claveDeTipo,
        serie: 'cotizacion',
        estado: 'VIGENTE',
      );

      await ejecutor.en((UnidadDeTrabajo uow) => documentos.marcarPagada('c-1', uow));

      expect(
        (await db.query('documentos', where: 'id = ?', whereArgs: <Object?>['c-1']))
            .single['estado'],
        'VIGENTE',
        reason: 'Una cotización no se paga, y sobre todo: PAGADA no es una clave que '
            'EstadoDeCotizacion sepa leer. La fila quedaría ilegible.',
      );
    });
  });

  group('la migración de una base vieja hasta la última versión', () {
    late Directory carpeta;

    setUp(() async {
      carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba');
    });

    tearDown(() async => carpeta.delete(recursive: true));

    test('conserva los usuarios, el dispositivo y las secuencias', () async {
      final String ruta = '${carpeta.path}/prueba.db';

      final Database vieja = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 3,

          onCreate: Esquema.crear,
        ),
      );
      await vieja.insert('clientes', <String, Object?>{
        'id': 'c-1',
        'codigo': 8000,
        'nombre': 'Ana',
        'creado_en': _ahora.millisecondsSinceEpoch,
      });
      await vieja.close();

      final Database nueva = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: Esquema.version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
        ),
      );

      expect(await nueva.getVersion(), 21);
      expect(await nueva.query('pagos'), isEmpty);
      expect((await nueva.query('clientes')).single['nombre'], 'Ana');
      expect(await nueva.query('documentos'), isEmpty);
      expect(await nueva.query('lineas_documento'), isEmpty);

      expect(await nueva.query('cuentas_por_cobrar'), isEmpty);

      await nueva.close();
    });

    test('la versión 8 llega desde la 7 sin tocar los datos que ya había', () async {
      final String ruta = '${carpeta.path}/desde-siete.db';
      final Database siete = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 7,
          onCreate: (Database db, int v) => Esquema.crear(db, 7),
        ),
      );
      await siete.insert('clientes', <String, Object?>{
        'id': 'c-1',
        'codigo': 8000,
        'nombre': 'Ana',
        'creado_en': _ahora.millisecondsSinceEpoch,
      });
      await siete.close();

      final Database ocho = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: Esquema.version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
        ),
      );

      expect(await ocho.getVersion(), 21);
      expect((await ocho.query('clientes')).single['nombre'], 'Ana');
      expect(await ocho.query('cuentas_por_cobrar'), isEmpty);

      await ocho.close();
    });

    test('la versión 9 llega desde la 8 sin tocar los datos que ya había', () async {
      final String ruta = '${carpeta.path}/desde-ocho.db';
      final Database ocho = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 8,
          onCreate: (Database db, int v) => Esquema.crear(db, 8),
        ),
      );
      await ocho.insert('cuentas_por_cobrar', <String, Object?>{
        'id': 'cxc-1',
        'documento_id': 'doc-1',
        'cliente_id': 'c-1',
        'monto_original': 45000,
        'saldo': 45000,
        'estado': 'ABIERTA',
      });
      await ocho.close();

      final Database nueve = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: Esquema.version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
        ),
      );

      expect(await nueve.getVersion(), 21);
      expect((await nueve.query('cuentas_por_cobrar')).single['saldo'], 45000);
      expect(await nueve.query('abonos'), isEmpty);

      await nueve.close();
    });

    test('la versión 10 llega desde la 9 sin tocar los datos que ya había', () async {
      final String ruta = '${carpeta.path}/desde-nueve.db';
      final Database nueve = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 9,
          onCreate: (Database db, int v) => Esquema.crear(db, 9),
        ),
      );
      await nueve.insert('cuentas_por_cobrar', <String, Object?>{
        'id': 'cxc-1',
        'documento_id': 'doc-1',
        'cliente_id': 'c-1',
        'monto_original': 45000,
        'saldo': 30000,
        'estado': 'ABIERTA',
      });
      await nueve.insert('abonos', <String, Object?>{
        'id': 'ab-1',
        'cuenta_id': 'cxc-1',
        'forma': 'EFECTIVO',
        'monto': 15000,
        'efectivo_entregado': 15000,
        'fecha_hora': 1757000000000,
        'dia_contable': '2026-09-05',
      });
      await nueve.close();

      final Database diez = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: Esquema.version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
        ),
      );

      expect(await diez.getVersion(), 21);
      expect((await diez.query('cuentas_por_cobrar')).single['saldo'], 30000);
      expect((await diez.query('abonos')).single['monto'], 15000);
      expect(
        await diez.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'idx_cuentas_cliente'",
        ),
        hasLength(1),
        reason: 'El índice medido de la historia tiene que existir también en la base que se '
            'actualiza, y no solo en la instalación nueva.',
      );

      await diez.close();
    });

    test('la versión 11 llega desde la 10 sin tocar los datos que ya había', () async {
      final String ruta = '${carpeta.path}/desde-diez.db';
      final Database diez = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 10,
          onCreate: (Database db, int v) => Esquema.crear(db, 10),
        ),
      );
      await diez.insert('cuentas_por_cobrar', <String, Object?>{
        'id': 'cxc-1',
        'documento_id': 'doc-1',
        'cliente_id': 'c-1',
        'monto_original': 45000,
        'saldo': 30000,
        'estado': 'ABIERTA',
      });
      await diez.insert('abonos', <String, Object?>{
        'id': 'ab-1',
        'cuenta_id': 'cxc-1',
        'forma': 'EFECTIVO',
        'monto': 15000,
        'efectivo_entregado': 15000,
        'fecha_hora': 1757000000000,
        'dia_contable': '2026-09-05',
      });
      await diez.close();

      final Database once = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: Esquema.version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
        ),
      );

      expect(await once.getVersion(), 21);
      expect((await once.query('abonos')).single['dia_contable'], '2026-09-05');
      expect(
        await once.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name = 'idx_abonos_dia_contable'",
        ),
        hasLength(1),
      );

      await once.close();
    });

    test('la versión 12 llega desde la 11 sin tocar los datos que ya había', () async {
      final String ruta = '${carpeta.path}/desde-once.db';
      final Database once = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 11,
          onCreate: (Database db, int v) => Esquema.crear(db, 11),
        ),
      );
      await once.insert('cuentas_por_cobrar', <String, Object?>{
        'id': 'cxc-1',
        'documento_id': 'doc-1',
        'cliente_id': 'c-1',
        'monto_original': 45000,
        'saldo': 30000,
        'estado': 'ABIERTA',
      });
      await once.insert('abonos', <String, Object?>{
        'id': 'ab-1',
        'cuenta_id': 'cxc-1',
        'forma': 'EFECTIVO',
        'monto': 15000,
        'efectivo_entregado': 15000,
        'fecha_hora': 1757000000000,
        'dia_contable': '2026-09-05',
      });
      await once.close();

      final Database doce = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: Esquema.version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
        ),
      );

      expect(await doce.getVersion(), 21);

      final Map<String, Object?> abono = (await doce.query('abonos')).single;
      expect(abono['monto'], 15000, reason: 'El abono que ya existía no se toca.');
      expect(abono['dia_contable'], '2026-09-05');
      expect(
        abono['usuario_id'],
        isNull,
        reason: 'La columna es nulable justamente por esta fila: se escribió antes de que la '
            'columna existiera, así que quién la registró no se sabe. Rellenarla con cualquier '
            'usuario diría algo falso sobre un ingreso real.',
      );

      await doce.close();
    });

    test('crear(db, 11) sigue dando exactamente la versión 11', () async {
      final String ruta = '${carpeta.path}/solo-once.db';
      final Database once = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 11,
          onCreate: (Database db, int v) => Esquema.crear(db, 11),
        ),
      );

      final Set<String> columnas = (await once.rawQuery('PRAGMA table_info(abonos)'))
          .map((Map<String, Object?> f) => f['name']! as String)
          .toSet();

      expect(columnas, isNot(contains('usuario_id')));
      expect(
        await once.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name = 'idx_abonos_dia_contable'",
        ),
        hasLength(1),
        reason: 'Y el índice de la versión 11 sí tiene que estar: lo que se comprueba es que '
            'crear(11) da exactamente la 11, no menos.',
      );

      await once.close();
    });

    test('la versión 13 llega desde la 12 sin tocar los datos que ya había', () async {
      final String ruta = '${carpeta.path}/desde-doce.db';
      final Database doce = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 12,
          onCreate: (Database db, int v) => Esquema.crear(db, 12),
        ),
      );
      await doce.insert('documentos', <String, Object?>{
        'id': 'f-1',
        'tipo': 'FACTURA',
        'serie': 'factura',
        'numero': 8001,
        'usuario_id': 'id-rafael',
        'dispositivo_id': 'eq-1',
        'fecha_hora': 1757000000000,
        'dia_contable': '2026-09-05',
        'estado': 'PAGADA',
        'subtotal': 45000,
        'tipo_desc_total': 'NINGUNO',
        'valor_desc_total': 0,
        'monto_desc_total': 0,
        'total': 45000,
      });
      await doce.close();

      final Database trece = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: Esquema.version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
        ),
      );

      expect(await trece.getVersion(), 21);
      expect(
        (await trece.query('documentos')).single['estado'],
        'PAGADA',
        reason: 'La factura que ya existía no se toca: anular es un hecho nuevo, no una migración.',
      );
      expect(await trece.query('anulaciones'), isEmpty);
      expect(
        await trece.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name = 'idx_anulaciones_documento'",
        ),
        hasLength(1),
      );

      await trece.close();
    });

    test('crear(db, 12) sigue dando exactamente la versión 12', () async {
      final String ruta = '${carpeta.path}/solo-doce.db';
      final Database doce = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 12,
          onCreate: (Database db, int v) => Esquema.crear(db, 12),
        ),
      );

      expect(
        await doce.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'anulaciones'",
        ),
        isEmpty,
      );
      expect(
        (await doce.rawQuery('PRAGMA table_info(abonos)'))
            .map((Map<String, Object?> f) => f['name']! as String),
        contains('usuario_id'),
        reason: 'Y la columna de la versión 12 sí tiene que estar: lo que se comprueba es que '
            'crear(12) da exactamente la 12, no menos.',
      );

      await doce.close();
    });

    test('la versión 14 llega desde la 13 con monto_por_devolver nulo en lo que ya había', () async {
      final String ruta = '${carpeta.path}/desde-trece.db';
      final Database trece = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 13,
          onCreate: (Database db, int v) => Esquema.crear(db, 13),
        ),
      );
      await trece.insert('anulaciones', <String, Object?>{
        'id': 'an-1',
        'documento_id': 'f-1',
        'usuario_id': 'id-rafael',
        'motivo': 'Se registró dos veces',
        'fecha_hora': 1757000000000,
      });
      await trece.close();

      final Database catorce = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: Esquema.version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
        ),
      );

      expect(await catorce.getVersion(), 21);
      final Map<String, Object?> fila = (await catorce.query('anulaciones')).single;
      expect(
        fila['motivo'],
        'Se registró dos veces',
        reason: 'La anulación que ya existía no se toca.',
      );
      expect(
        fila.containsKey('monto_por_devolver'),
        isTrue,
        reason: 'Después de migrar, la columna tiene que existir.',
      );
      expect(fila['monto_por_devolver'], isNull);

      await catorce.close();
    });

    test('crear(db, 13) sigue dando exactamente la versión 13', () async {
      final String ruta = '${carpeta.path}/solo-trece.db';
      final Database trece = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 13,
          onCreate: (Database db, int v) => Esquema.crear(db, 13),
        ),
      );

      final List<String> columnas = (await trece.rawQuery('PRAGMA table_info(anulaciones)'))
          .map((Map<String, Object?> f) => f['name']! as String)
          .toList();

      expect(columnas, isNot(contains('monto_por_devolver')));
      expect(
        columnas,
        contains('motivo'),
        reason: 'Y la tabla de la versión 13 sí tiene que estar: lo que se comprueba es que '
            'crear(13) da exactamente la 13, no menos.',
      );

      await trece.close();
    });

    test('crear(db, 10) sigue dando exactamente la versión 10', () async {
      final String ruta = '${carpeta.path}/solo-diez.db';
      final Database diez = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 10,
          onCreate: (Database db, int v) => Esquema.crear(db, 10),
        ),
      );

      expect(
        await diez.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'index' "
          "AND name = 'idx_abonos_dia_contable'",
        ),
        isEmpty,
      );
      expect(
        await diez.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'idx_cuentas_cliente'",
        ),
        hasLength(1),
        reason: 'Y el de la versión 10 sí tiene que estar: lo que se comprueba es que crear(10) '
            'da exactamente la 10, no menos.',
      );

      await diez.close();
    });

    test('crear(db, 9) sigue dando exactamente la versión 9', () async {
      final String ruta = '${carpeta.path}/solo-nueve.db';
      final Database nueve = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 9,
          onCreate: (Database db, int v) => Esquema.crear(db, 9),
        ),
      );

      expect(
        await nueve.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'idx_cuentas_cliente'",
        ),
        isEmpty,
        reason: 'El índice de la versión 10 no puede aparecer en una base que pidió la 9.',
      );

      await nueve.close();
    });

    test('crear(db, 8) sigue dando exactamente la versión 8', () async {
      final String ruta = '${carpeta.path}/solo-ocho.db';
      final Database ocho = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 8,
          onCreate: (Database db, int v) => Esquema.crear(db, 8),
        ),
      );

      final List<Map<String, Object?>> tabla = await ocho.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'abonos'",
      );

      expect(
        tabla,
        isEmpty,
        reason: 'La tabla de la versión 9 no puede aparecer en una base que pidió la 8.',
      );

      await ocho.close();
    });

    test('crear(db, 7) sigue dando exactamente la versión 7', () async {
      final String ruta = '${carpeta.path}/solo-siete.db';
      final Database siete = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 7,
          onCreate: (Database db, int v) => Esquema.crear(db, 7),
        ),
      );

      final List<Map<String, Object?>> tablas = await siete.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'cuentas_por_cobrar'",
      );
      expect(tablas, isEmpty);

      await siete.close();
    });

    test('una factura no puede tener dos cuentas por cobrar', () async {
      Map<String, Object?> fila(String id) => <String, Object?>{
            'id': id,
            'documento_id': 'f-1',
            'cliente_id': 'c-1',
            'monto_original': 12000,
            'saldo': 12000,
            'estado': 'ABIERTA',
          };

      await db.insert('cuentas_por_cobrar', fila('cxc-1'));

      await expectLater(
        db.insert('cuentas_por_cobrar', fila('cxc-2')),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('una instalación nueva ya trae las dos tablas', () async {
      expect(await db.query('documentos'), isEmpty);
      expect(await db.query('lineas_documento'), isEmpty);
    });

    test('una instalación nueva y una migrada dan exactamente el mismo esquema', () async {
      Future<List<String>> definiciones(Database base) async {
        final List<Map<String, Object?>> filas = await base.rawQuery(
          "SELECT sql FROM sqlite_master WHERE sql IS NOT NULL ORDER BY name",
        );
        return filas
            .map((Map<String, Object?> f) => (f['sql']! as String).replaceAll(RegExp(r'\s+'), ' '))
            .toList();
      }

      final Database nueva = await _abrir();

      final String ruta = '${carpeta.path}/migrada.db';
      final Database v1 = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int v) => Esquema.crear(db, 1),
        ),
      );
      await v1.close();
      final Database migrada = await databaseFactoryFfi.openDatabase(
        ruta,
        options: OpenDatabaseOptions(
          version: Esquema.version,
          onCreate: Esquema.crear,
          onUpgrade: Esquema.migrar,
        ),
      );

      expect(
        await definiciones(migrada),
        await definiciones(nueva),
        reason: 'Una instalación nueva y una actualizada tienen que quedar con el mismo '
            'esquema, tabla por tabla e índice por índice. Si divergen, una consulta puede '
            'funcionar en un equipo recién instalado y fallar en el que venía andando.',
      );

      await nueva.close();
      await migrada.close();
    });
  });
}
