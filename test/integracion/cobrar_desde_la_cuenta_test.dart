import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/entrada/boton_de_inicio.dart';
import 'package:fertelotrae/adaptadores/entrada/cobro_de_factura.dart';
import 'package:fertelotrae/adaptadores/entrada/guardar_el_pdf.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_abono_registrado.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_deudores.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_facturas.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_abono.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/compartidor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';
import 'equipo_sqlite.dart';

final Sesion _rafael = Sesion(
  idUsuario: PersonaDelNegocio.propietario.id,
  nombre: 'Rafael',
  rol: PersonaDelNegocio.propietario.rol,
);

/// El repositorio de verdad, con fallo y con espera a pedido.
class _Cuentas implements RepositorioCuentasPorCobrar {
  _Cuentas(this._de);

  final RepositorioCuentasPorCobrar _de;
  bool fallaElDetalle = false;
  bool fallaAlGuardar = false;
  Completer<void>? puerta;
  int intentos = 0;

  @override
  Future<List<Abono>> abonosDe(String documentoId) async =>
      _de.abonosDe(documentoId);

  @override
  Future<List<CuentaDeLaDeuda>> deudaDe(String clienteId) async =>
      fallaElDetalle ? throw StateError('database is locked') : _de.deudaDe(clienteId);

  @override
  Future<List<DeudaDeCliente>> quienesDeben() => _de.quienesDeben();

  @override
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId) async {
    intentos++;
    await puerta?.future;
    return _de.cuentaDeFactura(documentoId);
  }

  @override
  Future<void> registrarAbono(Abono abono, CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async =>
      fallaAlGuardar
          ? throw StateError('disk I/O error')
          : _de.registrarAbono(abono, cuenta, uow);

  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) => throw UnimplementedError();

  @override
  Future<void> anular(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) => throw UnimplementedError();

  @override
  Future<Colones> saldoDe(String clienteId) => throw UnimplementedError();
}

/// El motor de verdad, que a pedido lanza cuando ya confirmó.
class _Motor implements MotorTransaccional {
  _Motor(this._de);

  final MotorTransaccional _de;
  bool fallaDespuesDeConfirmar = false;

  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) async {
    final T resultado = await _de.enTransaccion<T>(trabajo);
    return fallaDespuesDeConfirmar ? throw StateError('la respuesta no llegó') : resultado;
  }
}

/// Guarda con qué abonos se pidió cada papel, y falla a pedido.
class _Papeles implements GeneradorPDF {
  final List<AbonosImpresos?> pedidos = <AbonosImpresos?>[];
  bool falla = false;
  Completer<void>? puerta;

  @override
  Future<Uint8List> generar(Documento documento, ClienteImpreso? cliente, AbonosImpresos? abonos) async {
    pedidos.add(abonos);
    await puerta?.future;
    return falla ? throw StateError('la tipografía no cargó') : Uint8List.fromList(<int>[37, 80]);
  }
}

class _Compartidor implements CompartidorDeArchivo {
  final List<String> nombres = <String>[];
  bool falla = false;

  @override
  Future<bool> compartirPdf(Uint8List bytes, String nombreArchivo) async {
    if (falla) {
      throw StateError('el selector del sistema no abrió');
    }
    nombres.add(nombreArchivo);
    return true;
  }
}

/// El diálogo de guardar, abierto hasta que se complete [puerta].
class _Guardador implements GuardadorDeArchivo {
  final List<String> nombres = <String>[];
  Completer<void>? puerta;

  @override
  Future<ResultadoDeGuardado> guardar(Uint8List bytes, String nombreSugerido) async {
    nombres.add(nombreSugerido);
    await puerta?.future;
    return ResultadoDeGuardado.guardado;
  }
}

class _Mundo {
  _Mundo(this.equipo, this.ana) : cuentas = _Cuentas(equipo.cuentas);

  final EquipoSqlite equipo;
  final Cliente ana;
  final _Cuentas cuentas;
  final _Papeles papeles = _Papeles();
  final _Compartidor compartidor = _Compartidor();
  final _Guardador guardador = _Guardador();
  late final _Motor motor = _Motor(MotorTransaccionalSqlite(equipo.db));

