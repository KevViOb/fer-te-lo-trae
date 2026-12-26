import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/credito/confirmacion_de_devolucion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_cuentas_por_cobrar_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/anular_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/bitacora.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';

/// Cuándo se anula en todas las pruebas.
final DateTime _momento = DateTime.utc(2026, 9, 13, 16, 45, 12);

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory carpeta;
  late Database db;
  late RepositorioDocumentosSqlite documentos;
  late EjecutorDeTransacciones ejecutor;

  setUp(() async {
    carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba');
    db = await databaseFactoryFfi.openDatabase(
      '${carpeta.path}/anular.db',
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

  /// Un documento con una línea, sembrado a mano.
  Future<void> sembrar({
    required String id,
    required int numero,
    String tipo = Factura.claveDeTipo,
    String serie = 'factura',
    String estado = 'PAGADA',
    String? cotizacionOrigenId,
  }) async {
    await db.insert('documentos', <String, Object?>{
      'id': id,
      'tipo': tipo,
      'serie': serie,
      'numero': numero,
      'usuario_id': 'id-rafael',
      'dispositivo_id': 'eq-1',
      'fecha_hora': DateTime.utc(2026, 9, 6, 10).millisecondsSinceEpoch,
      'dia_contable': tipo == Factura.claveDeTipo ? '2026-09-06' : null,
      'estado': estado,
      'subtotal': 45000,
      'tipo_desc_total': 'NINGUNO',
      'valor_desc_total': 0,
      'monto_desc_total': 0,
      'total': 45000,
      'cotizacion_origen_id': cotizacionOrigenId,
    });
    await db.insert('lineas_documento', <String, Object?>{
      'id': 'l-$id',
      'documento_id': id,
      'orden': 1,
      'tipo': 'PRODUCTO',
      'descripcion': 'Tenis',
      'cantidad': 1,
      'precio_unitario': 45000,
      'tipo_descuento': 'NINGUNO',
      'valor_descuento': 0,
      'monto_descuento': 0,
      'subtotal': 45000,
    });
  }

  Anulacion anulacionDe(String facturaId, {String id = 'an-1', Colones? monto}) => Anulacion(
        id: id,
        facturaId: facturaId,
        usuarioId: 'id-rafael',
        motivo: MotivoDeAnulacion('Se registró dos veces'),
        fechaHora: _momento,
        montoPorDevolver: monto,
      );

  Future<Object?> estadoDe(String id) async =>
      (await db.query('documentos', where: 'id = ?', whereArgs: <Object?>[id])).single['estado'];

  group('anular escribe las dos mitades en la transacción que recibe', () {
    test('la factura queda ANULADA y el registro guarda motivo, autor y hora', () async {
      await sembrar(id: 'f-1', numero: 8001);

      await ejecutor.en((UnidadDeTrabajo uow) => documentos.anular(anulacionDe('f-1'), uow));

      expect(await estadoDe('f-1'), EstadoDeFactura.anulada.clave);
      final Map<String, Object?> fila = (await db.query('anulaciones')).single;
      expect(fila['id'], 'an-1');
      expect(fila['documento_id'], 'f-1');
      expect(fila['usuario_id'], 'id-rafael');
      expect(fila['motivo'], 'Se registró dos veces');
      expect(fila['fecha_hora'], _momento.millisecondsSinceEpoch);
    });

    test('sobre algo que no es una factura lanza, y no deja nada', () async {
      await sembrar(
        id: 'c-1',
        numero: 5001,
        tipo: Cotizacion.claveDeTipo,
        serie: 'cotizacion',
        estado: 'VIGENTE',
      );

      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) => documentos.anular(anulacionDe('c-1'), uow)),
        throwsArgumentError,
      );

      expect(await estadoDe('c-1'), 'VIGENTE');
      expect(await db.query('anulaciones'), isEmpty);
    });

    test('guarda monto_por_devolver en sus tres formas: nulo, cero y lo abonado', () async {
      await sembrar(id: 'f-1', numero: 8001);
      await sembrar(id: 'f-2', numero: 8002);
      await sembrar(id: 'f-3', numero: 8003);

      await ejecutor.en((UnidadDeTrabajo uow) async {
        await documentos.anular(anulacionDe('f-1', id: 'an-1'), uow);
        await documentos.anular(anulacionDe('f-2', id: 'an-2', monto: Colones.cero), uow);
        await documentos.anular(anulacionDe('f-3', id: 'an-3', monto: Colones.de(18000)), uow);
      });

      final List<Object?> montos = (await db.query('anulaciones', orderBy: 'documento_id'))
          .map((Map<String, Object?> fila) => fila['monto_por_devolver'])
          .toList();
      expect(montos, <Object?>[null, 0, 18000]);
    });
  });

  group('el índice único es la última defensa del caso borde', () {
    test('una segunda anulación del mismo documento no entra', () async {
      await sembrar(id: 'f-1', numero: 8001);
      await ejecutor.en((UnidadDeTrabajo uow) => documentos.anular(anulacionDe('f-1'), uow));

      await expectLater(
        ejecutor.en(
          (UnidadDeTrabajo uow) => documentos.anular(anulacionDe('f-1', id: 'an-2'), uow),
        ),
        throwsA(isA<DatabaseException>()),
      );

      expect(await db.query('anulaciones'), hasLength(1));
    });
  });

  group('las lecturas traen la anulación con un LEFT JOIN', () {
    /// Una factura anulada con su registro, sembrada a mano.
    Future<void> sembrarAnulada(
      String id, {
      String? cotizacionOrigenId,
      int numero = 8001,
      Colones? montoPorDevolver,
    }) async {
      await sembrar(
        id: id,
        numero: numero,
        estado: EstadoDeFactura.anulada.clave,
        cotizacionOrigenId: cotizacionOrigenId,
      );
      await db.insert('anulaciones', <String, Object?>{
        'id': 'an-$id',
        'documento_id': id,
        'usuario_id': 'id-gabriela',
        'motivo': 'Devolvió la mercadería',
        'fecha_hora': _momento.millisecondsSinceEpoch,
        'monto_por_devolver': montoPorDevolver?.monto,
      });
    }

    test('porId trae la anulación con su motivo, su autor y su hora', () async {
      await sembrarAnulada('f-1');

      final Factura factura = (await documentos.porId('f-1'))!;

      expect(factura.estado, EstadoDeFactura.anulada);
      expect(factura.usuarioId, 'id-rafael', reason: 'El autor de la venta no cambia al anular.');
      final Anulacion anulacion = factura.anulacion!;
      expect(anulacion.id, 'an-f-1');
      expect(anulacion.facturaId, 'f-1');
      expect(anulacion.usuarioId, 'id-gabriela');
      expect(anulacion.motivo.texto, 'Devolvió la mercadería');
      expect(anulacion.fechaHora, _momento);
    });

    test('una anulada con un motivo que hoy no se aceptaría se sigue pudiendo abrir', () async {
      await sembrar(id: 'f-1', numero: 8001, estado: 'ANULADA');
      await db.insert('anulaciones', <String, Object?>{
        'id': 'an-1',
        'documento_id': 'f-1',
        'usuario_id': 'id-rafael',
        'motivo': '\u200B',
        'fecha_hora': _momento.millisecondsSinceEpoch,
      });

      expect((await documentos.porId('f-1'))!.anulacion!.motivo.texto, '\u200B');
    });

    test('porId de una factura sin anular la trae sin anulación', () async {
      await sembrar(id: 'f-1', numero: 8001);

      final Factura? factura = await documentos.porId('f-1');

      expect(factura, isNotNull);
      expect(factura!.anulacion, isNull);
    });

    test('facturasDeCotizacion de una anulada no revienta', () async {
      await sembrarAnulada('f-1', cotizacionOrigenId: 'c-1');

      final List<Factura> facturas = await documentos.facturasDeCotizacion('c-1');

      expect(facturas.single.anulacion!.motivo.texto, 'Devolvió la mercadería');
    });

    test('porId trae monto_por_devolver en sus tres formas', () async {
      await sembrarAnulada('f-1', numero: 8001);
      await sembrarAnulada('f-2', numero: 8002, montoPorDevolver: Colones.cero);
      await sembrarAnulada('f-3', numero: 8003, montoPorDevolver: Colones.de(18000));

      expect((await documentos.porId('f-1'))!.anulacion!.montoPorDevolver, isNull);
      expect((await documentos.porId('f-2'))!.anulacion!.montoPorDevolver, Colones.cero);
      expect((await documentos.porId('f-3'))!.anulacion!.montoPorDevolver, Colones.de(18000));
    });

    test('facturasDeCotizacion trae monto_por_devolver en sus tres formas', () async {
      await sembrarAnulada('f-1', numero: 8001, cotizacionOrigenId: 'c-1');
      await sembrarAnulada(
        'f-2',
        numero: 8002,
        cotizacionOrigenId: 'c-2',
        montoPorDevolver: Colones.cero,
      );
      await sembrarAnulada(
        'f-3',
        numero: 8003,
        cotizacionOrigenId: 'c-3',
        montoPorDevolver: Colones.de(18000),
      );

      expect((await documentos.facturasDeCotizacion('c-1')).single.anulacion!.montoPorDevolver, isNull);
      expect(
        (await documentos.facturasDeCotizacion('c-2')).single.anulacion!.montoPorDevolver,
        Colones.cero,
      );
      expect(
        (await documentos.facturasDeCotizacion('c-3')).single.anulacion!.montoPorDevolver,
        Colones.de(18000),
      );
    });
  });

  group('AnularFactura contra SQLite real', () {
    const Sesion rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);

    Future<PermisoSensible> deAnular() async => await ControlDeAcceso(
          repositorioUsuarios: RepositorioUsuariosEnMemoria(),
          segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
          bitacora: BitacoraEnMemoria(),
          reloj: RelojFijo(_momento),
          identificadores: GeneradorEnSecuencia(),
          autenticacion: Autenticacion(DerivadorFalso()),
        ).autorizar(rafael, Accion.anularFactura) as PermisoSensible;

    AnularFactura casoDeUso(Bitacora bitacora) => AnularFactura(
          documentos: documentos,
          cuentas: RepositorioCuentasPorCobrarSqlite(db),
          bitacora: bitacora,
          ejecutor: ejecutor,
          reloj: RelojFijo(_momento),
          identificadores: GeneradorEnSecuencia(),
        );

    test('con el identificador de una cotización → FacturaNoEncontrada', () async {
      await sembrar(
        id: 'c-1',
        numero: 5001,
        tipo: Cotizacion.claveDeTipo,
        serie: 'cotizacion',
        estado: 'VIGENTE',
      );
      final PermisoSensible permiso = await deAnular();

      await expectLater(
        casoDeUso(BitacoraEnMemoria()).ejecutar(
          permiso: permiso,
          idUsuario: 'id-rafael',
          facturaId: 'c-1',
          motivo: 'Se registró dos veces',
        ),
        throwsA(isA<FacturaNoEncontrada>()),
      );
      expect(await estadoDe('c-1'), 'VIGENTE');
    });

    test('el asiento falla adentro: no queda ni el estado ni el registro', () async {
      await sembrar(id: 'f-1', numero: 8001);
      final BitacoraEnMemoria bitacora = BitacoraEnMemoria()..falla = true;
      final PermisoSensible permiso = await deAnular();

      await expectLater(
        casoDeUso(bitacora).ejecutar(
          permiso: permiso,
          idUsuario: 'id-rafael',
          facturaId: 'f-1',
          motivo: 'Se registró dos veces',
        ),
        throwsA(isA<StateError>()),
      );

      expect(await estadoDe('f-1'), 'PAGADA', reason: 'El UPDATE del estado tampoco quedó.');
      expect(await db.query('anulaciones'), isEmpty);
    });

    test('dos llamadas a la vez dejan una anulación y un asiento', () async {
      await sembrar(id: 'f-1', numero: 8001);
      final AnularFactura anular = casoDeUso(BitacoraSqlite(db));
      final PermisoSensible permiso = await deAnular();

      final List<Object?> errores = await Future.wait(<Future<Object?>>[
        for (int i = 0; i < 2; i++)
          anular
              .ejecutar(
                permiso: permiso,
                idUsuario: 'id-rafael',
                facturaId: 'f-1',
                motivo: 'Doble toque',
              )
              .then<Object?>((_) => null, onError: (Object error) => error),
      ]);

      expect(errores.whereType<Object>(), hasLength(1), reason: 'Una de las dos tiene que fallar.');
      expect(await db.query('anulaciones'), hasLength(1));
      expect(
        await db.query(
          'bitacora',
          where: 'tipo = ?',
          whereArgs: <Object?>[AsientoDeCorreccion.facturaAnulada],
        ),
        hasLength(1),
      );
    });

    test('la factura queda anulada y su cotización de origen sigue convertida', () async {
      await sembrar(
        id: 'c-1',
        numero: 5001,
        tipo: Cotizacion.claveDeTipo,
        serie: 'cotizacion',
        estado: EstadoDeCotizacion.convertida.clave,
      );
      await sembrar(id: 'f-1', numero: 8001, cotizacionOrigenId: 'c-1');
      final PermisoSensible permiso = await deAnular();

      await casoDeUso(BitacoraEnMemoria()).ejecutar(
        permiso: permiso,
        idUsuario: 'id-rafael',
        facturaId: 'f-1',
        motivo: 'Devolvió la mercadería',
      );

      expect(await estadoDe('f-1'), EstadoDeFactura.anulada.clave);
      expect(
        await estadoDe('c-1'),
        EstadoDeCotizacion.convertida.clave,
        reason: 'Revertirla prometería una conversión que el índice único de la tabla de decisión rechazaría: '
            'la factura anulada conserva el enlace.',
      );
    });

    /// Una cuenta por cobrar de la factura [documentoId], con lo que ya se abonó.
    Future<void> sembrarCuenta({
      required String documentoId,
      required int fiado,
      required int saldo,
      String estado = 'ABIERTA',
    }) =>
        db.insert('cuentas_por_cobrar', <String, Object?>{
          'id': 'cxc-$documentoId',
          'documento_id': documentoId,
          'cliente_id': 'cli-1',
          'monto_original': fiado,
          'saldo': saldo,
          'estado': estado,
        });

    test('con cuenta, si el asiento falla no queda NADA de las tres escrituras', () async {
      await sembrar(id: 'f-1', numero: 8001, estado: EstadoDeFactura.fiada.clave);
      await sembrarCuenta(documentoId: 'f-1', fiado: 45000, saldo: 27000);
      final BitacoraEnMemoria bitacora = BitacoraEnMemoria()..falla = true;
      final PermisoSensible permiso = await deAnular();

      await expectLater(
        casoDeUso(bitacora).ejecutar(
          permiso: permiso,
          idUsuario: 'id-rafael',
          facturaId: 'f-1',
          motivo: 'Devolvió la mercadería',
          devolucion: ConfirmacionDeDevolucion(Colones.de(18000)),
        ),
        throwsA(isA<StateError>()),
      );

      expect(await estadoDe('f-1'), EstadoDeFactura.fiada.clave);
      expect(await db.query('anulaciones'), isEmpty);
      expect(
        (await db.query('cuentas_por_cobrar')).single['estado'],
        'ABIERTA',
        reason: 'La cuenta se anula dentro de la misma transacción: o las tres, o ninguna.',
      );
    });

    test('una fiada saldada se anula entera, y sus abonos salen del cierre de su día', () async {
      const String dia = '2026-09-06';
      await sembrar(id: 'f-1', numero: 8001);
      await sembrarCuenta(documentoId: 'f-1', fiado: 45000, saldo: 0, estado: 'SALDADA');
      await db.insert('abonos', <String, Object?>{
        'id': 'ab-1',
        'cuenta_id': 'cxc-f-1',
        'forma': FormaDePago.sinpe.clave,
        'monto': 45000,
        'fecha_hora': _momento.millisecondsSinceEpoch,
        'dia_contable': dia,
      });
      final DiaContable delAbono = DiaContable.deTexto(dia);
      expect((await documentos.cierreDe(delAbono)).recibido, Colones.de(45000));
      final PermisoSensible permiso = await deAnular();

      await casoDeUso(BitacoraSqlite(db)).ejecutar(
        permiso: permiso,
        idUsuario: 'id-rafael',
        facturaId: 'f-1',
        motivo: 'Devolvió la mercadería',
        devolucion: ConfirmacionDeDevolucion(Colones.de(45000)),
      );

      expect(await estadoDe('f-1'), EstadoDeFactura.anulada.clave);
      final Map<String, Object?> cuenta = (await db.query('cuentas_por_cobrar')).single;
      expect(cuenta['estado'], 'ANULADA');
      expect(cuenta['saldo'], 0, reason: 'Anular no toca el saldo, y de él sale lo abonado.');
      expect((await db.query('anulaciones')).single['monto_por_devolver'], 45000);
      expect(
        (await documentos.cierreDe(delAbono)).recibido,
        Colones.cero,
        reason: 'El día en que entró el abono baja, sin recalcular nada guardado.',
      );
    });

    test('lo cobrado de más se cuenta en lo que queda por devolver', () async {
      await sembrar(id: 'f-1', numero: 8001);
      await sembrarCuenta(documentoId: 'f-1', fiado: 45000, saldo: 0, estado: 'SALDADA');
      await db.update('cuentas_por_cobrar', <String, Object?>{'cobrado_de_mas': 3000});

      await casoDeUso(BitacoraSqlite(db)).ejecutar(
        permiso: await deAnular(),
        idUsuario: 'id-rafael',
        facturaId: 'f-1',
        motivo: 'Devolvió la mercadería',
        devolucion: ConfirmacionDeDevolucion(Colones.de(48000)),
      );

      expect((await db.query('anulaciones')).single['monto_por_devolver'], 48000);
      expect((await db.query('cuentas_por_cobrar')).single['cobrado_de_mas'], 3000);
    });
  });
}
