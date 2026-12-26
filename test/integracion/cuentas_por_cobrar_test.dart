import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_cuentas_por_cobrar_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final DateTime _cuando = DateTime.utc(2026, 9, 4, 15, 30);

Future<Database> _abrir() => databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: Esquema.version,
        onCreate: Esquema.crear,
        onUpgrade: Esquema.migrar,
      ),
    );

void main() {
  setUpAll(sqfliteFfiInit);

  late Database db;
  late RepositorioCuentasPorCobrarSqlite cuentas;
  late EjecutorDeTransacciones ejecutor;

  setUp(() async {
    db = await _abrir();
    cuentas = RepositorioCuentasPorCobrarSqlite(db);
    ejecutor = EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
  });

  tearDown(() async => db.close());

  /// Siembra una cuenta directamente en la tabla.
  Future<void> sembrar({
    required String id,
    required String clienteId,
    required int saldo,
    String estado = 'ABIERTA',
    int? montoOriginal,
  }) =>
      db.insert('cuentas_por_cobrar', <String, Object?>{
        'id': id,
        'documento_id': 'doc-$id',
        'cliente_id': clienteId,
        'monto_original': montoOriginal ?? saldo,
        'saldo': saldo,
        'estado': estado,
      });

  group('saldoDe', () {
    test('un cliente sin ninguna cuenta debe cero, no nulo', () async {
      expect(await cuentas.saldoDe('id-cliente'), Colones.cero);
    });

    test('una sola cuenta abierta: el saldo es el suyo', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);

      expect(await cuentas.saldoDe('id-cliente'), Colones.de(45000));
    });

    test('varias cuentas abiertas se suman, que es el supuesto', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);
      await sembrar(id: 'c-2', clienteId: 'id-cliente', saldo: 12500);
      await sembrar(id: 'c-3', clienteId: 'id-cliente', saldo: 500);

      expect(await cuentas.saldoDe('id-cliente'), Colones.de(58000));
    });

    test('las cuentas de OTRO cliente no entran en la suma', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);
      await sembrar(id: 'c-2', clienteId: 'id-otro', saldo: 90000);

      expect(await cuentas.saldoDe('id-cliente'), Colones.de(45000));
      expect(await cuentas.saldoDe('id-otro'), Colones.de(90000));
    });

    test('una cuenta que NO está abierta no se suma', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);
      await sembrar(id: 'c-2', clienteId: 'id-cliente', saldo: 30000, estado: 'SALDADA');

      expect(await cuentas.saldoDe('id-cliente'), Colones.de(45000));
    });

    test('una cuenta ANULADA no se suma: el aviso del requisito no la cuenta', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);
      await sembrar(id: 'c-2', clienteId: 'id-cliente', saldo: 30000, estado: 'ANULADA');

      expect(await cuentas.saldoDe('id-cliente'), Colones.de(45000));
    });

    test('un cliente cuyas cuentas están todas cerradas debe cero', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000, estado: 'SALDADA');

      expect(
        await cuentas.saldoDe('id-cliente'),
        Colones.cero,
        reason: 'Es el caso borde por el otro camino: hubo deuda y ya no hay. El aviso del requisito no '
            'tiene que aparecer sobre un cliente que terminó de pagar.',
      );
    });

    test('el estado que la consulta busca es el del enum, no un literal suelto', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 7000);

      final List<Map<String, Object?>> filas = await db.query(
        'cuentas_por_cobrar',
        where: 'estado = ?',
        whereArgs: <Object?>[EstadoDeCuenta.abierta.clave],
      );

      expect(filas, hasLength(1));
      expect(await cuentas.saldoDe('id-cliente'), Colones.de(7000));
    });

    test('el saldo se lee de `saldo` y no de `monto_original`', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 10000, montoOriginal: 45000);

      expect(await cuentas.saldoDe('id-cliente'), Colones.de(10000));
    });
  });

  group('cuentaDeFactura', () {
    test('una factura sin cuenta devuelve nulo, y eso es una respuesta', () async {
      expect(await cuentas.cuentaDeFactura('doc-sin-fiar'), isNull);
    });

    test('trae la cuenta entera, no solo su saldo', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 30000, montoOriginal: 45000);

      final CuentaPorCobrar? c = await cuentas.cuentaDeFactura('doc-c-1');

      expect(c, isNotNull);
      expect(c!.id, 'c-1');
      expect(c.clienteId, 'id-cliente');
      expect(c.montoOriginal, Colones.de(45000));
      expect(c.saldo, Colones.de(30000));
      expect(c.estado, EstadoDeCuenta.abierta);
    });

    test('trae también una cuenta ya saldada, con saldo cero', () async {
      await sembrar(
        id: 'c-1',
        clienteId: 'id-cliente',
        saldo: 0,
        montoOriginal: 45000,
        estado: 'SALDADA',
      );

      final CuentaPorCobrar? c = await cuentas.cuentaDeFactura('doc-c-1');

      expect(c!.saldo, Colones.cero);
      expect(c.estado, EstadoDeCuenta.saldada);
    });

    test('no trae la cuenta de otra factura', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);
      await sembrar(id: 'c-2', clienteId: 'id-otro', saldo: 90000);

      expect((await cuentas.cuentaDeFactura('doc-c-2'))!.id, 'c-2');
    });
  });

  group('registrarAbono', () {
    Abono abono({
      required String cuentaId,
      required int monto,
      String id = 'ab-1',
      int? entregado,
      String? referencia,
    }) =>
        Abono(
          pago: entregado == null
              ? PagoElectronico(
                  id: id,
                  monto: Colones.de(monto),
                  fechaHora: _cuando,
                  canal: CanalElectronico.sinpe,
                  referencia: referencia,
                )
              : PagoEfectivo(
                  id: id,
                  monto: Colones.de(monto),
                  fechaHora: _cuando,
                  efectivoEntregado: Colones.de(entregado),
                ),
          cuentaId: cuentaId,
          diaContable: DiaContable.deTexto('2026-09-04'),
          usuarioId: 'u-rafael',
        );

    /// Aplica el abono por el camino real.
    Future<CuentaPorCobrar> aplicar(Abono a) async {
      final CuentaPorCobrar antes = (await cuentas.cuentaDeFactura('doc-${a.cuentaId}'))!;
      final CuentaPorCobrar despues = antes.abonar(a);
      await ejecutor.en((UnidadDeTrabajo uow) => cuentas.registrarAbono(a, despues, uow));
      return despues;
    }

    test('el abono queda guardado con todas sus columnas', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);

      await aplicar(abono(cuentaId: 'c-1', monto: 15000, referencia: 'REF-9'));

      final Map<String, Object?> fila = (await db.query('abonos')).single;
      expect(fila['id'], 'ab-1');
      expect(fila['cuenta_id'], 'c-1');
      expect(fila['forma'], 'SINPE');
      expect(fila['monto'], 15000);
      expect(fila['referencia'], 'REF-9');
      expect(fila['dia_contable'], '2026-09-04');
      expect(fila['efectivo_entregado'], isNull);
      expect(fila['usuario_id'], 'u-rafael');
    });

    test('lo cobrado de más se guarda y se lee igual', () async {
      await ejecutor.en((UnidadDeTrabajo uow) => cuentas.abrir(
            CuentaPorCobrar.rehidratada(
              id: 'c-1',
              documentoId: 'doc-c-1',
              clienteId: 'id-cliente',
              montoOriginal: Colones.de(45000),
              saldo: Colones.cero,
              cobradoDeMas: Colones.de(3000),
              estado: EstadoDeCuenta.saldada,
            ),
            uow,
          ));

      expect((await cuentas.cuentaDeFactura('doc-c-1'))!.abonado, Colones.de(48000));
    });

    test('dice quién pagó aunque la cuenta pase después a otro cliente', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);

      await aplicar(abono(cuentaId: 'c-1', monto: 15000));
      await db.update('cuentas_por_cobrar', <String, Object?>{'cliente_id': 'id-otro'});

      expect((await db.query('abonos')).single['cliente_id'], 'id-cliente');
    });

    test('el instante persistido se lee igual, con ==', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);

      await aplicar(abono(cuentaId: 'c-1', monto: 15000));

      final Map<String, Object?> fila = (await db.query('abonos')).single;
      expect(MarcaDeTiempo.aFechaObligatoria(fila['fecha_hora']!), _cuando);
    });

    test('en efectivo guarda lo que el cliente entregó, aparte del monto', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);

      await aplicar(abono(cuentaId: 'c-1', monto: 15000, entregado: 20000));

      final Map<String, Object?> fila = (await db.query('abonos')).single;
      expect(fila['monto'], 15000, reason: 'lo que baja la deuda');
      expect(fila['efectivo_entregado'], 20000, reason: 'lo que puso en la mano');
      expect(fila['forma'], 'EFECTIVO');
    });

    test('el saldo de la cuenta baja en la misma transacción', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);

      await aplicar(abono(cuentaId: 'c-1', monto: 15000));

      expect((await cuentas.cuentaDeFactura('doc-c-1'))!.saldo, Colones.de(30000));
      expect(await cuentas.saldoDe('id-cliente'), Colones.de(30000));
    });

    test('el abono que salda deja SALDADA y sale del saldo del cliente', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);

      await aplicar(abono(cuentaId: 'c-1', monto: 45000));

      expect((await db.query('cuentas_por_cobrar')).single['estado'], 'SALDADA');
      expect(
        await cuentas.saldoDe('id-cliente'),
        Colones.cero,
        reason: 'El aviso del requisito no puede seguir apareciendo sobre quien terminó de pagar. La '
            'consulta de la historia filtra por ABIERTA, y ésta es la primera historia que produce '
            'una fila que no lo está: hasta hoy ese filtro acertaba por lo que no existía.',
      );
    });

    test('si la transacción no confirma, no queda el abono ni baja el saldo', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);
      final CuentaPorCobrar antes = (await cuentas.cuentaDeFactura('doc-c-1'))!;
      final Abono a = abono(cuentaId: 'c-1', monto: 15000);

      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) async {
          await cuentas.registrarAbono(a, antes.abonar(a), uow);
          throw StateError('algo falla después de escribir');
        }),
        throwsA(isA<StateError>()),
      );

      expect(await db.query('abonos'), isEmpty);
      expect((await cuentas.cuentaDeFactura('doc-c-1'))!.saldo, Colones.de(45000));
    });

    test('dos abonos sobre la misma cuenta conviven', () async {
      await sembrar(id: 'c-1', clienteId: 'id-cliente', saldo: 45000);

      await aplicar(abono(cuentaId: 'c-1', monto: 15000));
      await aplicar(abono(cuentaId: 'c-1', monto: 10000, id: 'ab-2'));

      expect(await db.query('abonos'), hasLength(2));
      expect((await cuentas.cuentaDeFactura('doc-c-1'))!.saldo, Colones.de(20000));
    });
  });

  group('las dos escrituras que cuentan filas', () {
    Abono abonoDe(String id, int monto) => Abono(
          pago: PagoElectronico(
            id: id,
            monto: Colones.de(monto),
            fechaHora: _cuando,
            canal: CanalElectronico.sinpe,
          ),
          cuentaId: 'c-1',
          diaContable: DiaContable.deTexto('2026-09-04'),
          usuarioId: 'u-rafael',
        );

    Future<CuentaPorCobrar> leer(String id) async => (await cuentas.cuentaDeFactura('doc-$id'))!;

    Future<Map<String, Object?>> fila(String id) async => (await db.query(
          'cuentas_por_cobrar',
          where: 'id = ?',
          whereArgs: <Object?>[id],
        ))
            .single;

    test('anular escribe ANULADA y deja el saldo y lo fiado como estaban', () async {
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000, montoOriginal: 45000);
      final CuentaPorCobrar anulada = (await leer('c-1')).anular();

      await ejecutor.en((UnidadDeTrabajo uow) => cuentas.anular(anulada, uow));

      final Map<String, Object?> f = await fila('c-1');
      expect(f['estado'], 'ANULADA');
      expect(f['saldo'], 30000);
      expect(f['monto_original'], 45000);
    });

    test('anular sobre un saldo que cambió en la base lanza CuentaQueCambio y no escribe', () async {
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000, montoOriginal: 45000);
      final CuentaPorCobrar anulada = (await leer('c-1')).anular();
      await db.update(
        'cuentas_por_cobrar',
        <String, Object?>{'saldo': 25000},
        where: 'id = ?',
        whereArgs: <Object?>['c-1'],
      );

      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) => cuentas.anular(anulada, uow)),
        throwsA(isA<CuentaQueCambio>().having(
          (CuentaQueCambio e) => e.cuentaId,
          'nombra la cuenta',
          'c-1',
        )),
      );
      expect((await fila('c-1'))['estado'], 'ABIERTA');
    });

    test('una cuenta ya anulada no se vuelve a anular: CuentaQueCambio', () async {
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000, estado: 'ANULADA');
      final CuentaPorCobrar anulada = (await leer('c-1')).anular();

      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) => cuentas.anular(anulada, uow)),
        throwsA(isA<CuentaQueCambio>()),
      );
    });

    test('dos abonos que leyeron el mismo saldo: entra uno solo y el saldo cuadra', () async {
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 45000);
      final CuentaPorCobrar primera = await leer('c-1');
      final CuentaPorCobrar segunda = await leer('c-1');
      final Abono uno = abonoDe('ab-1', 15000);
      final Abono dos = abonoDe('ab-2', 10000);

      await ejecutor.en(
          (UnidadDeTrabajo uow) => cuentas.registrarAbono(uno, primera.abonar(uno), uow));
      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) => cuentas.registrarAbono(dos, segunda.abonar(dos), uow)),
        throwsA(isA<CuentaQueCambio>()),
      );

      expect((await db.query('abonos')).single['id'], 'ab-1');
      expect((await fila('c-1'))['saldo'], 30000);
    });

    test('registrarAbono sobre una cuenta ya anulada en la base: CuentaQueCambio, sin abono', () async {
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 45000);
      final CuentaPorCobrar antes = await leer('c-1');
      final Abono a = Abono(
        pago: PagoElectronico(
          id: 'ab-1',
          monto: Colones.de(15000),
          fechaHora: _cuando,
          canal: CanalElectronico.sinpe,
        ),
        cuentaId: 'c-1',
        diaContable: DiaContable.deTexto('2026-09-04'),
        usuarioId: 'u-rafael',
      );
      final CuentaPorCobrar despues = antes.abonar(a);
      await db.update(
        'cuentas_por_cobrar',
        <String, Object?>{'estado': 'ANULADA'},
        where: 'id = ?',
        whereArgs: <Object?>['c-1'],
      );

      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) => cuentas.registrarAbono(a, despues, uow)),
        throwsA(isA<CuentaQueCambio>()),
      );
      expect(await db.query('abonos'), isEmpty, reason: 'La transacción se deshace entera.');
      final Map<String, Object?> f = await fila('c-1');
      expect(f['estado'], 'ANULADA');
      expect(f['saldo'], 45000);
    });
  });

  group('quienesDeben', () {
    /// Registra un cliente, que es lo que el `JOIN` necesita para dar nombre y código.
    Future<void> cliente(String id, int codigo, String nombre) => db.insert(
          'clientes',
          <String, Object?>{
            'id': id,
            'codigo': codigo,
            'nombre': nombre,
            'creado_en': _cuando.millisecondsSinceEpoch,
          },
        );

    test('sin cuentas abiertas devuelve la lista vacía, no un nulo', () async {
      expect(await cuentas.quienesDeben(), isEmpty);
    });

    test('un cliente con varias cuentas sale UNA vez, con la suma', () async {
      await cliente('id-ana', 8000, 'Ana Pérez');
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000);
      await sembrar(id: 'c-2', clienteId: 'id-ana', saldo: 15000);

      final List<DeudaDeCliente> deudores = await cuentas.quienesDeben();

      expect(deudores, hasLength(1));
      expect(deudores.single.saldo, Colones.de(45000));
      expect(deudores.single.cuentas, 2);
    });

    test('ordena de mayor a menor deuda', () async {
      await cliente('id-ana', 8000, 'Ana Pérez');
      await cliente('id-bea', 8001, 'Bea Mora');
      await cliente('id-caro', 8002, 'Caro Ruiz');
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000);
      await sembrar(id: 'c-2', clienteId: 'id-bea', saldo: 90000);
      await sembrar(id: 'c-3', clienteId: 'id-caro', saldo: 5000);

      final List<DeudaDeCliente> deudores = await cuentas.quienesDeben();

      expect(
        deudores.map((DeudaDeCliente d) => d.nombre).toList(),
        <String>['Bea Mora', 'Ana Pérez', 'Caro Ruiz'],
        reason: 'La narrativa dice «para saber a quién cobrarle primero», así que el orden ES el '
            'criterio y no una comodidad.',
      );
    });

    test('dos deudas iguales se desempatan por nombre, y no al azar', () async {
      await cliente('id-zoe', 8003, 'Zoe Vargas');
      await cliente('id-ana', 8000, 'Ana Pérez');
      await sembrar(id: 'c-1', clienteId: 'id-zoe', saldo: 20000);
      await sembrar(id: 'c-2', clienteId: 'id-ana', saldo: 20000);

      expect(
        (await cuentas.quienesDeben()).map((DeudaDeCliente d) => d.nombre).toList(),
        <String>['Ana Pérez', 'Zoe Vargas'],
      );
    });

    test('trae el nombre y el código, no el identificador', () async {
      await cliente('id-ana', 8000, 'Ana Pérez');
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000);

      final DeudaDeCliente d = (await cuentas.quienesDeben()).single;

      expect(d.nombre, 'Ana Pérez');
      expect(d.codigo.presentado, '8000');
      expect(d.clienteId, 'id-ana');
    });

    test('una cuenta SALDADA no entra ni en el saldo ni en el conteo', () async {
      await cliente('id-ana', 8000, 'Ana Pérez');
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000);
      await sembrar(id: 'c-2', clienteId: 'id-ana', saldo: 0, montoOriginal: 20000,
          estado: 'SALDADA');

      final DeudaDeCliente d = (await cuentas.quienesDeben()).single;

      expect(d.saldo, Colones.de(30000));
      expect(d.cuentas, 1, reason: 'Contarla diría que debe dos facturas cuando debe una.');
    });

    test('un cliente con TODAS sus cuentas saldadas no aparece', () async {
      await cliente('id-ana', 8000, 'Ana Pérez');
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 0, montoOriginal: 20000,
          estado: 'SALDADA');

      expect(await cuentas.quienesDeben(), isEmpty);
    });

    test('una cuenta ANULADA no entra en «Quién me debe»', () async {
      await cliente('id-ana', 8000, 'Ana Pérez');
      await cliente('id-bea', 8001, 'Beatriz Mora');
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000);
      await sembrar(id: 'c-2', clienteId: 'id-ana', saldo: 12000, montoOriginal: 20000,
          estado: 'ANULADA');
      await sembrar(id: 'c-3', clienteId: 'id-bea', saldo: 5000, estado: 'ANULADA');

      final DeudaDeCliente d = (await cuentas.quienesDeben()).single;

      expect(d.clienteId, 'id-ana',
          reason: 'Quien solo tenía una cuenta anulada no le debe nada al negocio.');
      expect(d.saldo, Colones.de(30000));
      expect(d.cuentas, 1);
    });

    test('`cuentas` cuenta facturas y no abonos', () async {
      await cliente('id-ana', 8000, 'Ana Pérez');
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000, montoOriginal: 45000);
      for (int i = 0; i < 3; i++) {
        await db.insert('abonos', <String, Object?>{
          'id': 'ab-$i',
          'cuenta_id': 'c-1',
          'forma': 'SINPE',
          'monto': 5000,
          'fecha_hora': _cuando.millisecondsSinceEpoch + i,
          'dia_contable': '2026-09-04',
        });
      }

      expect((await cuentas.quienesDeben()).single.cuentas, 1);
    });
  });

  group('deudaDe', () {
    Future<void> factura(String id, int numero, {String cliente = 'id-ana'}) => db.insert(
          'documentos',
          <String, Object?>{
            'id': id,
            'tipo': 'FACTURA',

            'serie': 'factura',
            'numero': numero,
            'cliente_id': cliente,
            'usuario_id': 'u-1',
            'dispositivo_id': 'd-1',
            'fecha_hora': _cuando.millisecondsSinceEpoch + numero,
            'dia_contable': '2026-09-04',
            'subtotal': 30000,
            'tipo_desc_total': 'NINGUNO',
            'valor_desc_total': 0,
            'monto_desc_total': 0,
            'total': 30000,
            'estado': 'FIADA',
          },
        );

    /// [usuarioId] queda nulo por omisión a propósito.
    Future<void> abono(
      String id,
      String cuentaId,
      int monto,
      int desplazamiento, {
      String? usuarioId,
    }) =>
        db.insert(
          'abonos',
          <String, Object?>{
            'id': id,
            'cuenta_id': cuentaId,
            'forma': 'SINPE',
            'monto': monto,
            'referencia': 'REF-$id',
            'fecha_hora': _cuando.millisecondsSinceEpoch + desplazamiento,
            'dia_contable': '2026-09-04',
            'usuario_id': usuarioId,
          },
        );

    test('un cliente sin deuda devuelve la lista vacía', () async {
      expect(await cuentas.deudaDe('id-ana'), isEmpty);
    });

    test('trae las facturas que componen la deuda, con su número', () async {
      await factura('doc-c-1', 8001);
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000, montoOriginal: 45000);

      final CuentaDeLaDeuda c = (await cuentas.deudaDe('id-ana')).single;

      expect(c.numero.presentado, 'F-8001');
      expect(c.facturaId, 'doc-c-1', reason: 'es sobre lo que se registra el abono');
      expect(c.montoOriginal, Colones.de(45000));
      expect(c.saldo, Colones.de(30000));
      expect(c.abonado, Colones.de(15000));
    });

    test('cada cuenta lleva sus abonos, y no los de otra', () async {
      await factura('doc-c-1', 8001);
      await factura('doc-c-2', 8002);
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000, montoOriginal: 45000);
      await sembrar(id: 'c-2', clienteId: 'id-ana', saldo: 10000, montoOriginal: 10000);
      await abono('ab-1', 'c-1', 15000, 10);

      final List<CuentaDeLaDeuda> deuda = await cuentas.deudaDe('id-ana');
      final CuentaDeLaDeuda conAbono =
          deuda.firstWhere((CuentaDeLaDeuda c) => c.cuentaId == 'c-1');
      final CuentaDeLaDeuda sinAbono =
          deuda.firstWhere((CuentaDeLaDeuda c) => c.cuentaId == 'c-2');

      expect(conAbono.abonos.single.monto, Colones.de(15000));
      expect(sinAbono.abonos, isEmpty, reason: 'Una cuenta sin abonos trae la lista vacía.');
    });

    test('los abonos vienen del más reciente al más viejo', () async {
      await factura('doc-c-1', 8001);
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 20000, montoOriginal: 45000);
      await abono('viejo', 'c-1', 10000, 10);
      await abono('nuevo', 'c-1', 15000, 99);

      expect(
        (await cuentas.deudaDe('id-ana')).single.abonos.map((Abono a) => a.id).toList(),
        <String>['nuevo', 'viejo'],
      );
    });

    test('abonosDe · los de esa factura, del más viejo al más nuevo', () async {
      await factura('doc-c-1', 8001);
      await factura('doc-c-2', 8002);
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 20000, montoOriginal: 45000);
      await sembrar(id: 'c-2', clienteId: 'id-ana', saldo: 10000, montoOriginal: 20000);
      await abono('nuevo', 'c-1', 15000, 99);
      await abono('viejo', 'c-1', 10000, 10);
      await abono('de-la-otra', 'c-2', 10000, 50);

      expect(
        (await cuentas.abonosDe('doc-c-1')).map((Abono a) => (a.id, a.monto)),
        <(String, Colones)>[('viejo', Colones.de(10000)), ('nuevo', Colones.de(15000))],
      );
    });

    test('abonosDe · también los de una cuenta saldada, y ninguno si no hay cuenta',
        () async {
      await factura('doc-c-1', 8001);
      await sembrar(
          id: 'c-1', clienteId: 'id-ana', saldo: 0, montoOriginal: 45000, estado: 'SALDADA');
      await abono('ab-1', 'c-1', 45000, 10);

      expect((await cuentas.abonosDe('doc-c-1')).single.id, 'ab-1');
      expect(await cuentas.abonosDe('doc-de-contado'), isEmpty);
    });

    test('el abono se rehidrata entero: forma, referencia e instante', () async {
      await factura('doc-c-1', 8001);
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000, montoOriginal: 45000);
      await abono('ab-1', 'c-1', 15000, 0);

      final Abono a = (await cuentas.deudaDe('id-ana')).single.abonos.single;

      expect(a.forma, FormaDePago.sinpe);
      expect((a.pago as PagoElectronico).referencia, 'REF-ab-1');
      expect(a.fechaHora, _cuando, reason: 'con ==, nunca con isAfter');
    });

    test('un abono en efectivo se rehidrata con lo que el cliente entregó', () async {
      await factura('doc-c-1', 8001);
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000, montoOriginal: 45000);
      await db.insert('abonos', <String, Object?>{
        'id': 'ab-efectivo',
        'cuenta_id': 'c-1',
        'forma': 'EFECTIVO',
        'monto': 15000,
        'efectivo_entregado': 20000,
        'fecha_hora': _cuando.millisecondsSinceEpoch,
        'dia_contable': '2026-09-04',
      });

      final Abono a = (await cuentas.deudaDe('id-ana')).single.abonos.single;

      expect(a.forma, FormaDePago.efectivo);
      expect(a.monto, Colones.de(15000));
      expect(
        (a.pago as PagoEfectivo).vuelto,
        Colones.de(5000),
        reason: 'Lo que baja la deuda son ₡15 000 y el cliente puso ₡20 000: el vuelto es del '
            'pago y no de la cuenta, y se pierde si la rehidratación no lo trae.',
      );
    });

    test('el abono rehidratado trae quién lo recibió', () async {
      await factura('doc-c-1', 8001);
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000, montoOriginal: 45000);
      await abono('ab-1', 'c-1', 15000, 10, usuarioId: 'u-rafael');

      expect((await cuentas.deudaDe('id-ana')).single.abonos.single.usuarioId, 'u-rafael');
    });

    test('un abono anterior a la versión 12 se lee sin autor y no revienta', () async {
      await factura('doc-c-1', 8001);
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000, montoOriginal: 45000);
      await abono('ab-1', 'c-1', 15000, 10);

      final Abono a = (await cuentas.deudaDe('id-ana')).single.abonos.single;

      expect(a.usuarioId, isNull);
      expect(
        a.monto,
        Colones.de(15000),
        reason: 'Y el resto se lee normal: que falte el autor no invalida el abono.',
      );
    });

    test('no trae las cuentas de otro cliente', () async {
      await factura('doc-c-1', 8001);
      await factura('doc-c-2', 8002, cliente: 'id-bea');
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000);
      await sembrar(id: 'c-2', clienteId: 'id-bea', saldo: 90000);

      expect((await cuentas.deudaDe('id-ana')).single.cuentaId, 'c-1');
    });

    test('las cuentas saldadas tampoco entran en el detalle', () async {
      await factura('doc-c-1', 8001);
      await factura('doc-c-2', 8002);
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000);
      await sembrar(id: 'c-2', clienteId: 'id-ana', saldo: 0, montoOriginal: 20000,
          estado: 'SALDADA');

      expect((await cuentas.deudaDe('id-ana')).single.cuentaId, 'c-1');
    });

    test('las cuentas anuladas tampoco entran en el detalle', () async {
      await factura('doc-c-1', 8001);
      await factura('doc-c-2', 8002);
      await sembrar(id: 'c-1', clienteId: 'id-ana', saldo: 30000);
      await sembrar(id: 'c-2', clienteId: 'id-ana', saldo: 12000, montoOriginal: 20000,
          estado: 'ANULADA');

      expect((await cuentas.deudaDe('id-ana')).single.cuentaId, 'c-1');
    });

    test('dos consultas y no N+1, con tres cuentas y cinco abonos', () async {
      for (int i = 1; i <= 3; i++) {
        await factura('doc-c-$i', 8000 + i);
        await sembrar(id: 'c-$i', clienteId: 'id-ana', saldo: 10000, montoOriginal: 30000);
      }
      for (int i = 0; i < 5; i++) {
        await abono('ab-$i', 'c-${(i % 3) + 1}', 4000, i);
      }

      final _BaseQueCuenta contadora = _BaseQueCuenta(db);
      final List<CuentaDeLaDeuda> deuda =
          await RepositorioCuentasPorCobrarSqlite(contadora).deudaDe('id-ana');

      expect(deuda, hasLength(3), reason: 'si no trae todo, el conteo no dice nada');
      expect(contadora.consultas, 2);
    });
  });
}

/// Cuenta las consultas que se le hacen, sin cambiar lo que devuelven.
class _BaseQueCuenta implements Database {
  _BaseQueCuenta(this._real);

  final Database _real;
  int consultas = 0;

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql, [List<Object?>? args]) {
    consultas++;
    return _real.rawQuery(sql, args);
  }

  /// Todo lo demás va a la base real.
  @override
  dynamic noSuchMethod(Invocation invocation) => Function.apply(
        // ignore: avoid_dynamic_calls
        (_real as dynamic).noSuchMethod,
        <Object?>[invocation],
      );
}