  Widget pantalla() => PantallaDeDeudores(
        sesion: _rafael,
        controlDeAcceso: ControlDeAcceso(
          repositorioUsuarios: RepositorioUsuariosEnMemoria(),
          segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
          bitacora: BitacoraSqlite(equipo.db),
          reloj: equipo.reloj,
          identificadores: equipo.ids,
          autenticacion: Autenticacion(DerivadorFalso()),
        ),
        consultar: ConsultarCuentasPorCobrar(cuentas),
        paraCobrar: ParaCobrar(
          registrarAbono: RegistrarAbono(
            cuentas: cuentas,
            documentos: equipo.documentos,
            ejecutor: EjecutorDeTransacciones(motor),
            reloj: equipo.reloj,
          ),
          consultar: ConsultarFacturas(
            repositorio: equipo.documentos,
            pdf: papeles,
            clientes: equipo.clientes,
            cuentas: cuentas,
            reloj: equipo.reloj,
            compartidor: compartidor,
            guardador: guardador,
          ),
          identificadores: equipo.ids,
        ),
      );

  Future<Factura> fiar(int precio) => equipo.emitir(cliente: ana.id, precio: precio, pagado: 0);

  Future<List<Map<String, Object?>>> abonos() => equipo.db.query('abonos', orderBy: 'monto');

  Future<String> estadoDe(Factura f) async => (await equipo.db.query('documentos',
          columns: <String>['estado'], where: 'id = ?', whereArgs: <Object?>[f.id]))
      .single['estado']! as String;
}

Future<_Mundo> _mundo() async {
  final EquipoSqlite equipo = await EquipoSqlite.nuevo(
    EquipoDelNegocio.celularRafael,
    fabrica: databaseFactoryFfiNoIsolate,
  );
  return _Mundo(equipo, await equipo.registrarCliente('Ana Mora', whatsapp: '8888-8888'));
}

Future<void> _tocar(WidgetTester t, Finder donde) async {
  await t.ensureVisible(donde);
  await t.pumpAndSettle();
  await t.tap(donde);
  await t.pumpAndSettle();
}

final Finder _cobrar = find.widgetWithText(FilledButton, 'Cobrar');
final Finder _monto = find.byKey(const Key('monto-del-abono'));
final Finder _registrar = find.byKey(const Key('registrar-abono'));

/// Hasta la cuenta de Ana.
Future<void> _abrirLaCuenta(WidgetTester t, _Mundo m, {Size talla = const Size(800, 2000)}) async {
  t.view.physicalSize = talla;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: m.pantalla()));
  await t.pumpAndSettle();
  await _tocar(t, find.byKey(Key('deudor-${m.ana.id}')));
}

/// Cobra todo, confirmando la pregunta.
Future<void> _pagarTodo(WidgetTester t) async {
  await _tocar(t, find.byKey(const Key('pagar-todo')));
  await _tocar(t, find.byKey(const Key('confirmar-pagar-todo')));
}

/// Cierra la pantalla del abono registrado, y vuelve a la cuenta.
Future<void> _terminar(WidgetTester t) => _tocar(t, find.byKey(const Key('terminar-abono')));

