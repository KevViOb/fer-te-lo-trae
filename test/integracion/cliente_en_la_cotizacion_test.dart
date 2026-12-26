import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/iniciar_sesion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'aplicacion_armada.dart';
import 'lector_de_pdf.dart';

final Finder _buscador = find.byKey(const Key('buscar-cliente'));
final Finder _elegido = find.byKey(const Key('cliente-elegido'));

Finder _enElElegido(String texto) => find.descendant(of: _elegido, matching: find.text(texto));

Future<Sesion> _sesion(AplicacionArmada app) async =>
    ((await app.d.iniciarSesion.ejecutar(nombre: 'rafael', contrasena: claveDePrueba))
            as SesionIniciada)
        .sesion;

Future<Cliente> _registrar(AplicacionArmada app, String nombre) async {
  late Cliente cliente;
  await app.t.runAsync(() async {
    final Sesion s = await _sesion(app);
    cliente = await app.d.registrarCliente.ejecutar(
      await app.d.controlDeAcceso.autorizar(s, Accion.administrarClientes) as PermisoSimple,
      s.idUsuario,
      DatosDeCliente(nombre: nombre),
    );
  });
  return cliente;
}

Future<List<Map<String, Object?>>> _filas(AplicacionArmada app, String tipo) async =>
    (await app.t.runAsync(() => app.db.query('documentos',
        where: 'tipo = ?', whereArgs: <Object>[tipo], orderBy: 'numero')))!;

/// Lo que dice el papel de la única cotización, producido otra vez desde lo guardado.
Future<Uint8List> _papelDeLaCotizacion(AplicacionArmada app) async {
  final String id = (await _filas(app, 'COTIZACION')).single['id']! as String;
  late Uint8List papel;
  await app.t.runAsync(() async {
    final Sesion s = await _sesion(app);
    final PermisoConcedido permiso = await app.d.controlDeAcceso
        .autorizar(s, Accion.consultarCotizaciones) as PermisoConcedido;
    final Cotizacion c =
        (await app.d.consultarCotizaciones.detalleDe(permiso, s.idUsuario, id))!;
    papel = await app.d.consultarCotizaciones.documentoDe(permiso, s.idUsuario, c);
  });
  return papel;
}

Future<Uint8List> _papelDeLaFactura(AplicacionArmada app, String id) async {
  late Uint8List papel;
  await app.t.runAsync(() async {
    final Sesion s = await _sesion(app);
    final PermisoConcedido permiso =
        await app.d.controlDeAcceso.autorizar(s, Accion.consultarFacturas) as PermisoConcedido;
    final Factura f = (await app.d.consultarFacturas.detalleDe(permiso, s.idUsuario, id))!;
    papel = (await app.d.consultarFacturas.documentoDe(permiso, s.idUsuario, f)).pdf;
  });
  return papel;
}

Future<AplicacionArmada> _armada(WidgetTester t) async {
  final AplicacionArmada app = AplicacionArmada(t);
  await app.armar();
  return app;
}

Future<void> _escribirLinea(AplicacionArmada app, String descripcion, String precio) async {
  await app.t.enterText(find.widgetWithText(TextField, 'Qué se cotiza'), descripcion);
  await app.t.enterText(find.widgetWithText(TextField, 'Precio unitario'), precio);
  await app.tocar('Agregar a la cotización');
  await app.tocarEn(find.byKey(const Key('confirmar-descuento')));
}

/// De la vista previa al vencimiento.
Future<void> _alVencimiento(AplicacionArmada app) => app.tocar('Continuar al vencimiento');

Future<void> _revisar(AplicacionArmada app) async {
  await app.tocar('Revisar y emitir');
  if (find.byKey(const Key('confirmar-envio')).evaluate().isNotEmpty) {
    await app.tocarEn(find.byKey(const Key('confirmar-envio')));
  }
  await app.tocarEn(find.byKey(const Key('confirmar-descuento')));
}

/// Entra y arma una cotización hasta el paso del vencimiento.
Future<void> _cotizarHastaElVencimiento(AplicacionArmada app) async {
  await app.tocar('Nueva cotización');
  await _escribirLinea(app, 'Tenis', '30000');
  await _revisar(app);
  await _alVencimiento(app);
}

