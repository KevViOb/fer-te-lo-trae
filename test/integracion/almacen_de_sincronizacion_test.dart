@Timeout(Duration(seconds: 60))
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/secuencia_de_documentos_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/versiones_previas.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/fallos_de_emision.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/avisos_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/conjunto_de_registros.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/plan_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_asiento.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import '../dominio/sincronizacion/registros_de_prueba.dart'
    show cliente, comoLlega, cotizacion, otraVenta, sinCambios;
import 'equipo_sqlite.dart';

const List<AsientoBitacora> _sinAsientos = <AsientoBitacora>[];

Future<EquipoSqlite> _rafael() => EquipoSqlite.nuevo(EquipoDelNegocio.celularRafael);
Future<EquipoSqlite> _computadora() => EquipoSqlite.nuevo(EquipoDelNegocio.computadora);

/// Todo lo que se puede hacer con una venta, una vez cada cosa.
Future<void> _unDiaDeTodo(EquipoSqlite equipo) async {
  final Cliente ana = await equipo.registrarCliente('Ana Mora', whatsapp: '8888-8888');
  final Cliente berta = await equipo.registrarCliente('Berta Solís', correo: 'berta@casa.cr');
  Future<Factura> fiada({int? pagado}) =>
      equipo.emitir(cliente: ana.id, precio: 20000, pagado: pagado ?? 5000);

  await equipo.emitir(
    lineas: <LineaDocumento>[
      equipo.producto(12000, cantidad: 2),
      equipo.servicio(3000),
      equipo.envio(2500),
    ],
    descuento: DescuentoPorcentaje(15),
  );
  await equipo.emitir(cliente: berta.id, forma: FormaDePago.transferencia);
  await equipo.emitir(pagos: <Pago>[
    equipo.pago(7000, forma: FormaDePago.sinpe),
    equipo.pago(3000),
  ]);
  await fiada();
  await equipo.abonar((await fiada()).id, 4000, forma: FormaDePago.efectivo);
  final Factura saldada = await fiada(pagado: 0);
  await equipo.abonar(saldada.id, 15000);
  equipo.pasan(const Duration(days: 2));
  await equipo.abonar(saldada.id, 5000);

  await equipo.corregir((await fiada()).id, precio: 18000);
  await equipo.corregir((await fiada()).id, precio: 18000, pagado: 0, cliente: berta.id);
  final Factura conAbono = await fiada();
  await equipo.abonar(conAbono.id, 1000);
  await equipo.corregir(conAbono.id, precio: 30000, pagado: 2000, cliente: ana.id);
  final Factura dosVeces = await equipo.emitir();
  await equipo.corregir(dosVeces.id, precio: 9000);
  await equipo.corregir(dosVeces.id, precio: 8000, pagado: 1000, cliente: ana.id);

  await equipo.anular((await equipo.emitir()).id);
  final Factura abonada = await fiada();
  await equipo.abonar(abonada.id, 3000);
  await equipo.anular(abonada.id);
  final Factura sinDeuda = await fiada();
  await equipo.corregir(sinDeuda.id, precio: 18000);
  await equipo.anular(sinDeuda.id);

  await equipo.cotizar();
  await equipo.convertir((await equipo.cotizar(cliente: ana.id)).id);
  await equipo.editarCliente(ana.id, 'Ana María Mora');
  await equipo.editarCliente(ana.id, 'Ana María Mora', whatsapp: '7777-7777');
}

/// Lo que leen las pantallas de números, sin los identificadores de las cuentas.
Future<Map<String, Object?>> _numeros(EquipoSqlite equipo) async {
  final List<DeudaDeCliente> deben = await equipo.cuentas.quienesDeben();
  final Map<String, Object?> numeros = <String, Object?>{
    for (final DeudaDeCliente uno in deben)
      'debe ${uno.codigo.presentado}': <Object?>[
        uno.nombre,
        uno.saldo.monto,
        for (final CuentaDeLaDeuda una in await equipo.cuentas.deudaDe(uno.clienteId))
          '${una.numero.presentado} ${una.montoOriginal.monto} ${una.saldo.monto} '
              '${una.abonos.map((a) => a.id).toList()..sort()}',
      ]..sort((Object? a, Object? b) => '$a'.compareTo('$b')),
  };
  for (final String dia in await _dias(equipo)) {
    numeros[dia] = await _cierre(equipo, dia);
  }
  return numeros;
}

Future<Set<String>> _dias(EquipoSqlite equipo) async => <String>{
      for (final Map<String, Object?> fila in await equipo.db.rawQuery(
        'SELECT dia_contable FROM documentos WHERE dia_contable IS NOT NULL '
        'UNION SELECT dia_contable FROM abonos',
      ))
        fila['dia_contable']! as String,
    };

Future<String> _cierre(EquipoSqlite equipo, String texto) async {
  final DiaContable dia = DiaContable.deTexto(texto);
  final CierreCaja cierre = await equipo.documentos.cierreDe(dia);
  final IngresosPorForma formas = await equipo.documentos.ingresosPorFormaDe(Periodo.dia(dia));
  return '${cierre.facturas} ${cierre.vendido.monto} ${cierre.recibido.monto} '
      '${<int>[for (final FormaDePago f in FormaDePago.values) formas.montoDe(f).monto]}';
}