String _texto(WidgetTester t, String clave) => t.widget<Text>(find.byKey(Key(clave))).data!;

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('una parte: queda como abono de esa factura, y todo lo que se ve baja',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final Factura f = await m.fiar(25000);
    await _abrirLaCuenta(t, m);

    await _tocar(t, _cobrar);
    expect(_texto(t, 'saldo-por-cobrar'), 'Debe ₡25 000');
    await t.enterText(_monto, '10000');
    await _tocar(t, find.byKey(const Key('forma-abono-SINPE')));
    await _tocar(t, _registrar);

    final Map<String, Object?> abono = (await m.abonos()).single;
    expect(abono['monto'], 10000);
    expect(abono['forma'], 'SINPE');
    expect(abono['cuenta_id'], (await m.equipo.cuentas.cuentaDeFactura(f.id))!.id);
    expect(await m.estadoDe(f), 'FIADA');

    expect(find.byType(PantallaDeCobro), findsNothing);
    expect(find.widgetWithText(AppBar, f.numero.presentado), findsOneWidget);
    expect(_texto(t, 'abono-registrado'), 'Abono registrado: ₡10 000');
    expect(_texto(t, 'saldo-tras-el-abono'), 'Queda debiendo ₡15 000');
    expect(find.byKey(const Key('error-del-papel')), findsNothing);
    expect(m.papeles.pedidos.single!.este!.abono.monto, '₡10 000');
    expect(m.papeles.pedidos.single!.saldo, '₡15 000');
    expect(m.compartidor.nombres, isEmpty);

    await _tocar(t, find.byKey(const Key('ver-papel-del-abono')));
    await _tocar(t, find.byKey(const Key('guardar-papel-del-abono')));
    expect(m.compartidor.nombres, <String>['${f.numero.presentado} abono 1.pdf']);
    expect(m.guardador.nombres, m.compartidor.nombres);
    expect(m.papeles.pedidos, hasLength(1));

    await _terminar(t);
    expect(_texto(t, 'resultado-del-cobro'),
        'Se registraron ₡10 000 a la factura ${f.numero.presentado}. Queda debiendo ₡15 000.');
    expect(_texto(t, 'debe-en-total'), 'Debe ₡15 000');
    expect(find.text('Abonado a esta factura: ₡10 000'), findsOneWidget);

    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Total por cobrar: ₡15 000'), findsOneWidget);
  });

  testWidgets('todo: la factura queda pagada y sale de las cuentas por cobrar',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final Factura f = await m.fiar(25000);
    await m.equipo.abonar(f.id, 5000);
    await _abrirLaCuenta(t, m);

    await _tocar(t, _cobrar);
    await _tocar(t, find.byKey(const Key('forma-abono-SINPE')));

    await t.enterText(_monto, '3000');
    expect(find.widgetWithText(OutlinedButton, 'Pagar todo: ₡20 000'), findsOneWidget);
    await _tocar(t, find.byKey(const Key('pagar-todo')));
    expect(find.text('¿Registrar ₡20 000?'), findsOneWidget);
    expect(find.textContaining('Forma de pago: SINPE Móvil. La factura F-0001'), findsOneWidget);
    await _tocar(t, find.byKey(const Key('cancelar-pagar-todo')));
    expect(await m.abonos(), hasLength(1), reason: 'cancelar no guarda nada');
    expect(find.byType(PantallaDeCobro), findsOneWidget);
    await _pagarTodo(t);

    final Map<String, Object?> abono = (await m.abonos()).last;
    expect(abono['monto'], 20000);
    expect(abono['forma'], 'SINPE');
    expect(await m.estadoDe(f), 'PAGADA');
    expect(_texto(t, 'saldo-tras-el-abono'), 'La factura quedó pagada, sin saldo pendiente');
    expect(m.papeles.pedidos.single!.este!.numero, 2);
    expect(m.papeles.pedidos.single!.saldo, isNull);
    await _terminar(t);
    expect(_texto(t, 'resultado-del-cobro'),
        'Se registraron ₡20 000. La factura ${f.numero.presentado} quedó pagada.');
    expect(find.byKey(const Key('ya-no-debe')), findsOneWidget);
    expect(_cobrar, findsNothing);

    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('nadie-debe')), findsOneWidget);
  });

  testWidgets('con varias facturas, el cobro cae en la que se eligió', (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final Factura una = await m.fiar(10000);
    m.equipo.pasan(const Duration(days: 1));
    final Factura otra = await m.fiar(30000);
    await _abrirLaCuenta(t, m);

    final CuentaPorCobrar deUna = (await m.equipo.cuentas.cuentaDeFactura(una.id))!;
    await _tocar(t, find.byKey(Key('cobrar-${deUna.id}')));
    expect(find.text('Cobrar ${una.numero.presentado}'), findsOneWidget);
    await _pagarTodo(t);
    expect(find.widgetWithText(AppBar, una.numero.presentado), findsOneWidget);
    await _terminar(t);

    expect(await m.estadoDe(una), 'PAGADA');
    expect(await m.estadoDe(otra), 'FIADA');
    expect((await m.equipo.cuentas.cuentaDeFactura(otra.id))!.saldo, Colones.de(30000));
    expect(_texto(t, 'debe-en-total'), 'Debe ₡30 000');
  });

  testWidgets('más de lo que debe, cero o vacío: lo dice, no guarda y deja corregir',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);

    await _tocar(t, _registrar);
    expect(_texto(t, 'error-del-abono'), pideElMonto);
    await t.enterText(_monto, '0');
    await _tocar(t, _registrar);
    expect(_texto(t, 'error-del-abono'), pideElMonto);
    await t.enterText(_monto, '25001');
    await _tocar(t, _registrar);
    expect(_texto(t, 'error-del-abono'), contains('Corrija el monto'));
    expect(await m.abonos(), isEmpty);

    await t.enterText(_monto, '25000');
    await _tocar(t, _registrar);
    expect(await m.abonos(), hasLength(1));
  });

  testWidgets('dos toques abren un cobro y guardan un abono', (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.fiar(25000);
    await _abrirLaCuenta(t, m);

    final VoidCallback abrir = t.widget<FilledButton>(_cobrar).onPressed!;
    abrir();
    abrir();
    await t.pumpAndSettle();
    await t.enterText(_monto, '10000');
    m.cuentas.puerta = Completer<void>();
    final VoidCallback registrar = t.widget<FilledButton>(_registrar).onPressed!;
    registrar();
    registrar();
    await t.pump();
    expect(t.widget<FilledButton>(_registrar).onPressed, isNull);

    expect(t.widget<TextField>(_monto).enabled, isFalse);
    expect(t.widget<OutlinedButton>(find.byKey(const Key('pagar-todo'))).onPressed, isNull);

    await t.tap(find.byType(BotonDeInicio));
    await t.pump();
    expect(find.text('Se está guardando: espere a que termine.'), findsOneWidget);
    expect(find.byType(PantallaDeCobro), findsOneWidget);
    await t.pageBack();
    await t.pump();
    expect(find.byType(PantallaDeCobro), findsOneWidget);
    m.cuentas.puerta!.complete();
    await t.pumpAndSettle();
    expect(m.papeles.pedidos, hasLength(1));
    await _terminar(t);
    expect(find.byKey(const Key('resultado-del-cobro')), findsOneWidget);

    expect(m.cuentas.intentos, 1);
    expect(await m.abonos(), hasLength(1));
    expect(find.byType(PantallaDeCobro), findsNothing);
  });

  testWidgets('si entró otro abono mientras tanto, no cobra ni una parte, y vuelve con el saldo de hoy',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final Factura f = await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);
    await m.equipo.abonar(f.id, 10000);

    await t.enterText(_monto, '10000');
    await _tocar(t, _registrar);
    expect(await m.abonos(), hasLength(1), reason: 'cabía, y se estaba cobrando sobre otra deuda');
    expect(_texto(t, 'resultado-del-cobro'), 'Factura F-0001. ${AbonoConDeudaCambiada.mensaje}');
    expect(_texto(t, 'debe-en-total'), 'Debe ₡15 000');
  });

  testWidgets('si el fallo llega después de guardar, reintentar no cobra dos veces',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);
    await t.enterText(_monto, '10000');
    m.motor.fallaDespuesDeConfirmar = true;
    await _tocar(t, _registrar);
    expect(_texto(t, 'error-del-abono'), 'No se pudo registrar el abono. Intente de nuevo.');
    expect(await m.abonos(), hasLength(1));

    m.motor.fallaDespuesDeConfirmar = false;
    await _tocar(t, _registrar);
    expect(await m.abonos(), hasLength(1));
    expect(_texto(t, 'resultado-del-cobro'), 'Factura F-0001. ${AbonoConDeudaCambiada.mensaje}');
    expect(_texto(t, 'debe-en-total'), 'Debe ₡15 000');
  });

  testWidgets('con muchas facturas, el resultado se ve aunque se cobre la última',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    for (int i = 0; i < 10; i++) {
      await m.fiar(5000);
    }
    await _abrirLaCuenta(t, m, talla: const Size(360, 700));
    await t.drag(find.byType(ListView).last, const Offset(0, -900));
    await t.pumpAndSettle();
    await _tocar(t, _cobrar.last);
    await t.enterText(_monto, '1000');
    await _tocar(t, _registrar);
    await _terminar(t);

    expect(find.byKey(const Key('resultado-del-cobro')).hitTestable(), findsOneWidget);
    expect(_texto(t, 'debe-en-total'), 'Debe ₡49 000');
  });

  testWidgets('salir después de un fallo relee la cuenta', (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);
    await t.enterText(_monto, '10000');
    m.motor.fallaDespuesDeConfirmar = true;
    await _tocar(t, _registrar);
    await t.pageBack();
    await t.pumpAndSettle();
    await _tocar(t, find.byKey(const Key('salir-sin-guardar')));

    expect(_texto(t, 'debe-en-total'), 'Debe ₡15 000');
    expect(find.byKey(const Key('resultado-del-cobro')), findsNothing);
  });

  testWidgets('si la deuda pasó a otro cliente, o la venta se anuló, no cobra y lo dice',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final Factura f = await m.fiar(25000);
    m.equipo.pasan(const Duration(days: 1));
    final Factura anulada = await m.fiar(7000);
    final Cliente bea = await m.equipo.registrarCliente('Bea Solís', whatsapp: '7777-7777');
    await _abrirLaCuenta(t, m);

    final CuentaPorCobrar deF = (await m.equipo.cuentas.cuentaDeFactura(f.id))!;
    await _tocar(t, find.byKey(Key('cobrar-${deF.id}')));
    await t.enterText(_monto, '1000');
    await m.equipo.db.update('cuentas_por_cobrar', <String, Object?>{'cliente_id': bea.id},
        where: 'id = ?', whereArgs: <Object?>[deF.id]);
    await _tocar(t, _registrar);
    expect(_texto(t, 'resultado-del-cobro'), 'Factura F-0001. ${AbonoConDeudaCambiada.mensaje}');
    expect(_texto(t, 'debe-en-total'), 'Debe ₡7 000');

    await _tocar(t, _cobrar);
    await t.enterText(_monto, '1000');
    await m.equipo.anular(anulada.id);
    await _tocar(t, _registrar);
    expect(_texto(t, 'resultado-del-cobro'), 'Factura F-0002. ${AbonoSinDeuda.mensaje}');
    expect(find.byKey(const Key('ya-no-debe')), findsOneWidget);
    expect(await m.abonos(), isEmpty);
  });

  testWidgets('si se saldó mientras tanto, vuelve y lo dice', (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final Factura f = await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);
    await t.enterText(_monto, '1000');
    await m.equipo.abonar(f.id, 25000);
    await _tocar(t, _registrar);

    expect(_texto(t, 'resultado-del-cobro'), 'Factura F-0001. ${AbonoConDeudaCambiada.mensaje}');
    expect(find.byKey(const Key('ya-no-debe')), findsOneWidget);
    expect(await m.abonos(), hasLength(1));
  });

  testWidgets('si guarda y no se puede releer, no deja a la vista la deuda vieja',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);
    await t.enterText(_monto, '10000');
    m.cuentas.fallaElDetalle = true;
    await _tocar(t, _registrar);
    await _terminar(t);

    expect(_texto(t, 'resultado-del-cobro'), contains('Se registraron ₡10 000'));
    expect(find.byKey(const Key('error-detalle')), findsOneWidget);
    expect(find.byKey(const Key('debe-en-total')), findsNothing);
    expect(_cobrar, findsNothing, reason: 'cobrar sobre un saldo viejo sería cobrar dos veces');

    m.cuentas.fallaElDetalle = false;
    await _tocar(t, find.byKey(const Key('reintentar-detalle')));
    expect(_texto(t, 'debe-en-total'), 'Debe ₡15 000');
    expect(_cobrar, findsOneWidget);
  });

  testWidgets('si falla al guardar, no queda nada y se puede reintentar', (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final Factura f = await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);
    m.cuentas.fallaAlGuardar = true;
    await _pagarTodo(t);

    expect(_texto(t, 'error-del-abono'), 'No se pudo registrar el abono. Intente de nuevo.');
    expect(await m.abonos(), isEmpty);
    expect(await m.estadoDe(f), 'FIADA');

    m.cuentas.fallaAlGuardar = false;
    await _pagarTodo(t);
    expect(await m.estadoDe(f), 'PAGADA');
  });

  testWidgets('con un monto escrito, salir pregunta; sin nada, no', (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.byType(PantallaDeCobro), findsNothing);
    expect(find.byKey(const Key('resultado-del-cobro')), findsNothing);

    await _tocar(t, _cobrar);
    await t.enterText(_monto, '10000');
    await _tocar(t, find.byTooltip('Ir al inicio'));
    await _tocar(t, find.byKey(const Key('seguir-corrigiendo')));
    expect(t.widget<TextField>(_monto).controller!.text, '10000');
    await t.pageBack();
    await t.pumpAndSettle();
    await _tocar(t, find.byKey(const Key('salir-sin-guardar')));
    expect(find.byType(PantallaDeCobro), findsNothing);
    expect(await m.abonos(), isEmpty);
  });

  testWidgets('en 320x568 con la letra al doble se cobra igual, y el lector dice cuál factura',
      (WidgetTester t) async {
    final SemanticsHandle lector = t.ensureSemantics();
    final _Mundo m = await _mundo();
    final Factura f = await m.fiar(25000);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await _abrirLaCuenta(t, m, talla: const Size(320, 568));

    final Finder boton = find.bySemanticsLabel('Cobrar ${f.numero.presentado}');
    await t.scrollUntilVisible(boton, 150);
    await _tocar(t, boton);

    expect(find.bySemanticsLabel('Cómo paga'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Cómo paga.+', dotAll: true)), findsNothing);

    expect(t.getSemantics(find.byType(EditableText)).rect.height, lessThan(200));
    await t.scrollUntilVisible(find.byKey(const Key('pagar-todo')), 150,
        scrollable: find.byType(Scrollable).first);
    await _pagarTodo(t);

    expect(await m.estadoDe(f), 'PAGADA');
    await _tocar(t, find.byKey(const Key('ver-papel-del-abono')));
    expect(m.compartidor.nombres, hasLength(1));
    await _terminar(t);
    expect(find.byKey(const Key('ya-no-debe')), findsOneWidget);
    lector.dispose();
  });

  testWidgets('si el papel falla, dice que el abono quedó guardado, y reintentar no cobra',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);
    await t.enterText(_monto, '10000');
    m.papeles.falla = true;
    await _tocar(t, _registrar);

    expect(await m.abonos(), hasLength(1));
    expect(_texto(t, 'abono-registrado'), 'Abono registrado: ₡10 000');
    expect(_texto(t, 'error-del-papel'),
        'El abono quedó guardado: no lo cobre otra vez. No se pudo producir el documento. Intente de nuevo.');
    expect(find.byKey(const Key('ver-papel-del-abono')), findsNothing);

    m.papeles.falla = false;
    await _tocar(t, find.byKey(const Key('reintentar-papel')));
    expect(find.byKey(const Key('error-del-papel')), findsNothing);
    m.compartidor.falla = true;
    await _tocar(t, find.byKey(const Key('ver-papel-del-abono')));
    expect(_texto(t, 'error-del-papel'), startsWith('El abono quedó guardado: no lo cobre otra vez.'));
    m.compartidor.falla = false;
    await _tocar(t, find.byKey(const Key('ver-papel-del-abono')));
    expect(find.byKey(const Key('error-del-papel')), findsNothing);
    expect(m.compartidor.nombres, <String>['F-0001 abono 1.pdf']);
    expect(await m.abonos(), hasLength(1));
  });

  testWidgets('si falta el cliente, lo dice sin negar el abono', (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);
    await t.enterText(_monto, '10000');
    await m.equipo.db.execute('PRAGMA foreign_keys = OFF');
    await m.equipo.db.delete('clientes', where: 'id = ?', whereArgs: <Object?>[m.ana.id]);
    await _tocar(t, _registrar);

    expect(_texto(t, 'error-del-papel'),
        'El abono quedó guardado: no lo cobre otra vez. ${avisoDeClienteAusente('esta factura')}');
  });

  testWidgets('mientras se prepara el papel lo dice, y ya se puede terminar', (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);
    await t.enterText(_monto, '10000');
    m.papeles.puerta = Completer<void>();
    await _tocar(t, _registrar);

    expect(find.text('Preparando el documento…'), findsOneWidget);
    expect(find.byKey(const Key('reintentar-papel')), findsNothing);
    await _terminar(t);
    m.papeles.puerta!.complete();
    await t.pumpAndSettle();
    expect(_texto(t, 'debe-en-total'), 'Debe ₡15 000');
  });

  testWidgets('con el PDF guardándose no se sale, y no se piden dos', (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);
    await t.enterText(_monto, '10000');
    await _tocar(t, _registrar);
    m.guardador.puerta = Completer<void>();
    final VoidCallback guardar =
        t.widget<OutlinedButton>(find.byKey(const Key('guardar-papel-del-abono'))).onPressed!;
    guardar();
    guardar();
    await t.pump();

    expect(m.guardador.nombres, hasLength(1));
    for (final String clave in <String>['guardar-papel-del-abono', 'terminar-abono']) {
      expect(t.widget<OutlinedButton>(find.byKey(Key(clave))).onPressed, isNull, reason: clave);
    }
    expect(t.widget<FilledButton>(find.byKey(const Key('ver-papel-del-abono'))).onPressed, isNull);
    await t.tap(find.byType(BotonDeInicio));
    await t.pump();
    expect(find.text('Se está guardando: espere a que termine.'), findsOneWidget);
    await t.pageBack();
    await t.pump();
    expect(find.byType(PantallaDeAbonoRegistrado), findsOneWidget);

    m.guardador.puerta!.complete();
    await t.pumpAndSettle();
    await _terminar(t);
    expect(find.byType(PantallaDeAbonoRegistrado), findsNothing);
  });

  testWidgets('cerrar la pregunta tocando afuera, o con «atrás», no cobra', (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);

    for (final bool conAtras in <bool>[false, true]) {
      await _tocar(t, find.byKey(const Key('pagar-todo')));
      expect(find.byType(AlertDialog), findsOneWidget);
      if (conAtras) {
        await t.binding.handlePopRoute();
      } else {
        await t.tapAt(const Offset(5, 5));
      }
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(await m.abonos(), isEmpty, reason: conAtras ? 'atrás' : 'afuera');
    }
  });

  testWidgets('tocar los dos botones a la vez atiende uno solo', (WidgetTester t) async {
    for (final bool primeroTodo in <bool>[false, true]) {
      final _Mundo m = await _mundo();
      await m.fiar(25000);
      await _abrirLaCuenta(t, m);
      await _tocar(t, _cobrar);
      await t.enterText(_monto, '10000');
      final VoidCallback todo =
          t.widget<OutlinedButton>(find.byKey(const Key('pagar-todo'))).onPressed!;
      final VoidCallback parte = t.widget<FilledButton>(_registrar).onPressed!;
      for (final VoidCallback tocar in primeroTodo ? <VoidCallback>[todo, parte] : <VoidCallback>[parte, todo]) {
        tocar();
      }
      await t.pumpAndSettle();

      expect(find.byType(AlertDialog), primeroTodo ? findsOneWidget : findsNothing);
      expect(await m.abonos(), hasLength(primeroTodo ? 0 : 1));
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('dos toques al confirmar «Pagar todo» cobran una vez', (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.fiar(25000);
    await _abrirLaCuenta(t, m);
    await _tocar(t, _cobrar);
    final VoidCallback todo =
        t.widget<OutlinedButton>(find.byKey(const Key('pagar-todo'))).onPressed!;
    todo();
    todo();
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await _tocar(t, find.byKey(const Key('confirmar-pagar-todo')));

    expect(m.cuentas.intentos, 1);
    expect(await m.abonos(), hasLength(1));
    expect(m.papeles.pedidos, hasLength(1));
  });
}
