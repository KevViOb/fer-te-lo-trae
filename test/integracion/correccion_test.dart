@Timeout(Duration(seconds: 30))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/pdf/generador_pdf_impreso.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/registro_de_ventas_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_clientes_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_cuentas_por_cobrar_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_de_correcciones_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_documentos_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/versiones_previas.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/anular_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/corregir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/producir_papel.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_abono.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/correccion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';
import 'package:fertelotrae/nucleo/dominio/caja/venta_exportada.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/version_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_envio.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/cambios_del_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';

/// Con milisegundos, para que el `==` compruebe el viaje por `MarcaDeTiempo`.
final DateTime _momento = DateTime.utc(2026, 12, 23, 16, 45, 12, 345);

late Directory _carpeta;

/// Con [aparte], por una conexión propia, como la abre otra ventana de la aplicación.
Future<Database> _abrirEn(int version, {String archivo = 'base.db', bool aparte = false}) =>
    databaseFactoryFfi.openDatabase(
      '${_carpeta.path}/$archivo',
      options: OpenDatabaseOptions(
        version: version,
        onCreate: Esquema.crear,
        onUpgrade: Esquema.migrar,
        singleInstance: !aparte,
      ),
    );

Future<List<String>> _columnas(Database db, String tabla) async =>
    (await db.rawQuery('PRAGMA table_info($tabla)'))
        .map((Map<String, Object?> f) => f['name']! as String)
        .toList();

LineaProducto _producto(String id, int precio, {int orden = 1, String descripcion = 'Tenis'}) =>
    LineaProducto(
      id: id,
      orden: orden,
      descripcion: descripcion,
      cantidad: 1,
      precioUnitario: Colones.de(precio),
      descuento: const SinDescuento(),
      talla: '38',
    );

PagoEfectivo _efectivo(String id, int monto) => PagoEfectivo(
      id: id,
      monto: Colones.de(monto),
      fechaHora: DateTime.utc(2026, 9, 6, 15),
      efectivoEntregado: Colones.de(monto),
    );