Future<void> _elegir(AplicacionArmada app, Cliente cliente) async {
  expect(_buscador, findsOneWidget, reason: 'no hay dónde elegir el cliente');
  await app.t.ensureVisible(_buscador);
  await app.t.enterText(_buscador, cliente.nombre);
  await app.real();
  await app.tocarEn(find.byKey(Key('cliente-${cliente.id}')));
}

Future<void> _entregar(AplicacionArmada app) =>
    app.tocarEn(find.byKey(const Key('emitir-cotizacion')));

Future<void> _abrirElDetalle(AplicacionArmada app) async {
  await app.tocarEn(find.byTooltip('Ir al inicio'));
  await app.tocar('Ver cotizaciones');
  await app.tocarEn(find.textContaining('C-').first);
}

/// Una cotización de [cliente] ya entregada, con su detalle abierto.
Future<void> _cotizadaPara(AplicacionArmada app, Cliente cliente) async {
  await app.ingresar();
  await _cotizarHastaElVencimiento(app);
  await _elegir(app, cliente);
  await _entregar(app);
  await _abrirElDetalle(app);
}

Future<void> _convertirHastaElCobro(AplicacionArmada app) async {
  await app.tocar('Convertir en venta');
  await app.tocar('Continuar al cobro');
}

Future<void> _cobrarPorSinpe(AplicacionArmada app) async {
  await app.tocarEn(find.text('SINPE Móvil'));
  await app.t.enterText(find.byKey(const Key('monto-pago')), '30000');
  await app.tocarEn(find.byKey(const Key('agregar-pago')));
}

/// Deja a [cliente] debiendo ₡30 000, con una venta fiada hecha desde la pantalla.
Future<void> _dejarDebiendo(AplicacionArmada app, Cliente cliente) async {
  await app.tocar('Nueva factura');
  await app.t.enterText(find.widgetWithText(TextField, 'Qué se vendió'), 'Bolso');
  await app.t.enterText(find.widgetWithText(TextField, 'Precio unitario'), '30000');
  await app.tocar('Agregar a la factura');
  await app.tocarEn(find.byKey(const Key('confirmar-descuento')));
  await _revisar(app);
  await app.tocar('Continuar al cobro');
  await _elegir(app, cliente);
  await app.tocarEn(find.byKey(const Key('fiar-la-venta')));
  await app.tocarEn(find.byKey(const Key('emitir-cobrado')));
  expect(await _filas(app, 'FACTURA'), hasLength(1));
  await app.tocarEn(find.byTooltip('Ir al inicio'));
}