void main() {
  setUpAll(sqfliteFfiInit);

  group('ida y vuelta', () {
    /// Pasa [lleno] a un equipo recién instalado y comprueba que quedó igual, fila por fila.
    Future<void> queDaLaVuelta(EquipoSqlite lleno) async {
      final ConjuntoDeRegistros foto = await lleno.almacen.foto();
      for (final Registro uno in foto.todos) {
        expect(
          lector.leer(comoLlega(uno.aMapa())),
          uno,
          reason: 'El otro equipo no aceptaría ${uno.escritura}',
        );
      }
      final EquipoSqlite vacio = await EquipoSqlite.nuevo(
        EquipoDelNegocio.celularGabriela,
        nombre: 'vacio',
      );
      final ConjuntoDeRegistros loDelVacio = await vacio.almacen.foto();

      await vacio.almacen.incorporar(planDe(loDelVacio, foto), asientos: _sinAsientos);

      final ConjuntoDeRegistros quedo = await vacio.almacen.foto();
      expect(quedo.clientes, foto.clientes);
      expect(quedo.cotizaciones, foto.cotizaciones);
      expect(quedo.ventas, foto.ventas);
      expect(quedo.asientos, <String, RegistroDeAsiento>{...loDelVacio.asientos, ...foto.asientos});
      expect(await _numeros(vacio), await _numeros(lleno));

      final Map<String, List<Map<String, Object?>>> aca = await vacio.todo();
      final Map<String, List<Map<String, Object?>>> alla = await lleno.todo();
      for (final String tabla in <String>['documentos', 'lineas_documento', 'pagos']) {
        expect(aca[tabla], alla[tabla], reason: tabla);
      }
      List<Map<String, Object?>> sin(List<Map<String, Object?>> filas, String columna) =>
          <Map<String, Object?>>[
            for (final Map<String, Object?> fila in filas) <String, Object?>{...fila}..remove(columna),
          ];
      expect(sin(aca['abonos']!, 'cuenta_id'), sin(alla['abonos']!, 'cuenta_id'));
      List<Map<String, Object?>> cuentas(List<Map<String, Object?>> filas) => sin(filas, 'id')

        ..removeWhere((Map<String, Object?> f) => f['monto_original'] == 0)
        ..sort((Map<String, Object?> a, Map<String, Object?> b) =>
            '${a['documento_id']}'.compareTo('${b['documento_id']}'));
      expect(cuentas(aca['cuentas_por_cobrar']!), cuentas(alla['cuentas_por_cobrar']!));
    }

    test('todo lo que la aplicación guarda llega igual al otro equipo', () async {
      final EquipoSqlite lleno = await _rafael();
      await _unDiaDeTodo(lleno);
      final ConjuntoDeRegistros foto = await lleno.almacen.foto();
      expect(foto.clientes, hasLength(2));
      expect(foto.cotizaciones, hasLength(2));
      expect(foto.ventas, hasLength(14));

      expect(foto.asientos, hasLength(12));

      await queDaLaVuelta(lleno);
    });

    test('también lo que se guardó con las versiones viejas', () async {
      final Directory carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba');
      addTearDown(() => carpeta.delete(recursive: true));
      final String ruta = '${carpeta.path}/vieja.db';
      final Database vieja = await EquipoSqlite.abrir(ruta, version: 13);
      await _sembrarEnLaTrece(vieja);
      await vieja.close();
      final EquipoSqlite equipo = await EquipoSqlite.deAntes(ruta);

      final ConjuntoDeRegistros foto = await equipo.almacen.foto();
      expect(foto.ventas, hasLength(4));
      expect(foto.clientes, hasLength(1));
      await _llegaSinQuejarse(foto);
    });

    test('más registros de los que entran en una tanda llegan todos', () async {
      final EquipoSqlite lleno = await _rafael();
      final Batch muchos = lleno.db.batch();
      for (int i = 0; i < 1203; i++) {
        muchos.insert('bitacora', <String, Object?>{
          'id': 'asiento-$i',
          'momento': i,
          'tipo': 'cliente.corregido',
          'detalle': '0001',
        });
      }
      await muchos.commit(noResult: true);
      final ConjuntoDeRegistros foto = await lleno.almacen.foto();
      expect(foto.asientos, hasLength(1204));

      final EquipoSqlite otro = await _computadora();
      final PlanDeFusion plan = planDe(await otro.almacen.foto(), foto);
      await otro.almacen.incorporar(plan, asientos: _sinAsientos);

      expect((await otro.almacen.foto()).asientos, hasLength(1205));

      await expectLater(
        otro.almacen.incorporar(plan, asientos: _sinAsientos),
        throwsA(isA<LoPropioCambio>()),
      );
    });

    test('la foto es de un solo instante, aunque se escriba mientras se saca', () async {
      final EquipoSqlite equipo = await _rafael();
      await equipo.registrarCliente('Ana Mora');
      final String antes = huellaDeTodo(await equipo.almacen.foto());

      final Future<ConjuntoDeRegistros> foto = equipo.almacen.foto();
      await equipo.db.transaction((Transaction txn) async {
        await txn.update('clientes', <String, Object?>{'nombre': 'Ana María'});
        await txn.insert('bitacora', <String, Object?>{
          'id': 'asiento',
          'momento': 0,
          'tipo': 'cliente.corregido',
          'detalle': '0001',
        });
      });

      expect(huellaDeTodo(await foto), antes);
      expect(huellaDeTodo(await equipo.almacen.foto()), isNot(antes));
    });

    test('lo de la propia sincronización no sale, y queda anotado', () async {
      final EquipoSqlite equipo = await _rafael();
      final ConjuntoDeRegistros antes = await equipo.almacen.foto();
      final AsientoBitacora asiento = equipo.asientoPropio();

      await equipo.almacen
          .incorporar(planDe(antes, antes), asientos: <AsientoBitacora>[asiento]);

      final ConjuntoDeRegistros despues = await equipo.almacen.foto();
      expect(antes.asientos, hasLength(1), reason: 'El de la instalación sí viaja.');
      expect(despues.asientos, antes.asientos);
      final Map<String, Object?> fila = (await equipo.db.query(
        'bitacora',
        where: 'id = ?',
        whereArgs: <Object?>[asiento.id],
      ))
          .single;
      expect(fila['tipo'], AsientoDeSincronizacion.equiposConectados);
      expect(fila['detalle'], asiento.detalle);
    });
  });

  group('juntar una venta que los dos tienen', () {
    late EquipoSqlite rafael;
    late EquipoSqlite computadora;
    late Cliente ana;
    late Factura venta;

    setUp(() async {
      rafael = await _rafael();
      computadora = await _computadora();
      ana = await rafael.registrarCliente('Ana Mora');
      venta = await rafael.emitir(cliente: ana.id, precio: 20000, pagado: 0);
      await rafael.abonar(venta.id, 5000);
      await sincronizar(rafael, computadora);
      for (final EquipoSqlite uno in <EquipoSqlite>[rafael, computadora]) {
        uno.pasan(const Duration(hours: 1));
      }
    });

    test('la corrige el otro: los abonos y la cuenta siguen siendo los mismos', () async {
      final CuentaPorCobrar antes = (await rafael.cuentas.cuentaDeFactura(venta.id))!;
      final List<Map<String, Object?>> abonos = await rafael.db.query('abonos');
      final Factura deAlLado = await rafael.emitir();
      await computadora.corregir(venta.id, precio: 30000, pagado: 10000, cliente: ana.id);

      await sincronizar(rafael, computadora);

      final CuentaPorCobrar despues = (await rafael.cuentas.cuentaDeFactura(venta.id))!;
      expect(despues.id, antes.id);
      expect(despues.montoOriginal, Colones.de(20000));
      expect(despues.saldo, Colones.de(15000));
      expect(await rafael.db.query('abonos'), abonos);
      final Factura quedo = (await rafael.documentos.porId(venta.id))!;
      expect(quedo.lineas.single.descripcion, 'Bolso');
      expect(quedo.pagos.single.monto, Colones.de(10000));
      expect(quedo.total, Colones.de(30000));
      expect((await rafael.documentos.porId(deAlLado.id))!.lineas, hasLength(1));
      expect(
        (await rafael.db.query('documentos', where: 'id = ?', whereArgs: <Object?>[venta.id]))
            .single['versiones_previas'],
        VersionesPrevias.escribir(<DateTime>[venta.fechaHora]),
        reason: 'Sin esto, la próxima vez parecería un conflicto.',
      );
    });

    test('los dos cobran el saldo: entran los dos y sobra', () async {
      await rafael.abonar(venta.id, 15000);
      await computadora.abonar(venta.id, 15000, forma: FormaDePago.efectivo);

      final (PlanDeFusion plan, _) = await sincronizar(rafael, computadora);

      expect(plan.avisos.single, isA<SeCobroDeMas>());
      for (final EquipoSqlite uno in <EquipoSqlite>[rafael, computadora]) {
        final CuentaPorCobrar cuenta = (await uno.cuentas.cuentaDeFactura(venta.id))!;
        expect(cuenta.saldo, Colones.cero);
        expect(cuenta.cobradoDeMas, Colones.de(15000));
        expect(cuenta.estado, EstadoDeCuenta.saldada);
        expect((await uno.documentos.porId(venta.id))!.estado, EstadoDeFactura.pagada);
        expect(await uno.db.query('abonos'), hasLength(3));
      }
    });

    test('uno la anula y el otro cobra: hay que devolver todo', () async {
      await rafael.anular(venta.id);
      await computadora.abonar(venta.id, 2000);

      await sincronizar(rafael, computadora);

      for (final EquipoSqlite uno in <EquipoSqlite>[rafael, computadora]) {
        final Factura quedo = (await uno.documentos.porId(venta.id))!;
        expect(quedo.estado, EstadoDeFactura.anulada);
        expect(quedo.anulacion!.montoPorDevolver, Colones.de(7000));
        expect((await uno.cuentas.cuentaDeFactura(venta.id))!.estado, EstadoDeCuenta.anulada);
        expect(await uno.cuentas.quienesDeben(), isEmpty);
      }
    });

    test('pasa a otro cliente y el primero ya había abonado: el abono dice quién pagó', () async {
      final Cliente berta = await computadora.registrarCliente('Berta Solís');
      final Factura otra = await rafael.emitir(cliente: ana.id, precio: 8000, pagado: 0);
      await sincronizar(rafael, computadora);
      computadora.pasan(const Duration(hours: 1));
      await computadora.corregir(otra.id, precio: 8000, pagado: 0, cliente: berta.id);
      await rafael.abonar(otra.id, 3000);

      final (PlanDeFusion plan, _) = await sincronizar(rafael, computadora);

      expect(plan.avisos.single, isA<AbonoDeOtroCliente>());
      for (final EquipoSqlite uno in <EquipoSqlite>[rafael, computadora]) {
        final CuentaPorCobrar cuenta = (await uno.cuentas.cuentaDeFactura(otra.id))!;
        expect(cuenta.clienteId, berta.id);
        expect(cuenta.saldo, Colones.de(5000));
        final Map<String, Object?> abono = (await uno.db.query(
          'abonos',
          where: 'cuenta_id = ?',
          whereArgs: <Object?>[cuenta.id],
        ))
            .single;
        expect(abono['cliente_id'], ana.id);
      }
    });

    test('los dos la anulan: queda una sola anulación, la misma en los dos', () async {
      await rafael.anular(venta.id);
      computadora.pasan(const Duration(minutes: 1));
      await computadora.anular(venta.id);

      await sincronizar(rafael, computadora);

      final List<Map<String, Object?>> filas = await rafael.db.query('anulaciones');
      expect(filas, hasLength(1));
      expect(filas, await computadora.db.query('anulaciones'));
    });

    test('la pasa a contado el otro: la cuenta queda en cero y nadie debe', () async {
      final Factura otra = await rafael.emitir(cliente: ana.id, precio: 8000, pagado: 0);
      await sincronizar(rafael, computadora);
      final CuentaPorCobrar antes = (await rafael.cuentas.cuentaDeFactura(otra.id))!;
      computadora.pasan(const Duration(hours: 1));
      await computadora.corregir(otra.id, precio: 8000);

      await sincronizar(rafael, computadora);

      final CuentaPorCobrar despues = (await rafael.cuentas.cuentaDeFactura(otra.id))!;
      expect(despues.id, antes.id);
      expect(despues.montoOriginal, Colones.cero);
      expect(despues.saldo, Colones.cero);
      expect(despues.estado, EstadoDeCuenta.saldada);
      expect((await rafael.cuentas.deudaDe(ana.id)), hasLength(1), reason: 'La primera sigue.');

      computadora.pasan(const Duration(hours: 1));
      await computadora.anular(otra.id);
      await sincronizar(rafael, computadora);
      expect(
        (await rafael.cuentas.cuentaDeFactura(otra.id))!.estado,
        EstadoDeCuenta.anulada,
      );
    });

    test('la misma cotización vendida en los dos deja las dos ventas', () async {
      final Cotizacion una = await rafael.cotizar();
      await sincronizar(rafael, computadora);
      final Factura aca = await rafael.convertir(una.id);
      final Factura alla = await computadora.convertir(una.id);

      final (PlanDeFusion plan, _) = await sincronizar(rafael, computadora);

      expect(plan.avisos.single, isA<CotizacionVendidaDeMas>());
      expect(
        (await computadora.documentos.facturasDeCotizacion(una.id)).map((Factura f) => f.id),
        unorderedEquals(<String>[aca.id, alla.id]),
      );
    });

    test('otra vez, sin nada nuevo, no cambia más que la bitácora', () async {
      final Map<String, Object?> antes = await rafael.todo()
        ..remove('bitacora');
      final (PlanDeFusion plan, _) = await sincronizar(rafael, computadora);
      expect(sinCambios(plan), isTrue);
      expect(await rafael.todo()..remove('bitacora'), antes);
    });
  });

  group('todo o nada', () {
    /// Un plan que agrega y que cambia de todo.
    Future<(EquipoSqlite, PlanDeFusion)> unPlanConDeTodo() async {
      final EquipoSqlite rafael = await _rafael();
      final EquipoSqlite computadora = await _computadora();
      final Cliente ana = await rafael.registrarCliente('Ana Mora');
      final Factura corregida = await rafael.emitir(cliente: ana.id, precio: 20000, pagado: 0);
      final Factura anulada = await rafael.emitir(cliente: ana.id, precio: 20000, pagado: 0);
      final Cotizacion cotizacion = await rafael.cotizar();
      await sincronizar(rafael, computadora);
      computadora.pasan(const Duration(hours: 1));
      await computadora.editarCliente(ana.id, 'Ana María Mora');
      await computadora.corregir(corregida.id, precio: 30000, pagado: 10000, cliente: ana.id);
      await computadora.abonar(corregida.id, 1000);
      await computadora.anular(anulada.id);
      await computadora.convertir(cotizacion.id);
      final Cliente berta = await computadora.registrarCliente('Berta Solís');
      final Factura nueva = await computadora.emitir(cliente: berta.id, pagado: 0);
      await computadora.abonar(nueva.id, 1000);
      return (
        rafael,
        planDe(await rafael.almacen.foto(), await computadora.almacen.foto()),
      );
    }

    test('un corte en cualquier escritura no deja nada', () async {
      final (EquipoSqlite equipo, PlanDeFusion plan) = await unPlanConDeTodo();
      final Database db = equipo.db;

      await db.execute('CREATE TABLE corte (van INTEGER NOT NULL, en INTEGER NOT NULL)');
      await db.insert('corte', <String, Object?>{'van': 0, 'en': 0});
      final Map<String, List<Map<String, Object?>>> antes = await equipo.todo();
      for (final String tabla in antes.keys) {
        for (final String accion in <String>['INSERT', 'UPDATE', 'DELETE']) {
          await db.execute('''
            CREATE TRIGGER corte_${tabla}_$accion AFTER $accion ON $tabla BEGIN
              UPDATE corte SET van = van + 1;
              SELECT RAISE(ABORT, 'corte') FROM corte WHERE van = en;
            END
          ''');
        }
      }

      int cortes = 0;
      for (bool entro = false; !entro;) {
        await db.update('corte', <String, Object?>{'en': cortes + 1});
        try {
          await equipo.almacen
              .incorporar(plan, asientos: <AsientoBitacora>[equipo.asientoPropio()]);
          entro = true;
        } on DatabaseException catch (e) {
          expect('$e', contains('corte'));
          cortes++;
          expect(await equipo.todo(), antes, reason: 'Quedó algo del corte $cortes');
        }
      }

      final Map<String, List<Map<String, Object?>>> despues = await equipo.todo();

      expect(despues.remove('secuencias'), antes['secuencias']);
      for (final String tabla in despues.keys) {
        expect(despues[tabla], isNot(antes[tabla]), reason: 'No se probó ningún corte en $tabla');
      }
      expect(cortes, greaterThan(antes.length));
      expect(huellaDeTodo(await equipo.almacen.foto()), plan.huellaFinal);
    });

    test('lo propio cambió mientras se conversaba: no se guarda nada', () async {
      final Map<String, Future<void> Function(EquipoSqlite, PlanDeFusion)> cambios =
          <String, Future<void> Function(EquipoSqlite, PlanDeFusion)>{
        'cobraron un abono de la venta': (EquipoSqlite e, PlanDeFusion p) =>
            e.abonar(p.ventas.firstWhere((v) => !v.esNuevo).despues.id, 500),
        'corrigieron la venta': (EquipoSqlite e, PlanDeFusion p) =>
            e.corregir(p.ventas.firstWhere((v) => !v.esNuevo).despues.id, precio: 100),
        'corrigieron al cliente': (EquipoSqlite e, PlanDeFusion p) =>
            e.editarCliente(p.clientes.firstWhere((c) => !c.esNuevo).despues.id, 'Otra Ana'),
        'vendieron la cotización': (EquipoSqlite e, PlanDeFusion p) =>
            e.convertir(p.cotizaciones.single.despues.id),
        'ya se había guardado': (EquipoSqlite e, PlanDeFusion p) =>
            e.almacen.incorporar(p, asientos: _sinAsientos),
      };
      for (final MapEntry<String, Future<void> Function(EquipoSqlite, PlanDeFusion)> cambio
          in cambios.entries) {
        final (EquipoSqlite equipo, PlanDeFusion plan) = await unPlanConDeTodo();
        equipo.pasan(const Duration(hours: 3));
        await cambio.value(equipo, plan);
        final Map<String, List<Map<String, Object?>>> antes = await equipo.todo();

        await expectLater(
          equipo.almacen.incorporar(plan, asientos: <AsientoBitacora>[equipo.asientoPropio()]),
          throwsA(isA<LoPropioCambio>()),
          reason: cambio.key,
        );
        expect(await equipo.todo(), antes, reason: cambio.key);
      }
    });

    test('una venta que no está en el plan puede entrar en el medio', () async {
      final (EquipoSqlite equipo, PlanDeFusion plan) = await unPlanConDeTodo();
      final Factura nueva = await equipo.emitir();

      await equipo.almacen.incorporar(plan, asientos: _sinAsientos);

      expect(await equipo.documentos.porId(nueva.id), isNotNull);
    });
  });

  group('la numeración', () {
    test('un teléfono reinstalado sigue donde iba, en las tres cuentas', () async {
      final EquipoSqlite rafael = await _rafael();
      final EquipoSqlite computadora = await _computadora();
      for (int i = 0; i < 3; i++) {
        await rafael.emitir();
      }
      await rafael.cotizar();
      await rafael.cotizar();
      await rafael.registrarCliente('Ana Mora');
      await computadora.emitir();
      await computadora.registrarCliente('Berta Solís');
      await sincronizar(rafael, computadora);

      final EquipoSqlite otraVez = await EquipoSqlite.nuevo(
        EquipoDelNegocio.celularRafael,
        nombre: 'reinstalado',
      );
      await sincronizar(otraVez, computadora);

      expect((await otraVez.emitir()).numero.presentado, 'F-0004');
      expect((await otraVez.cotizar()).numero.presentado, 'C-0003');
      expect((await otraVez.registrarCliente('Carla Rojas')).codigo.valor, 2);

      expect((await computadora.emitir()).numero.presentado, 'F-8001');
      expect((await computadora.cotizar()).numero.presentado, 'C-8000');
      expect((await computadora.registrarCliente('Carla Rojas')).codigo.valor, 8001);
    });

    test('nunca baja, aunque lo recibido sea anterior', () async {
      final EquipoSqlite rafael = await _rafael();
      final EquipoSqlite computadora = await _computadora();
      await rafael.emitir();
      await rafael.cotizar();
      await rafael.registrarCliente('Ana Mora');
      await sincronizar(rafael, computadora);

      await rafael.db.update('secuencias', <String, Object?>{'ultimo_asignado': 40});
      await computadora.emitir();

      await sincronizar(rafael, computadora);

      for (final String serie in <String>['factura', 'cotizacion', 'cliente']) {
        expect(await rafael.ultimo(serie), 40);
      }
      expect((await rafael.emitir()).numero.presentado, 'F-0041');
    });

    test('un respaldo viejo restaurado sigue después de lo que ya había emitido', () async {
      final Directory carpeta = Directory.systemTemp.createTempSync('respaldo');
      addTearDown(() => carpeta.deleteSync(recursive: true));
      final EquipoSqlite rafael = await EquipoSqlite.nuevo(
        EquipoDelNegocio.celularRafael,
        ruta: '${carpeta.path}/hoy.db',
      );
      final EquipoSqlite computadora = await _computadora();
      Future<void> emite(int cuantas) async {
        for (int i = 0; i < cuantas; i++) {
          await rafael.emitir();
        }
      }

      await emite(100);
      File('${carpeta.path}/hoy.db').copySync('${carpeta.path}/respaldo.db');
      await emite(20);
      await sincronizar(rafael, computadora);

      final EquipoSqlite restaurado = await EquipoSqlite.deAntes('${carpeta.path}/respaldo.db');
      expect(await restaurado.ultimo('factura'), 100);
      await sincronizar(restaurado, computadora);

      expect((await restaurado.emitir()).numero.presentado, 'F-0121');
      expect((await restaurado.emitir()).numero.presentado, 'F-0122');
      await restaurado.db.close();
      await rafael.db.close();
    });

    test('un número suelto de su tramo no consume los del medio, y al llegar se lo saltea', () async {
      final EquipoSqlite computadora = await _computadora();
      final ConjuntoDeRegistros sueltos = ConjuntoDeRegistros.de(<Registro>[
        otraVenta(numero: 9999, cliente: null),
        otraVenta(id: 'venta-3', numero: 8001, cliente: null),
        cotizacion(numero: 8000),
        cliente(codigo: 9999),
        cliente(id: 'berta', codigo: 8000, nombre: 'Berta Solís'),
      ]);
      await computadora.almacen.incorporar(
        planDe(await computadora.almacen.foto(), sueltos),
        asientos: _sinAsientos,
      );

      expect((await computadora.emitir()).numero.presentado, 'F-8000');
      expect((await computadora.emitir()).numero.presentado, 'F-8002');
      expect((await computadora.cotizar()).numero.presentado, 'C-8001');
      expect((await computadora.registrarCliente('Carla Rojas')).codigo.valor, 8001);
      expect((await computadora.registrarCliente('Dina Vargas')).codigo.valor, 8002);
    });

    test('con el último ya usado, el tramo avisa y se agota uno antes', () async {
      final EquipoSqlite computadora = await _computadora();
      final SecuenciaDeDocumentosSqlite cuenta = SecuenciaDeDocumentosSqlite(computadora.db);
      Future<int> quedan() async => (await cuenta.estado(SerieDeNumeracion.facturas)).restantes;
      await computadora.almacen.incorporar(
        planDe(
          await computadora.almacen.foto(),
          ConjuntoDeRegistros.de(<Registro>[
            cliente(codigo: 9999),
            otraVenta(numero: 9999, cliente: null),
          ]),
        ),
        asientos: _sinAsientos,
      );
      expect(await quedan(), 1999);
      await computadora.db.update('secuencias', <String, Object?>{'ultimo_asignado': 9997});

      expect(await quedan(), 1);
      expect((await computadora.emitir()).numero.presentado, 'F-9998');
      expect(await quedan(), 0);
      await expectLater(computadora.emitir(), throwsA(isA<SinNumerosDisponibles>()));
      expect((await computadora.registrarCliente('Carla Rojas')).codigo.valor, 9998);
      await expectLater(
          computadora.registrarCliente('Dina Vargas'), throwsA(isA<SinCodigosDisponibles>()));
    });

    test('reinstalado y ya vendiendo: el número repetido no entra', () async {
      final EquipoSqlite rafael = await _rafael();
      final EquipoSqlite computadora = await _computadora();
      await rafael.emitir();
      await sincronizar(rafael, computadora);
      final EquipoSqlite otraVez = await EquipoSqlite.nuevo(
        EquipoDelNegocio.celularRafael,
        nombre: 'reinstalado',
      );
      final PlanDeFusion plan =
          planDe(await otraVez.almacen.foto(), await computadora.almacen.foto());

      expect((await otraVez.emitir()).numero.presentado, 'F-0001');
      final Map<String, List<Map<String, Object?>>> antes = await otraVez.todo();

      await expectLater(
        otraVez.almacen.incorporar(plan, asientos: _sinAsientos),
        throwsA(isA<LoPropioCambio>()),
      );
      expect(await otraVez.todo(), antes);
    });

    for (final (String que, Future<String> Function(EquipoSqlite) hacer, String numero)
        in <(String, Future<String> Function(EquipoSqlite), String)>[
      (
        'un cliente',
        (EquipoSqlite equipo) async =>
            (await equipo.registrarCliente('Ana Mora')).codigo.presentado,
        '0001'
      ),
      (
        'una cotización',
        (EquipoSqlite equipo) async => (await equipo.cotizar()).numero.presentado,
        'C-0001'
      ),
    ]) {
      test('$que que se hizo mientras conversaba, con el número que venía llegando', () async {
        final EquipoSqlite rafael = await _rafael();
        final EquipoSqlite otraVez =
            await EquipoSqlite.nuevo(EquipoDelNegocio.celularRafael, nombre: 'reinstalado');
        expect(await hacer(rafael), numero);
        final PlanDeFusion plan =
            planDe(await otraVez.almacen.foto(), await rafael.almacen.foto());
        expect(await hacer(otraVez), numero);
        final Map<String, List<Map<String, Object?>>> antes = await otraVez.todo();

        await expectLater(
          otraVez.almacen.incorporar(plan, asientos: _sinAsientos),
          throwsA(isA<LoPropioCambio>()),
        );
        expect(await otraVez.todo(), antes);
      });
    }
  });

  test('tres bases que trabajan al azar terminan iguales, en cualquier orden', () async {
    final Map<String, int> veces = <String, int>{};
    for (int semilla = 1; semilla <= 12; semilla++) {
      await _tresEquipos(semilla, veces);
    }
    printOnFailure('$veces');
    for (final String caso in <String>['conflicto', 'aviso', 'día que cambió', 'corregir', 'anular']) {
      expect(veces[caso] ?? 0, greaterThan(5), reason: '$caso: $veces');
    }
  });
}