/// 45 000 pagados en efectivo, del 6 de setiembre.
Factura _facturaDe(
  String id, {
  int numero = 8001,
  int total = 45000,
  int? pagado,
  String? clienteId,
}) {
  final int monto = pagado ?? total;
  return Factura(
    id: id,
    numero: NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: numero),
    fechaHora: DateTime.utc(2026, 9, 6, 15, 30),
    diaContable: DiaContable.deTexto('2026-09-06'),
    clienteId: clienteId,
    usuarioId: 'id-gab',
    dispositivoId: 'eq-1',
    lineas: <LineaDocumento>[_producto('l-$id', total)],
    descuentoTotal: const SinDescuento(),
    estado: monto < total ? EstadoDeFactura.fiada : EstadoDeFactura.pagada,
    pagos: <Pago>[if (monto > 0) _efectivo('p-$id', monto)],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  setUp(() async => _carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba'));
  tearDown(() async => _carpeta.delete(recursive: true));

  group('la versión 16 del esquema', () {
    /// Lo que un negocio en marcha tiene en la versión 15.
    Future<void> sembrarEnLaQuince(Database db) async {
      for (final (String id, int numero, String estado) in <(String, int, String)>[
        ('f-1', 8001, 'PAGADA'),
        ('f-2', 8002, 'FIADA'),
        ('f-3', 8003, 'ANULADA'),
      ]) {
        await db.insert('documentos', <String, Object?>{
          'id': id,
          'tipo': 'FACTURA',
          'serie': 'factura',
          'numero': numero,
          'cliente_id': id == 'f-2' ? 'c-1' : null,
          'usuario_id': 'id-gab',
          'dispositivo_id': 'eq-1',
          'fecha_hora': 1757000000000,
          'dia_contable': '2026-09-06',
          'estado': estado,
          'subtotal': 45000,
          'tipo_desc_total': 'NINGUNO',
          'valor_desc_total': 0,
          'monto_desc_total': 0,
          'total': 45000,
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
      await db.insert('pagos', <String, Object?>{
        'id': 'p-1',
        'documento_id': 'f-1',
        'orden': 1,
        'forma': 'EFECTIVO',
        'monto': 45000,
        'efectivo_entregado': 50000,
        'fecha_hora': 1757000000000,
      });
      await db.insert('cuentas_por_cobrar', <String, Object?>{
        'id': 'k-2',
        'documento_id': 'f-2',
        'cliente_id': 'c-1',
        'monto_original': 45000,
        'saldo': 30000,
        'estado': 'ABIERTA',
      });
      await db.insert('abonos', <String, Object?>{
        'id': 'a-1',
        'cuenta_id': 'k-2',
        'forma': 'SINPE',
        'monto': 15000,
        'fecha_hora': 1757100000000,
        'dia_contable': '2026-09-07',
        'usuario_id': 'id-rafael',
      });
      await db.insert('anulaciones', <String, Object?>{
        'id': 'an-3',
        'documento_id': 'f-3',
        'usuario_id': 'id-rafael',
        'motivo': 'Se registró dos veces',
        'fecha_hora': 1757200000000,
      });
      await db.insert('bitacora', <String, Object?>{
        'id': 'as-1',
        'momento': 1757200000000,
        'autor_id': 'id-rafael',
        'tipo': 'factura.anulada',
        'detalle': 'Factura F-8003 anulada',
      });
    }

    test('llega desde la 15 sin cambiar una sola venta, fiada, abono ni anulación', () async {
      final Database quince = await _abrirEn(15);
      await sembrarEnLaQuince(quince);
      const List<String> tablas = <String>[
        'documentos',
        'lineas_documento',
        'pagos',
        'cuentas_por_cobrar',
        'abonos',
        'anulaciones',
        'bitacora',
      ];
      final Map<String, List<Map<String, Object?>>> antes = <String, List<Map<String, Object?>>>{
        for (final String tabla in tablas) tabla: await quince.query(tabla),
      };
      await quince.close();

      final Database dieciseis = await _abrirEn(16);
      addTearDown(dieciseis.close);

      expect(await dieciseis.getVersion(), 16);
      const Map<String, List<String>> nuevas = <String, List<String>>{
        'documentos': <String>['corregida_en'],
        'bitacora': <String>['valor_anterior', 'valor_nuevo'],
      };
      for (final String tabla in tablas) {
        final Map<String, Object?> agregadas = <String, Object?>{
          for (final String columna in nuevas[tabla] ?? const <String>[]) columna: null,
        };
        expect(
          await dieciseis.query(tabla),
          <Map<String, Object?>>[
            for (final Map<String, Object?> fila in antes[tabla]!)
              <String, Object?>{...fila, ...agregadas},
          ],
          reason: 'Cambió $tabla',
        );
      }

      final RepositorioDocumentosSqlite documentos = RepositorioDocumentosSqlite(dieciseis);
      for (final String id in <String>['f-1', 'f-2', 'f-3']) {
        final Factura factura = (await documentos.porId(id))!;
        expect(factura.total, Colones.de(45000));
        expect(factura.corregidaEn, isNull);
      }
    });

    test('crear(db, 15) sigue dando exactamente la versión 15', () async {
      final Database quince = await _abrirEn(15);
      addTearDown(quince.close);

      expect(await _columnas(quince, 'documentos'), isNot(contains('corregida_en')));
      expect(await _columnas(quince, 'bitacora'), isNot(contains('valor_anterior')));
      expect(await _columnas(quince, 'bitacora'), isNot(contains('valor_nuevo')));
      expect(
        await _columnas(quince, 'recuperacion'),
        isNotEmpty,
        reason: 'Y la tabla de la 15 sí tiene que estar: es exactamente la 15, no menos.',
      );
    });

    test('nueva y migrada desde la 15 dan las mismas columnas', () async {
      final Database nueva = await _abrirEn(16, archivo: 'nueva.db');
      addTearDown(nueva.close);
      await (await _abrirEn(15, archivo: 'vieja.db')).close();
      final Database migrada = await _abrirEn(16, archivo: 'vieja.db');
      addTearDown(migrada.close);

      for (final String tabla in <String>['documentos', 'bitacora']) {
        expect(await _columnas(migrada, tabla), await _columnas(nueva, tabla));
      }
      expect(await _columnas(migrada, 'documentos'), contains('corregida_en'));
    });
  });

  group('con la base abierta', () {
    late Database db;
    late RepositorioDocumentosSqlite documentos;
    late RepositorioCuentasPorCobrarSqlite cuentas;
    late EjecutorDeTransacciones ejecutor;
    const RepositorioDeCorreccionesSqlite correcciones = RepositorioDeCorreccionesSqlite();

    setUp(() async {
      db = await _abrirEn(Esquema.version);
      documentos = RepositorioDocumentosSqlite(db);
      cuentas = RepositorioCuentasPorCobrarSqlite(db);
      ejecutor = EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
    });
    tearDown(() async => db.close());

    /// Guarda [factura] y, si quedó fiada, su cuenta.
    Future<void> emitida(Factura factura) => ejecutor.en((UnidadDeTrabajo uow) async {
          await documentos.guardar(factura, uow);
          final int deuda = factura.total.monto -
              factura.pagos.fold<int>(0, (int s, Pago p) => s + p.monto.monto);
          if (deuda > 0) {
            await cuentas.abrir(
              CuentaPorCobrar(
                id: 'k-${factura.id}',
                documentoId: factura.id,
                clienteId: factura.clienteId!,
                montoOriginal: Colones.de(deuda),
              ),
              uow,
            );
          }
        });

    /// Todo lo que una corrección puede tocar, para comparar antes y después.
    Future<Map<String, Object?>> foto() async => <String, Object?>{
          for (final String tabla in <String>[
            'documentos',
            'lineas_documento',
            'pagos',
            'cuentas_por_cobrar',
            'abonos',
            'anulaciones',
            'bitacora',
          ])
            tabla: await db.query(tabla, orderBy: 'id'),
        };

    /// La misma factura con dos líneas, 20 % menos y pagada mitad en SINPE.
    Factura corregida(
      Factura factura, {
      EstadoDeFactura estado = EstadoDeFactura.pagada,
      List<Pago>? pagos,
      String? clienteId = 'c-2',
    }) =>
        factura.corregida(
          clienteId: clienteId,
          lineas: <LineaDocumento>[
            _producto('l-nueva', 45000, descripcion: 'Bolso'),
            LineaEnvio(
              id: 'l-envio',
              orden: 2,
              monto: Colones.de(5000),
              descuento: const SinDescuento(),
            ),
          ],
          descuentoTotal: DescuentoPorcentaje(20),
          pagos: pagos ??
              <Pago>[
                _efectivo('p-nuevo', 10000),
                PagoElectronico(
                  id: 'p-sinpe',
                  monto: Colones.de(30000),
                  fechaHora: DateTime.utc(2026, 9, 6, 15),
                  canal: CanalElectronico.sinpe,
                  referencia: '12345',
                ),
              ],
          estado: estado,
          corregidaEn: _momento,
        );

    test('la bitácora guarda los valores anterior y nuevo, y nulos si no los hay', () async {
      final BitacoraSqlite bitacora = BitacoraSqlite(db);
      await bitacora.asentar(AsientoBitacora(
        id: 'as-1',
        momento: _momento,
        tipo: AsientoDeCorreccion.facturaCorregida,
        detalle: 'x',
        valorAnterior: 'antes',
        valorNuevo: 'después',
      ));
      await bitacora.asentar(AsientoBitacora(
        id: 'as-2',
        momento: _momento,
        tipo: AsientoDeSeguridad.sesionIniciada,
        detalle: 'x',
      ));

      final List<Map<String, Object?>> filas = await db.query('bitacora', orderBy: 'id');
      expect(filas.first['valor_anterior'], 'antes');
      expect(filas.first['valor_nuevo'], 'después');
      expect(filas.last['valor_anterior'], isNull);
      expect(filas.last['valor_nuevo'], isNull);
    });

    group('RepositorioDeCorrecciones.corregir', () {
      test('reemplaza cliente, líneas, descuento, pagos y totales, y nada más', () async {
        final Factura original = _facturaDe('f-1');
        await emitida(original);
        await emitida(_facturaDe('f-2', numero: 8002));

        await ejecutor.en((UnidadDeTrabajo uow) => correcciones.corregir(
              leida: original,
              corregida: corregida(original),
              cuenta: null,
              uow: uow,
            ));

        final Factura leida = (await documentos.porId('f-1'))!;
        expect(leida.clienteId, 'c-2');
        expect(leida.lineas.map((LineaDocumento l) => l.descripcion),
            <String>['Bolso', 'Envío a domicilio']);
        expect(leida.descuentoTotal, DescuentoPorcentaje(20));
        expect(leida.total, Colones.de(40000));
        expect(leida.pagos.map((Pago p) => p.monto),
            <Colones>[Colones.de(10000), Colones.de(30000)]);
        expect((leida.pagos.last as PagoElectronico).referencia, '12345');
        expect(leida.corregidaEn, _momento, reason: 'El instante se lee igual, con ==.');

        final Map<String, Object?> fila =
            (await db.query('documentos', where: "id = 'f-1'")).single;
        expect(fila['subtotal'], 50000);
        expect(fila['tipo_desc_total'], 'PORCENTAJE');
        expect(fila['valor_desc_total'], 20);
        expect(fila['monto_desc_total'], 10000);
        expect(fila['total'], 40000);

        expect(fila['numero'], 8001);
        expect(fila['fecha_hora'], original.fechaHora.millisecondsSinceEpoch);
        expect(fila['dia_contable'], '2026-09-06');
        expect(fila['usuario_id'], 'id-gab');

        final Factura otra = (await documentos.porId('f-2'))!;
        expect(otra.total, Colones.de(45000), reason: 'La factura de al lado no se toca.');
        expect(otra.lineas, hasLength(1));
        expect(otra.pagos, hasLength(1));
      });

      test('ajusta la cuenta por cobrar en la misma llamada', () async {
        final Factura original = _facturaDe('f-1', pagado: 0, clienteId: 'c-1');
        await emitida(original);
        final CuentaPorCobrar cuenta = (await cuentas.cuentaDeFactura('f-1'))!;

        await ejecutor.en((UnidadDeTrabajo uow) => correcciones.corregir(
              leida: original,
              corregida: corregida(
                original,
                estado: EstadoDeFactura.fiada,
                pagos: const <Pago>[],
              ),
              cuenta: (
                leida: cuenta,
                corregida: cuenta.corregir(montoOriginal: Colones.de(40000), clienteId: 'c-2'),
              ),
              uow: uow,
            ));

        final CuentaPorCobrar despues = (await cuentas.cuentaDeFactura('f-1'))!;
        expect(despues.id, 'k-f-1');
        expect(despues.clienteId, 'c-2');
        expect(despues.montoOriginal, Colones.de(40000));
        expect(despues.saldo, Colones.de(40000));
        expect(despues.estado, EstadoDeCuenta.abierta);
      });

      test('una factura que cambió desde que se leyó no se pisa', () async {
        final Factura leida = _facturaDe('f-1');
        await emitida(leida);
        final Map<String, Map<String, Object?>> cambios = <String, Map<String, Object?>>{
          'se anuló': <String, Object?>{'estado': 'ANULADA'},
          'cambió su total': <String, Object?>{'total': 44000},
          'se corrigió al mismo total': <String, Object?>{'corregida_en': 1757000000000},
        };

        for (final MapEntry<String, Map<String, Object?>> cambio in cambios.entries) {
          final Map<String, Object?> como =
              Map<String, Object?>.of((await db.query('documentos')).single);
          await db.update('documentos', cambio.value);
          final Map<String, Object?> antes = await foto();

          await expectLater(
            ejecutor.en((UnidadDeTrabajo uow) => correcciones.corregir(
                  leida: leida,
                  corregida: corregida(leida),
                  cuenta: null,
                  uow: uow,
                )),
            throwsA(isA<FacturaQueCambio>()
                .having((FacturaQueCambio e) => e.facturaId, 'cuál', 'f-1')),
            reason: 'Se corrigió igual aunque la factura ${cambio.key}',
          );
          expect(await foto(), antes, reason: 'La factura ${cambio.key} y quedó algo escrito');
          await db.update('documentos', como);
        }
      });

      test('la segunda corrección sí entra, y otra con la lectura vieja no', () async {
        final Factura original = _facturaDe('f-1');
        await emitida(original);
        Future<void> guardar(Factura leida, DateTime cuando) =>
            ejecutor.en((UnidadDeTrabajo uow) => correcciones.corregir(
                  leida: leida,
                  corregida: leida.corregida(
                    clienteId: null,
                    lineas: <LineaDocumento>[_producto('l-x', 45000, descripcion: 'Bolso')],
                    descuentoTotal: const SinDescuento(),
                    pagos: original.pagos,
                    estado: EstadoDeFactura.pagada,
                    corregidaEn: cuando,
                  ),
                  cuenta: null,
                  uow: uow,
                ));
        final DateTime despues = _momento.add(const Duration(days: 1));

        await guardar(original, _momento);
        final Factura primera = (await documentos.porId('f-1'))!;
        await guardar(primera, despues);

        expect((await documentos.porId('f-1'))!.corregidaEn, despues);
        await expectLater(
          guardar(primera, despues.add(const Duration(days: 1))),
          throwsA(isA<FacturaQueCambio>()),
          reason: 'Mismo estado y mismo total: solo la fecha dice que ya es otra.',
        );
      });

      test('una cuenta que cambió desde que se leyó deshace también la factura', () async {
        final Factura original = _facturaDe('f-1', pagado: 0, clienteId: 'c-1');
        await emitida(original);
        final CuentaPorCobrar leida = (await cuentas.cuentaDeFactura('f-1'))!;
        final Map<String, Map<String, Object?>> cambios = <String, Map<String, Object?>>{
          'entró un abono': <String, Object?>{'saldo': 44000},
          'cambió lo fiado': <String, Object?>{'monto_original': 46000},
          'se anuló': <String, Object?>{'estado': 'ANULADA'},
          'se cobró de más en el otro equipo': <String, Object?>{'cobrado_de_mas': 1000},
        };

        for (final MapEntry<String, Map<String, Object?>> cambio in cambios.entries) {
          final Map<String, Object?> como =
              Map<String, Object?>.of((await db.query('cuentas_por_cobrar')).single);
          await db.update('cuentas_por_cobrar', cambio.value);
          final Map<String, Object?> antes = await foto();

          await expectLater(
            ejecutor.en((UnidadDeTrabajo uow) => correcciones.corregir(
                  leida: original,
                  corregida: corregida(
                    original,
                    estado: EstadoDeFactura.fiada,
                    pagos: const <Pago>[],
                    clienteId: 'c-1',
                  ),
                  cuenta: (
                    leida: leida,
                    corregida: leida.corregir(montoOriginal: Colones.de(40000), clienteId: 'c-1'),
                  ),
                  uow: uow,
                )),
            throwsA(isA<CuentaQueCambio>()),
            reason: 'Se corrigió igual aunque ${cambio.key}',
          );
          expect(await foto(), antes, reason: '${cambio.key} y quedó algo escrito');
          await db.update('cuentas_por_cobrar', como);
        }
      });
    });

    group('anular después de una corrección', () {
      Anulacion anulacion({Colones? monto}) => Anulacion(
            id: 'an-1',
            facturaId: 'f-1',
            usuarioId: 'id-rafael',
            motivo: MotivoDeAnulacion('Se registró dos veces'),
            fechaHora: _momento,
            montoPorDevolver: monto,
          );

      test('una lectura sin cuenta no anula una factura a la que le abrieron una', () async {
        await emitida(_facturaDe('f-1', pagado: 0, clienteId: 'c-1'));
        final Map<String, Object?> antes = await foto();

        await expectLater(
          ejecutor.en((UnidadDeTrabajo uow) => documentos.anular(anulacion(), uow)),
          throwsA(isA<FacturaQueCambio>()),
        );
        expect(await foto(), antes);
      });

      test('si lo fiado cambió, no se anula con la devolución vieja aunque el saldo coincida',
          () async {
        await emitida(_facturaDe('f-1', pagado: 0, clienteId: 'c-1'));
        final CuentaPorCobrar leida = (await cuentas.cuentaDeFactura('f-1'))!;
        await db.update('cuentas_por_cobrar', <String, Object?>{'monto_original': 50000});

        await expectLater(
          ejecutor.en((UnidadDeTrabajo uow) => cuentas.anular(leida.anular(), uow)),
          throwsA(isA<CuentaQueCambio>()),
        );
        expect((await db.query('cuentas_por_cobrar')).single['estado'], 'ABIERTA');
      });

      test('si lo cobrado de más cambió, no se anula con la devolución vieja', () async {
        await emitida(_facturaDe('f-1', pagado: 0, clienteId: 'c-1'));
        await db.update('cuentas_por_cobrar', <String, Object?>{'saldo': 0, 'estado': 'SALDADA'});
        final CuentaPorCobrar leida = (await cuentas.cuentaDeFactura('f-1'))!;
        await db.update('cuentas_por_cobrar', <String, Object?>{'cobrado_de_mas': 1000});

        await expectLater(
          ejecutor.en((UnidadDeTrabajo uow) => cuentas.anular(leida.anular(), uow)),
          throwsA(isA<CuentaQueCambio>()),
        );

        final CuentaPorCobrar alDia = (await cuentas.cuentaDeFactura('f-1'))!;
        await ejecutor.en((UnidadDeTrabajo uow) => cuentas.anular(alDia.anular(), uow));
        final CuentaPorCobrar anulada = (await cuentas.cuentaDeFactura('f-1'))!;
        expect(anulada.estado, EstadoDeCuenta.anulada);
        expect(anulada.abonado, Colones.de(46000));
      });
    });

    group('CorregirFactura contra SQLite real', () {
      const Sesion rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
      late GeneradorEnSecuencia identificadores;

      setUp(() async {
        identificadores = GeneradorEnSecuencia();
        for (final (String id, int codigo) in <(String, int)>[('c-1', 7), ('c-2', 8)]) {
          await db.insert('clientes', <String, Object?>{
            'id': id,
            'codigo': codigo,
            'nombre': 'Cliente $codigo',
            'creado_en': 0,
          });
        }
      });

      Future<Permiso> permisoDe(Accion accion) => ControlDeAcceso(
            repositorioUsuarios: RepositorioUsuariosEnMemoria(),
            segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
            bitacora: BitacoraEnMemoria(),
            reloj: RelojFijo(_momento),
            identificadores: GeneradorEnSecuencia(),
            autenticacion: Autenticacion(DerivadorFalso()),
          ).autorizar(rafael, accion);

      /// Corrige `f-1` dejándola en [total], con [pagado] en [forma] y el resto fiado, y con todo
      /// lo que haga falta confirmado.
      Future<void> corregir({
        required int total,
        required int pagado,
        String? clienteId,
        CanalElectronico? canal,
        String descripcion = 'Bolso',
        String motivo = 'Le cobré de más',
        Future<void> Function()? conElEditorAbierto,
        Future<void> Function()? justoAntes,
        DateTime? cuando,
        Database? ventana,
      }) async {
        final Database base = ventana ?? db;
        final RepositorioDocumentosSqlite documentos = RepositorioDocumentosSqlite(base);
        final RepositorioCuentasPorCobrarSqlite cuentas = RepositorioCuentasPorCobrarSqlite(base);
        final Factura actual = (await documentos.porId('f-1'))!;
        final CuentaPorCobrar? cuenta = await cuentas.cuentaDeFactura('f-1');
        final VersionDeFactura version = VersionDeFactura.de(actual, cuenta);
        final Colones fiado = cuenta?.montoOriginal ?? Colones.cero;
        final BorradorDeFactura borrador = BorradorDeFactura.desde(actual);
        while (borrador.lineas.isNotEmpty) {
          borrador.quitar(1);
        }
        borrador
          ..agregar(_producto(identificadores.nuevo(), total, descripcion: descripcion))
          ..clienteId = clienteId
          ..marcarFiada(fiada: pagado < total);
        if (pagado > 0) {
          borrador.agregarPago(canal == null
              ? _efectivo(identificadores.nuevo(), pagado)
              : PagoElectronico(
                  id: identificadores.nuevo(),
                  monto: Colones.de(pagado),
                  fechaHora: _momento,
                  canal: canal,
                ));
        }
        await conElEditorAbierto?.call();
        await CorregirFactura(
          documentos: documentos,
          cuentas: cuentas,
          correcciones: correcciones,
          clientes: RepositorioClientesSqlite(base),
          bitacora: BitacoraSqlite(base),
          ejecutor: EjecutorDeTransacciones(
            _MotorConIntruso(MotorTransaccionalSqlite(base), justoAntes),
          ),
          reloj: RelojFijo(cuando ?? _momento),
          identificadores: identificadores,
        ).ejecutar(
          permiso: await permisoDe(Accion.editarFacturaEmitida) as PermisoSensible,
          idUsuario: rafael.idUsuario,
          facturaId: 'f-1',
          version: version,
          borrador: borrador,
          motivo: motivo,
          confirmacion: ConfirmacionDeCorreccion(
            totalAnterior: actual.total,
            totalNuevo: Colones.de(total),
            cobro: cambiosDelCobro(
              pagosAntes: actual.pagos,
              fiadoAntes: fiado,
              pagosDespues: borrador.pagos,
              fiadoDespues: borrador.montoFiado,
            ),
            cliente: cambioDeCliente(actual.clienteId, borrador.clienteId),
          ),
          permisoDeFiado: await permisoDe(Accion.registrarVentaFiada) as PermisoSimple,
        );
      }

      Future<void> anular({Future<void> Function()? justoAntes}) async => AnularFactura(
            documentos: documentos,
            cuentas: cuentas,
            bitacora: BitacoraSqlite(db),
            ejecutor: EjecutorDeTransacciones(
              _MotorConIntruso(MotorTransaccionalSqlite(db), justoAntes),
            ),
            reloj: RelojFijo(_momento),
            identificadores: identificadores,
          ).ejecutar(
            permiso: await permisoDe(Accion.anularFactura) as PermisoSensible,
            idUsuario: rafael.idUsuario,
            facturaId: 'f-1',
            motivo: 'Se registró dos veces',
          );

      /// Un abono hecho por la persona que ve la factura a nombre de [clienteId].
      Future<void> abonar(
        int monto, {
        String clienteId = 'c-1',
        Future<void> Function()? justoAntes,
      }) async =>
          RegistrarAbono(
            cuentas: cuentas,
            documentos: documentos,
            ejecutor: EjecutorDeTransacciones(
              _MotorConIntruso(MotorTransaccionalSqlite(db), justoAntes),
            ),
            reloj: RelojFijo(DateTime.utc(2026, 10, 2, 15)),
          ).ejecutar(
            permiso: await permisoDe(Accion.registrarAbonos) as PermisoSimple,
            idUsuario: rafael.idUsuario,
            facturaId: 'f-1',
            clienteId: clienteId,
            saldoALaVista: (await cuentas.cuentaDeFactura('f-1'))!.saldo,
            abonoId: identificadores.nuevo(),
            forma: FormaDePago.sinpe,
            monto: Colones.de(monto),
          );

      test('un corte en cualquiera de las escrituras deja todo como estaba', () async {
        for (final (int pagado, List<String> cortes) in <(int, List<String>)>[
          (
            20000,
            <String>[
              'UPDATE ON documentos',
              'DELETE ON lineas_documento',
              'INSERT ON lineas_documento',
              'DELETE ON pagos',
              'INSERT ON pagos',
              'UPDATE ON cuentas_por_cobrar',
              'INSERT ON bitacora',
            ],
          ),
          (45000, <String>['INSERT ON cuentas_por_cobrar', 'INSERT ON bitacora']),
        ]) {
          for (final String tabla in <String>[
            'documentos',
            'lineas_documento',
            'pagos',
            'cuentas_por_cobrar',
          ]) {
            await db.delete(tabla);
          }
          await emitida(_facturaDe('f-1', pagado: pagado, clienteId: 'c-1'));
          final Map<String, Object?> antes = await foto();

          for (final String corte in cortes) {
            await db.execute(
              "CREATE TRIGGER corte BEFORE $corte BEGIN SELECT RAISE(ABORT, 'se cortó'); END",
            );
            await expectLater(
              corregir(total: 50000, pagado: 10000, clienteId: 'c-1'),
              throwsA(isA<DatabaseException>()
                  .having((DatabaseException e) => '$e', 'el corte', contains('se cortó'))),
              reason: 'Con el corte en $corte',
            );
            await db.execute('DROP TRIGGER corte');
            expect(await foto(), antes, reason: 'El corte en $corte dejó algo escrito');
          }

          await corregir(total: 50000, pagado: 10000, clienteId: 'c-1');
          expect((await documentos.porId('f-1'))!.total, Colones.de(50000));
        }
      });

      group('un abono no cae en la cuenta de otro cliente, con dos ventanas abiertas', () {
        late Database otra;
        setUp(() async => otra = await _abrirEn(Esquema.version, aparte: true));
        tearDown(() async => otra.close());

        /// La misma venta, con lo mismo fiado, a nombre de `c-2`.
        Future<void> pasarlaAOtro() =>
            corregir(total: 45000, pagado: 0, clienteId: 'c-2', ventana: otra);

        for (final (String cuando, Future<void> Function() intento) in <(
          String,
          Future<void> Function(),
        )>[
          (
            'el detalle abierto desde antes',
            () async {
              await pasarlaAOtro();
              await abonar(5000);
            },
          ),
          ('justo entre leer y escribir', () => abonar(5000, justoAntes: pasarlaAOtro)),
        ]) {
          test('$cuando: no se abona', () async {
            await emitida(_facturaDe('f-1', pagado: 0, clienteId: 'c-1'));

            await expectLater(intento(), throwsA(isA<CuentaQueCambio>()));

            expect(await db.query('abonos'), isEmpty);
            final CuentaPorCobrar cuenta = (await cuentas.cuentaDeFactura('f-1'))!;
            expect(cuenta.clienteId, 'c-2');
            expect(cuenta.saldo, Colones.de(45000));

            await abonar(5000, clienteId: 'c-2');
            expect((await cuentas.cuentaDeFactura('f-1'))!.saldo, Colones.de(40000));
          });
        }
      });

      group('algo cambió entre la lectura y la escritura', () {
        test('un abono: no se guarda nada de la corrección y el abono queda', () async {
          await emitida(_facturaDe('f-1', pagado: 0, clienteId: 'c-1'));

          await expectLater(
            corregir(total: 45000, pagado: 0, clienteId: 'c-1', justoAntes: () => abonar(5000)),
            throwsA(isA<CuentaQueCambio>()),
          );

          final CuentaPorCobrar cuenta = (await cuentas.cuentaDeFactura('f-1'))!;
          expect(cuenta.saldo, Colones.de(40000));
          expect((await documentos.porId('f-1'))!.corregidaEn, isNull);
          expect(await db.query('bitacora'), isEmpty);
        });

        test('el abono que la salda: tampoco', () async {
          await emitida(_facturaDe('f-1', pagado: 0, clienteId: 'c-1'));

          await expectLater(
            corregir(total: 40000, pagado: 40000, justoAntes: () => abonar(45000)),
            throwsA(isA<FacturaQueCambio>()),
          );

          expect((await cuentas.cuentaDeFactura('f-1'))!.abonado, Colones.de(45000));
          expect((await documentos.porId('f-1'))!.estado, EstadoDeFactura.pagada);
        });

        test('una anulación: la factura queda anulada como estaba', () async {
          await emitida(_facturaDe('f-1'));

          await expectLater(
            corregir(total: 40000, pagado: 40000, justoAntes: anular),
            throwsA(isA<FacturaQueCambio>()),
          );

          final Factura factura = (await documentos.porId('f-1'))!;
          expect(factura.estado, EstadoDeFactura.anulada);
          expect(factura.total, Colones.de(45000));
        });

        test('otra corrección: queda la primera, entera', () async {
          await emitida(_facturaDe('f-1'));

          await expectLater(
            corregir(
              total: 40000,
              pagado: 40000,
              justoAntes: () => corregir(total: 45000, pagado: 45000, descripcion: 'Cartera'),
            ),
            throwsA(isA<FacturaQueCambio>()),
          );

          final Factura factura = (await documentos.porId('f-1'))!;
          expect(factura.lineas.single.descripcion, 'Cartera');
          expect(await db.query('bitacora'), hasLength(1));
        });

        test('anular mientras una corrección la deja fiada: no se anula', () async {
          await emitida(_facturaDe('f-1'));

          await expectLater(
            anular(justoAntes: () => corregir(total: 45000, pagado: 0, clienteId: 'c-1')),
            throwsA(isA<FacturaQueCambio>()),
          );

          expect((await documentos.porId('f-1'))!.estado, EstadoDeFactura.fiada);
          expect((await cuentas.cuentaDeFactura('f-1'))!.estado, EstadoDeCuenta.abierta);
          expect(await db.query('anulaciones'), isEmpty);
        });
      });

      test('lo que cambió con el editor abierto no se pisa', () async {
        await emitida(_facturaDe('f-1', pagado: 0, clienteId: 'c-1'));

        await expectLater(
          corregir(
            total: 40000,
            pagado: 0,
            clienteId: 'c-1',
            conElEditorAbierto: () =>
                corregir(total: 45000, pagado: 0, clienteId: 'c-1', descripcion: 'Cartera'),
          ),
          throwsA(isA<FacturaQueCambio>()),
        );
        expect((await documentos.porId('f-1'))!.lineas.single.descripcion, 'Cartera');

        await expectLater(
          corregir(
            total: 40000,
            pagado: 0,
            clienteId: 'c-1',
            conElEditorAbierto: () => abonar(5000),
          ),
          throwsA(isA<CuentaQueCambio>()),
        );
        expect((await cuentas.cuentaDeFactura('f-1'))!.saldo, Colones.de(40000));
        expect(await db.query('bitacora'), hasLength(1), reason: 'Solo la que sí se guardó.');

        await corregir(
          total: 40000,
          pagado: 0,
          clienteId: 'c-1',
          cuando: _momento.add(const Duration(hours: 1)),
        );
        expect((await cuentas.cuentaDeFactura('f-1'))!.saldo, Colones.de(35000));
      });

      test('de fiada a contado y después anulada: la cuenta acompaña hasta el final', () async {
        await emitida(_facturaDe('f-1', pagado: 0, clienteId: 'c-1'));

        await corregir(total: 45000, pagado: 45000);
        CuentaPorCobrar cuenta = (await cuentas.cuentaDeFactura('f-1'))!;
        expect(cuenta.estado, EstadoDeCuenta.saldada);
        expect(cuenta.montoOriginal, Colones.cero);
        expect((await documentos.porId('f-1'))!.estado, EstadoDeFactura.pagada);
        expect(await cuentas.saldoDe('c-1'), Colones.cero);

        await anular();
        cuenta = (await cuentas.cuentaDeFactura('f-1'))!;
        final Factura anulada = (await documentos.porId('f-1'))!;
        expect(cuenta.estado, EstadoDeCuenta.anulada);
        expect(anulada.anulacion!.montoPorDevolver, Colones.cero);
        expect(anulada.corregidaEn, _momento, reason: 'Que se haya corregido no se pierde.');
      });

      test('de contado a fiada, vuelta a contado y otra vez fiada, usa una sola cuenta', () async {
        await emitida(_facturaDe('f-1'));

        await corregir(total: 45000, pagado: 5000, clienteId: 'c-1');
        expect(await cuentas.saldoDe('c-1'), Colones.de(40000));
        await corregir(total: 45000, pagado: 45000, cuando: _momento.add(const Duration(hours: 1)));
        await corregir(
          total: 45000,
          pagado: 0,
          clienteId: 'c-2',
          cuando: _momento.add(const Duration(hours: 2)),
        );

        expect(await cuentas.saldoDe('c-1'), Colones.cero);
        expect(await cuentas.saldoDe('c-2'), Colones.de(45000));
        expect(await db.query('cuentas_por_cobrar'), hasLength(1));
        await anular();
        expect(await cuentas.saldoDe('c-2'), Colones.cero);
      });

      group('una venta con cobro de más, después de juntar dos equipos', () {
        /// 45 000 fiados y 48 000 abonados entre los dos equipos.
        Future<void> cobradaDeMas() async {
          await emitida(_facturaDe('f-1', pagado: 0, clienteId: 'c-1'));
          await abonar(45000);
          await db.update('cuentas_por_cobrar', <String, Object?>{'cobrado_de_mas': 3000});
        }

        test('se le corrige un texto, y lo cobrado de más queda', () async {
          await cobradaDeMas();

          await corregir(total: 45000, pagado: 0, clienteId: 'c-1', descripcion: 'Cartera');

          final CuentaPorCobrar cuenta = (await cuentas.cuentaDeFactura('f-1'))!;
          expect(cuenta.cobradoDeMas, Colones.de(3000));
          expect(cuenta.estado, EstadoDeCuenta.saldada);
          final Factura factura = (await documentos.porId('f-1'))!;
          expect(factura.lineas.single.descripcion, 'Cartera');
          expect(factura.estado, EstadoDeFactura.pagada);
        });

        test('subirla se come lo cobrado de más antes de volver a deber', () async {
          await cobradaDeMas();

          await corregir(total: 50000, pagado: 0, clienteId: 'c-1');

          final CuentaPorCobrar cuenta = (await cuentas.cuentaDeFactura('f-1'))!;
          expect(cuenta.cobradoDeMas, Colones.cero);
          expect(cuenta.saldo, Colones.de(2000));
          expect((await documentos.porId('f-1'))!.estado, EstadoDeFactura.fiada);
          expect(await cuentas.saldoDe('c-1'), Colones.de(2000));
        });

        test('bajarla se sigue rechazando', () async {
          await cobradaDeMas();

          await expectLater(
            corregir(total: 44000, pagado: 0, clienteId: 'c-1'),
            throwsA(isA<DeudaNoCubreLoAbonado>()),
          );
        });

        test('si quedó de contado y sin cliente, también se le corrige un texto', () async {
          await cobradaDeMas();
          await db.delete('pagos');
          await db.insert('pagos', <String, Object?>{
            'id': 'p-1',
            'documento_id': 'f-1',
            'orden': 1,
            'forma': 'SINPE',
            'monto': 45000,
            'fecha_hora': 1757000000000,
          });
          await db.update('documentos', <String, Object?>{'cliente_id': null, 'estado': 'PAGADA'});
          await db.update('cuentas_por_cobrar', <String, Object?>{
            'monto_original': 0,
            'cobrado_de_mas': 48000,
          });

          await corregir(total: 45000, pagado: 45000, descripcion: 'Cartera');

          final CuentaPorCobrar cuenta = (await cuentas.cuentaDeFactura('f-1'))!;
          expect(cuenta.cobradoDeMas, Colones.de(48000));
          expect(cuenta.clienteId, 'c-1');
          expect((await documentos.porId('f-1'))!.clienteId, isNull);
        });
      });

      test('dos correcciones dejan dos asientos encadenados y la última fecha', () async {
        await emitida(_facturaDe('f-1'));
        final DateTime despues = _momento.add(const Duration(days: 3));

        await corregir(total: 40000, pagado: 40000);
        await corregir(total: 30000, pagado: 30000, cuando: despues);

        final List<Map<String, Object?>> asientos = await db.query('bitacora', orderBy: 'momento');
        expect(asientos, hasLength(2));
        expect(
          asientos.last['valor_anterior'],
          asientos.first['valor_nuevo'],
          reason: 'La segunda parte de donde dejó la primera.',
        );
        expect((await documentos.porId('f-1'))!.corregidaEn, despues);
      });

      test('cada corrección y la anulación recuerdan las versiones que reemplazaron',
          () async {
        final Factura original = _facturaDe('f-1');
        await emitida(original);
        await emitida(_facturaDe('f-2', numero: 8002));
        Future<Set<DateTime>> previas([String id = 'f-1']) async => VersionesPrevias.leer(
              (await db.query('documentos', where: 'id = ?', whereArgs: <Object?>[id]))
                  .single['versiones_previas'],
            );
        expect(await previas(), isEmpty);

        await corregir(total: 40000, pagado: 40000);
        expect(await previas(), <DateTime>{original.fechaHora});

        final DateTime atrasada = _momento.subtract(const Duration(days: 1));
        final DateTime segunda = _momento.add(const Duration(milliseconds: 1));
        await corregir(total: 30000, pagado: 30000, cuando: atrasada);
        expect((await documentos.porId('f-1'))!.corregidaEn, segunda);
        expect(await previas(), <DateTime>{original.fechaHora, _momento});
        expect(
          (await db.query('bitacora', orderBy: 'momento')).first['momento'],
          atrasada.millisecondsSinceEpoch,
        );

        await anular();
        expect(await previas(), <DateTime>{original.fechaHora, _momento, segunda});
        expect((await documentos.porId('f-1'))!.marca, segunda.add(const Duration(milliseconds: 1)));
        expect(await previas('f-2'), isEmpty, reason: 'La factura de al lado no se toca.');
      });

      test('corregida en el medio con una marca posterior a la anulación: no se anula',
          () async {
        await emitida(_facturaDe('f-1'));

        await expectLater(
          anular(
            justoAntes: () => corregir(
              total: 45000,
              pagado: 45000,
              cuando: _momento.add(const Duration(days: 1)),
            ),
          ),
          throwsA(isA<FacturaQueCambio>()),
        );
        expect((await documentos.porId('f-1'))!.estado, EstadoDeFactura.pagada);

        await anular();
        expect((await documentos.porId('f-1'))!.estado, EstadoDeFactura.anulada);
      });

      test('una anulación que no entra no deja anotada ninguna versión', () async {
        await emitida(_facturaDe('f-1', pagado: 0, clienteId: 'c-1'));

        await expectLater(anular(justoAntes: () => abonar(5000)), throwsA(isA<CuentaQueCambio>()));

        expect((await db.query('documentos')).single['versiones_previas'], isNull);
      });

      test('la cotización de la que salió no cambia', () async {
        final Factura venta = _facturaDe('f-1');
        await db.insert('documentos', <String, Object?>{
          'id': 'cot-1',
          'tipo': 'COTIZACION',
          'serie': 'cotizacion',
          'numero': 5001,
          'usuario_id': 'id-gab',
          'dispositivo_id': 'eq-1',
          'fecha_hora': 1757000000000,
          'vence_el': 1757900000000,
          'estado': 'CONVERTIDA',
          'subtotal': 45000,
          'tipo_desc_total': 'NINGUNO',
          'valor_desc_total': 0,
          'monto_desc_total': 0,
          'total': 45000,
        });
        await db.insert('lineas_documento', <String, Object?>{
          'id': 'l-cot',
          'documento_id': 'cot-1',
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
        await emitida(venta);
        await db.update('documentos', <String, Object?>{'cotizacion_origen_id': 'cot-1'},
            where: "id = 'f-1'");
        Future<List<Object?>> cotizacion() async => <Object?>[
              await db.query('documentos', where: "id = 'cot-1'"),
              await db.query('lineas_documento', where: "documento_id = 'cot-1'"),
            ];
        final List<Object?> antes = await cotizacion();

        await corregir(total: 40000, pagado: 40000);

        expect(await cotizacion(), antes);
        expect((await documentos.facturasDeCotizacion('cot-1')).single.total, Colones.de(40000));
      });

      test('una emitida, anterior a los pagos, se corrige registrando el pago', () async {
        await emitida(_facturaDe('f-1'));
        await db.delete('pagos');
        await db.update('documentos', <String, Object?>{'estado': 'EMITIDA'});

        await corregir(total: 45000, pagado: 45000);

        final Factura factura = (await documentos.porId('f-1'))!;
        expect(factura.estado, EstadoDeFactura.pagada);
        expect(factura.pagos.single.monto, Colones.de(45000));
      });

      group('los números del negocio dicen lo corregido', () {
        final DiaContable dia = DiaContable.deTexto('2026-09-06');
        final Periodo septiembre = Periodo.mes(dia);

        /// Todo lo que las pantallas y el archivo muestran, en una sola fila de números.
        Future<Map<String, Object?>> numeros() async {
          final CierreCaja cierre = await documentos.cierreDe(dia);
          final TotalDelPeriodo mes = await documentos.totalDe(septiembre);
          final TotalDelPeriodo serie = (await documentos.serieMensualDe(2026))
              .singleWhere((TotalDelPeriodo t) => t.periodo.desde == septiembre.desde);
          final IngresosPorForma formas = await documentos.ingresosPorFormaDe(septiembre);
          final LoMasVendido vendido = await documentos.loMasVendidoDe(septiembre);
          final VentaExportada fila = (await RegistroDeVentasSqlite(db).del(septiembre))
              .singleWhere((VentaExportada v) => v.numero.valor == 8001);
          return <String, Object?>{
            'cierre': (cierre.facturas, cierre.vendido.monto, cierre.recibido.monto),
            'mes': (mes.facturas, mes.vendido.monto, mes.recibido.monto),
            'serie': (serie.facturas, serie.vendido.monto, serie.recibido.monto),
            'efectivo': formas.montoDe(FormaDePago.efectivo).monto,
            'sinpe': formas.montoDe(FormaDePago.sinpe).monto,
            'vendido': <String, int>{
              for (final ArticuloVendido a in vendido.articulos) a.descripcion: a.cantidad,
            },
            'excel': (
              fila.estado,
              fila.total.monto,
              fila.efectivo?.monto,
              fila.sinpe?.monto,
              fila.saldo?.monto,
              fila.codigoDeCliente,
            ),
            'debe c-1': (await cuentas.saldoDe('c-1')).monto,
            'debe c-2': (await cuentas.saldoDe('c-2')).monto,
            'deudores': <String, int>{
              for (final DeudaDeCliente d in await cuentas.quienesDeben()) d.clienteId: d.saldo.monto,
            },
          };
        }

        test('una pagada que baja y cambia de efectivo a SINPE', () async {
          await emitida(_facturaDe('f-1'));
          await emitida(_facturaDe('f-2', numero: 8002, total: 10000));
          expect(await numeros(), <String, Object?>{
            'cierre': (2, 55000, 55000),
            'mes': (2, 55000, 55000),
            'serie': (2, 55000, 55000),
            'efectivo': 55000,
            'sinpe': 0,
            'vendido': <String, int>{'Tenis': 2},
            'excel': (EstadoDeFactura.pagada, 45000, 45000, 0, 0, null),
            'debe c-1': 0,
            'debe c-2': 0,
            'deudores': <String, int>{},
          });

          await corregir(total: 30000, pagado: 30000, canal: CanalElectronico.sinpe);

          expect(await numeros(), <String, Object?>{
            'cierre': (2, 40000, 40000),
            'mes': (2, 40000, 40000),
            'serie': (2, 40000, 40000),
            'efectivo': 10000,
            'sinpe': 30000,
            'vendido': <String, int>{'Bolso': 1, 'Tenis': 1},
            'excel': (EstadoDeFactura.pagada, 30000, 0, 30000, 0, null),
            'debe c-1': 0,
            'debe c-2': 0,
            'deudores': <String, int>{},
          });
          final Map<String, Object?> hoy = <String, Object?>{
            'diciembre': (await documentos.totalDe(Periodo.mes(DiaContable.deEmision(_momento))))
                .vendido,
          };
          expect(hoy['diciembre'], Colones.cero);
        });

        test('una fiada con un abono: cambia el saldo y no lo recibido', () async {
          await emitida(_facturaDe('f-1', pagado: 5000, clienteId: 'c-1'));
          await abonar(15000);
          final Map<String, Object?> antes = await numeros();
          expect(antes['cierre'], (1, 45000, 5000));
          expect(antes['debe c-1'], 25000);

          await corregir(total: 50000, pagado: 5000, clienteId: 'c-1');

          final Map<String, Object?> despues = await numeros();
          expect(despues['cierre'], (1, 50000, 5000));
          expect(despues['debe c-1'], 30000);
          expect(despues['deudores'], <String, int>{'c-1': 30000});
          expect(
            despues['excel'],
            (EstadoDeFactura.fiada, 50000, 5000, 15000, 30000, '0007'),
          );
          final CierreCaja delAbono = await documentos.cierreDe(DiaContable.deTexto('2026-10-02'));
          expect(delAbono.recibido, Colones.de(15000), reason: 'El abono sigue en su día.');
        });

        test('una fiada sin abonos pasa entera a otro cliente', () async {
          await emitida(_facturaDe('f-1', pagado: 0, clienteId: 'c-1'));

          await corregir(total: 40000, pagado: 0, clienteId: 'c-2');

          final Map<String, Object?> despues = await numeros();
          expect(despues['deudores'], <String, int>{'c-2': 40000});
          expect(despues['cierre'], (1, 40000, 0));
        });
      });

      test('con 5 000 facturas, corregir y volver a producir el papel tarda menos de 3 s',
          () async {
        final Batch lote = db.batch();
        for (int i = 2; i <= 5000; i++) {
          lote
            ..insert('documentos', <String, Object?>{
              'id': 'f-$i',
              'tipo': 'FACTURA',
              'serie': 'factura',
              'numero': 8000 + i,
              'cliente_id': 'c-1',
              'usuario_id': 'id-gab',
              'dispositivo_id': 'eq-1',
              'fecha_hora': 1757000000000 + i,
              'dia_contable': '2026-09-06',
              'estado': i.isEven ? 'PAGADA' : 'FIADA',
              'subtotal': 1000,
              'tipo_desc_total': 'NINGUNO',
              'valor_desc_total': 0,
              'monto_desc_total': 0,
              'total': 1000,
            })
            ..insert('lineas_documento', <String, Object?>{
              'id': 'l-$i',
              'documento_id': 'f-$i',
              'orden': 1,
              'tipo': 'PRODUCTO',
              'descripcion': 'Tenis',
              'cantidad': 1,
              'precio_unitario': 1000,
              'tipo_descuento': 'NINGUNO',
              'valor_descuento': 0,
              'monto_descuento': 0,
              'subtotal': 1000,
            });
          if (i.isOdd) {
            lote.insert('cuentas_por_cobrar', <String, Object?>{
              'id': 'k-$i',
              'documento_id': 'f-$i',
              'cliente_id': 'c-2',
              'monto_original': 1000,
              'saldo': 1000,
              'estado': 'ABIERTA',
            });
          } else {
            lote.insert('pagos', <String, Object?>{
              'id': 'p-$i',
              'documento_id': 'f-$i',
              'orden': 1,
              'forma': 'EFECTIVO',
              'monto': 1000,
              'efectivo_entregado': 1000,
              'fecha_hora': 1757000000000,
            });
          }
        }
        await lote.commit(noResult: true);
        await emitida(_facturaDe('f-1', pagado: 0, clienteId: 'c-1'));
        final ProducirPapelDeFactura papel = ProducirPapelDeFactura(
          pdf: GeneradorPdfImpreso(),
          clientes: RepositorioClientesSqlite(db),
          cuentas: RepositorioCuentasPorCobrarSqlite(db),
          reloj: RelojFijo(DateTime.utc(2026, 9, 14, 15, 30)),
        );

        final Stopwatch cronometro = Stopwatch()..start();
        await corregir(total: 50000, pagado: 10000, clienteId: 'c-1');
        final Uint8List pdf = (await papel.de((await documentos.porId('f-1'))!)).pdf;
        cronometro.stop();

        expect(pdf, isNotEmpty);
        expect(cronometro.elapsedMilliseconds, lessThan(3000));
      });
    });
  });
}

/// Corre [_justoAntes] entre las lecturas del caso de uso y su transacción.
class _MotorConIntruso implements MotorTransaccional {
  _MotorConIntruso(this._motor, this._justoAntes);

  final MotorTransaccional _motor;
  final Future<void> Function()? _justoAntes;

  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) async {
    await _justoAntes?.call();
    return _motor.enTransaccion(trabajo);
  }
}