Future<void> _borrarCliente(AplicacionArmada app, Cliente cliente) async => app.t.runAsync(
    () => app.db.delete('clientes', where: 'id = ?', whereArgs: <Object>[cliente.id]));

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('elegido al cotizar, lo dicen la base, la lista y el papel',
      (WidgetTester t) async {
    final AplicacionArmada app = await _armada(t);
    final Cliente ana = await _registrar(app, 'Ana Mora');
    await app.ingresar();
    await _cotizarHastaElVencimiento(app);

    await _elegir(app, ana);
    expect(_enElElegido('Ana Mora'), findsOneWidget);

    expect(find.byKey(const Key('aviso-de-deuda')), findsNothing);
    await _entregar(app);

    expect((await _filas(app, 'COTIZACION')).single['cliente_id'], ana.id);
    await app.tocarEn(find.byTooltip('Ir al inicio'));
    await app.tocar('Ver cotizaciones');
    expect(find.textContaining('Ana Mora'), findsOneWidget);
    expect(dice(await _papelDeLaCotizacion(app), 'Ana Mora'), isTrue);

    await t.runAsync(() => app.db.update('clientes', <String, Object?>{'nombre': 'Anita Mora'},
        where: 'id = ?', whereArgs: <Object>[ana.id]));
    expect(dice(await _papelDeLaCotizacion(app), 'Anita Mora'), isTrue);
    await app.cerrar();
  });

  testWidgets('se registra ahí mismo, queda elegido y no se pierde lo cotizado',
      (WidgetTester t) async {
    final AplicacionArmada app = await _armada(t);
    await app.ingresar();
    await _cotizarHastaElVencimiento(app);

    expect(find.byKey(const Key('registrar-cliente')), findsOneWidget);
    await app.tocarEn(find.byKey(const Key('registrar-cliente')));
    await t.enterText(find.widgetWithText(TextField, 'Nombre'), 'Carla Ruiz');
    await app.tocar('Registrar cliente');

    expect(_enElElegido('Carla Ruiz'), findsOneWidget);
    expect(find.text('₡30 000'), findsOneWidget);
    await _entregar(app);
    final Object? idDeCarla =
        (await t.runAsync(() => app.db.query('clientes')))!.single['id'];
    expect((await _filas(app, 'COTIZACION')).single['cliente_id'], idDeCarla);
    await app.cerrar();
  });

  testWidgets('sin elegir cliente se entrega igual', (WidgetTester t) async {
    final AplicacionArmada app = await _armada(t);
    await app.ingresar();
    await _cotizarHastaElVencimiento(app);

    expect(_buscador, findsOneWidget);
    await _entregar(app);

    expect((await _filas(app, 'COTIZACION')).single['cliente_id'], isNull);
    await app.cerrar();
  });

  testWidgets('se quita o se cambia antes de entregar', (WidgetTester t) async {
    final AplicacionArmada app = await _armada(t);
    final Cliente ana = await _registrar(app, 'Ana Mora');
    final Cliente bruno = await _registrar(app, 'Bruno Soto');
    await app.ingresar();
    await _cotizarHastaElVencimiento(app);

    await _elegir(app, ana);
    await app.tocarEn(find.byKey(const Key('quitar-cliente')));
    expect(_elegido, findsNothing);
    await _elegir(app, bruno);
    await _entregar(app);

    expect((await _filas(app, 'COTIZACION')).single['cliente_id'], bruno.id);
    await app.cerrar();
  });

  testWidgets('volver a editar los artículos conserva el cliente', (WidgetTester t) async {
    final AplicacionArmada app = await _armada(t);
    final Cliente ana = await _registrar(app, 'Ana Mora');
    await app.ingresar();
    await _cotizarHastaElVencimiento(app);
    await _elegir(app, ana);

    await app.tocar('Volver a revisar');
    await app.tocar('Volver a editar');
    await _escribirLinea(app, 'Medias', '2000');
    await _revisar(app);
    await _alVencimiento(app);

    expect(_enElElegido('Ana Mora'), findsOneWidget);
    await _entregar(app);
    expect((await _filas(app, 'COTIZACION')).single['cliente_id'], ana.id);
    await app.cerrar();
  });

  testWidgets('salir con solo el cliente elegido pregunta antes de perderlo',
      (WidgetTester t) async {
    final AplicacionArmada app = await _armada(t);
    final Cliente ana = await _registrar(app, 'Ana Mora');
    await app.ingresar();
    await _cotizarHastaElVencimiento(app);
    await _elegir(app, ana);
    await app.tocar('Volver a revisar');
    await app.tocar('Volver a editar');

    await app.tocarEn(find.byTooltip('Quitar'));

    await app.tocarEn(find.byType(BackButton));

    expect(find.text('Lo que escribió en esta cotización se pierde.'), findsOneWidget);
    await app.cerrar();
  });

  testWidgets('al convertir viene elegido, y la venta y su papel son suyos',
      (WidgetTester t) async {
    final AplicacionArmada app = await _armada(t);
    final Cliente ana = await _registrar(app, 'Ana Mora');
    await _cotizadaPara(app, ana);

    await _convertirHastaElCobro(app);
    expect(_enElElegido('Ana Mora'), findsOneWidget);
    await _cobrarPorSinpe(app);
    await app.tocarEn(find.byKey(const Key('emitir-cobrado')));

    final Map<String, Object?> factura = (await _filas(app, 'FACTURA')).single;
    expect(factura['cliente_id'], ana.id);
    expect(dice(await _papelDeLaFactura(app, factura['id']! as String), 'Ana Mora'), isTrue);
    await app.cerrar();
  });

  testWidgets('cambiado al convertir, la venta y la deuda son del nuevo',
      (WidgetTester t) async {
    final AplicacionArmada app = await _armada(t);
    final Cliente ana = await _registrar(app, 'Ana Mora');
    final Cliente bruno = await _registrar(app, 'Bruno Soto');
    await _cotizadaPara(app, ana);

    await _convertirHastaElCobro(app);
    expect(_elegido, findsOneWidget);
    await app.tocarEn(find.byKey(const Key('quitar-cliente')));
    await _elegir(app, bruno);
    await app.tocarEn(find.byKey(const Key('fiar-la-venta')));
    await app.tocarEn(find.byKey(const Key('emitir-cobrado')));

    final Map<String, Object?> factura = (await _filas(app, 'FACTURA')).single;
    expect(factura['cliente_id'], bruno.id);
    expect((await t.runAsync(() => app.db.query('cuentas_por_cobrar')))!.single['cliente_id'],
        bruno.id);
    expect((await _filas(app, 'COTIZACION')).single['cliente_id'], ana.id);
    final Uint8List papel = await _papelDeLaFactura(app, factura['id']! as String);
    expect(dice(papel, 'Bruno Soto'), isTrue);
    expect(dice(papel, 'Ana Mora'), isFalse);
    await app.cerrar();
  });

  testWidgets('el que ya debe, con el cliente de la cotización, se avisa al fiar',
      (WidgetTester t) async {
    final AplicacionArmada app = await _armada(t);
    final Cliente ana = await _registrar(app, 'Ana Mora');
    await app.ingresar();
    await _dejarDebiendo(app, ana);
    await _cotizarHastaElVencimiento(app);
    await _elegir(app, ana);
    await _entregar(app);
    await _abrirElDetalle(app);

    await _convertirHastaElCobro(app);

    expect(find.byKey(const Key('aviso-de-deuda')), findsNothing);
    await app.tocarEn(find.byKey(const Key('fiar-la-venta')));
    expect(find.text('Este cliente ya debe ₡30 000.'), findsOneWidget);
    await app.tocarEn(find.byKey(const Key('emitir-cobrado')));

    expect(find.text('Ana Mora ya tiene una cuenta abierta'), findsOneWidget);
    expect(await _filas(app, 'FACTURA'), hasLength(1));
    await app.tocarEn(find.byKey(const Key('fiar-de-todos-modos')));
    expect(await _filas(app, 'FACTURA'), hasLength(2));
    await app.cerrar();
  });

  testWidgets('si el cliente no está en este equipo, convertir lo dice y no abre la venta',
      (WidgetTester t) async {
    final AplicacionArmada app = await _armada(t);
    final Cliente ana = await _registrar(app, 'Ana Mora');
    await _cotizadaPara(app, ana);
    await _borrarCliente(app, ana);

    await app.tocar('Convertir en venta');

    expect(find.textContaining('El cliente de esta cotización no está en este equipo'),
        findsOneWidget);
    expect(find.textContaining('Sincronice'), findsOneWidget);
    expect(find.text('Continuar al cobro'), findsNothing);
    expect((await _filas(app, 'COTIZACION')).single['cliente_id'], ana.id);
    await app.cerrar();
  });

  testWidgets('al reimprimir sin el cliente, manda a sincronizar y no a reintentar',
      (WidgetTester t) async {
    final AplicacionArmada app = await _armada(t);
    final Cliente ana = await _registrar(app, 'Ana Mora');
    await _cotizadaPara(app, ana);
    await _borrarCliente(app, ana);

    await app.tocar('Compartir el documento');

    expect(find.textContaining('el cliente de esta cotización no está en este equipo'),
        findsOneWidget);
    expect(find.textContaining('Sincronice'), findsOneWidget);
    expect(find.textContaining('Intente de nuevo'), findsNothing);
    await app.cerrar();
  });

  for (final double teclado in <double>[0, 250]) {
    testWidgets('el paso se usa entero en 320x568 con letra al doble, teclado $teclado',
        (WidgetTester t) async {
      final AplicacionArmada app = await _armada(t);
      final Cliente ana = await _registrar(app, 'Ana Mora');
      await app.ingresar();
      await _cotizarHastaElVencimiento(app);
      ventanaChica(t);
      t.view.viewInsets = FakeViewPadding(bottom: teclado);
      await app.real();
      expect(t.takeException(), isNull);

      for (final Finder donde in <Finder>[
        _buscador,
        find.byKey(const Key('registrar-cliente')),
        find.byKey(const Key('vencimiento')),
        find.text('Volver a revisar'),
        find.byKey(const Key('emitir-cotizacion')),
      ]) {
        expect(donde, findsOneWidget);
        await t.ensureVisible(donde);
        await app.real();
        expect(donde.hitTestable(), findsOneWidget);
      }
      await _elegir(app, ana);
      await t.ensureVisible(find.byKey(const Key('quitar-cliente')));
      await app.real();
      expect(find.byKey(const Key('quitar-cliente')).hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
      await app.cerrar();
    });
  }
}