/// Que otro equipo lo acepte y le quede igual.
Future<void> _llegaSinQuejarse(ConjuntoDeRegistros foto) async {
  final EquipoSqlite vacio =
      await EquipoSqlite.nuevo(EquipoDelNegocio.celularGabriela, nombre: 'vacio');
  await vacio.almacen
      .incorporar(planDe(await vacio.almacen.foto(), foto), asientos: _sinAsientos);
  final ConjuntoDeRegistros quedo = await vacio.almacen.foto();
  expect(quedo.clientes, foto.clientes);
  expect(quedo.ventas, foto.ventas);
}

/// Lo que un negocio en marcha tenía en la versión 13, con los nombres de columna a mano.
Future<void> _sembrarEnLaTrece(Database db) async {
  final String rafael = PersonaDelNegocio.propietario.id;

  const int cuando = 1788712200000;
  await db.insert('dispositivo', <String, Object?>{
    'id': 'eq-viejo',
    'unico': 1,
    'equipo': 'computadora',
    'bloque_desde': 8000,
    'bloque_hasta': 9999,
  });
  for (final String serie in <String>['factura', 'cotizacion', 'cliente']) {
    await db.insert('secuencias', <String, Object?>{'serie': serie, 'ultimo_asignado': 8004});
  }
  await db.insert('clientes', <String, Object?>{
    'id': 'c-1',
    'codigo': 8000,
    'nombre': ' Ana  Mora ',
    'whatsapp': '',
    'creado_en': cuando,
  });
  for (final (String id, int numero, String estado, bool fiada) in <(String, int, String, bool)>[
    ('f-1', 8001, 'EMITIDA', false),
    ('f-2', 8002, 'FIADA', true),
    ('f-3', 8003, 'ANULADA', false),
    ('f-4', 8004, 'ANULADA', true),
  ]) {
    await db.insert('documentos', <String, Object?>{
      'id': id,
      'tipo': 'FACTURA',
      'serie': 'factura',
      'numero': numero,
      'cliente_id': fiada ? 'c-1' : null,
      'usuario_id': rafael,
      'dispositivo_id': 'eq-viejo',
      'fecha_hora': cuando,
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
    if (fiada) {
      await db.insert('cuentas_por_cobrar', <String, Object?>{
        'id': 'k-$id',
        'documento_id': id,
        'cliente_id': 'c-1',
        'monto_original': 45000,
        'saldo': 30000,
        'estado': estado == 'ANULADA' ? 'ANULADA' : 'ABIERTA',
      });
      await db.insert('abonos', <String, Object?>{
        'id': 'a-$id',
        'cuenta_id': 'k-$id',
        'forma': 'SINPE',
        'monto': 15000,
        'fecha_hora': cuando,
        'dia_contable': '2026-09-06',
      });
    }
    if (estado == 'ANULADA') {
      await db.insert('anulaciones', <String, Object?>{
        'id': 'an-$id',
        'documento_id': id,
        'usuario_id': rafael,
        'motivo': 'Se registró\ndos veces ',
        'fecha_hora': cuando + 1000,
      });
    }
  }
}

/// Un mundo de tres equipos que trabajan y se cruzan de a dos, y al final se emparejan todos.
Future<void> _tresEquipos(int semilla, Map<String, int> veces) async {
  final Random azar = Random(semilla);
  void contar(String caso, [int cuantas = 1]) => veces[caso] = (veces[caso] ?? 0) + cuantas;
  final List<EquipoSqlite> equipos = <EquipoSqlite>[
    for (final EquipoDelNegocio uno in EquipoDelNegocio.values) await EquipoSqlite.nuevo(uno),
  ];

  Future<void> juntar(EquipoSqlite uno, EquipoSqlite otro) async {
    final Map<String, String> antes = <String, String>{
      for (final String dia in await _dias(uno)) dia: await _cierre(uno, dia),
    };
    final (PlanDeFusion plan, _) = await sincronizar(uno, otro);
    contar('conflicto', plan.conflictos.length);
    contar('aviso', plan.avisos.length);
    contar('día que cambió', plan.diasQueCambian.length);

    final Set<String> cambiaron = <String>{
      for (final String dia in await _dias(uno))
        if (await _cierre(uno, dia) != (antes[dia] ?? '0 0 0 [0, 0, 0]')) dia,
    };
    expect(plan.diasQueCambian.map((DiaContable d) => d.texto).toSet(), cambiaron,
        reason: 'semilla $semilla');
  }

  for (final EquipoSqlite equipo in equipos) {
    await equipo.db.insert('bitacora', <String, Object?>{
      'id': '_-${equipo.ids.nuevo()}',
      'momento': azar.nextInt(1000),
      'tipo': 'cliente.corregido',
      'detalle': '0001',
    });
  }
  await equipos[0].registrarCliente('Ana Mora');
  await equipos[0].emitir(
    cliente: (await equipos[0].clientes.todos()).first.id,
    precio: 20000,
    pagado: 0,
  );
  await juntar(equipos[0], equipos[2]);
  await juntar(equipos[1], equipos[2]);

  for (int i = 0; i < 22; i++) {
    final Duration pasa = Duration(minutes: <int>[1, 30, 26 * 60][azar.nextInt(3)]);
    for (final EquipoSqlite uno in equipos) {
      uno.pasan(pasa);
    }
    if (azar.nextInt(7) == 0) {
      final List<EquipoSqlite> dos = (equipos.toList()..shuffle(azar)).take(2).toList();
      await juntar(dos[0], dos[1]);
    } else {
      contar(await _trabajar(equipos[azar.nextInt(3)], azar));
    }
  }

  final [EquipoSqlite uno, EquipoSqlite medio, EquipoSqlite otro] = equipos.toList()
    ..shuffle(azar);
  await juntar(uno, medio);
  await juntar(otro, medio);
  await juntar(uno, medio);

  final String huella = huellaDeTodo(await uno.almacen.foto());
  final Map<String, Object?> numeros = await _numeros(uno);
  for (final EquipoSqlite equipo in <EquipoSqlite>[medio, otro]) {
    expect(huellaDeTodo(await equipo.almacen.foto()), huella, reason: 'semilla $semilla');
    expect(await _numeros(equipo), numeros, reason: 'semilla $semilla');
  }

  for (final EquipoSqlite equipo in equipos) {
    for (final Map<String, Object?> fila in await equipo.db.query('bitacora')) {
      final String deCual = (fila['id']! as String).split('-').first;
      expect(
        fila['equipo'],
        deCual == '_' ? isNull : EquipoDelNegocio.values.byName(deCual).clave,
        reason: 'semilla $semilla: $fila',
      );
    }
  }
}

/// Hace una cosa al azar por los casos de uso, y dice cuál.
Future<String> _trabajar(EquipoSqlite equipo, Random azar) async {
  T una<T>(List<T> de) => de[azar.nextInt(de.length)];
  final List<String> clientes = (await equipo.clientes.todos()).map((Cliente c) => c.id).toList()
    ..sort();
  final ConjuntoDeRegistros foto = await equipo.almacen.foto();
  final List<String> vivas = <String>[
    for (final String id in foto.ventas.keys.toList()..sort())
      if (!foto.ventas[id]!.version.estaAnulada) id,
  ];
  final int precio = 1000 * (1 + azar.nextInt(30));
  final String? cliente = azar.nextInt(4) == 0 ? null : una(clientes);
  final int? pagado = cliente == null ? null : una(<int?>[null, 0, precio ~/ 2]);
  switch (azar.nextInt(9)) {
    case 0:
      await equipo.registrarCliente(una(<String>['Ana Mora', 'Berta Solís']));
      return 'registrar';
    case 1:
      await equipo.editarCliente(una(clientes), una(<String>['Ana Mora', 'Ana María', 'Berta']));
      return 'editar';
    case 2:
      await equipo.convertir((await equipo.cotizar(precio: precio)).id);
      return 'convertir';
    case 3 || 4:
      await equipo.emitir(
        cliente: cliente,
        precio: precio,
        pagado: pagado,
        forma: una(FormaDePago.values),
      );
      return 'emitir';
    case 5 || 6:
      final List<String> conSaldo =
          vivas.where((String id) => foto.ventas[id]!.saldo != Colones.cero).toList();
      if (conSaldo.isEmpty) {
        return 'nada';
      }
      final String id = una(conSaldo);
      final int saldo = foto.ventas[id]!.saldo.monto;
      await equipo.abonar(id, azar.nextBool() ? saldo : 1 + azar.nextInt(saldo));
      return 'abonar';
    case 7:
      if (vivas.isEmpty) {
        return 'nada';
      }
      final String id = una(vivas);
      final int abonado = foto.ventas[id]!.abonado.monto;

      await equipo.corregir(
        id,
        precio: abonado + precio,
        pagado: abonado == 0 ? pagado : precio ~/ 2,
        cliente: abonado == 0 ? cliente : foto.ventas[id]!.clienteDeLaCuenta,
      );
      return 'corregir';
    default:
      if (vivas.isEmpty) {
        return 'nada';
      }
      await equipo.anular(una(vivas));
      return 'anular';
  }
}
