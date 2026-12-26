import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/entrada/tarjeta_de_fila.dart';
import 'package:fertelotrae/adaptadores/entrada/correccion_preparada.dart';
import 'package:fertelotrae/adaptadores/entrada/detalle_de_factura.dart';
import 'package:fertelotrae/adaptadores/entrada/formulario_de_cliente.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_clientes.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_compras.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_facturas.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/historial_de_cliente_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/secuencia_de_clientes_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/anular_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_facturas.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_historial_de_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_padron.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/editar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_abono.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/compartidor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/historial_de_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/compras_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';
import 'equipo_sqlite.dart';
import '../aplicacion/dobles_de_respaldos.dart' show GuardadorFalso;

final Sesion _rafael = Sesion(
  idUsuario: PersonaDelNegocio.propietario.id,
  nombre: 'Rafael',
  rol: PersonaDelNegocio.propietario.rol,
);
final Sesion _gabriela = Sesion(
  idUsuario: PersonaDelNegocio.colaboradora.id,
  nombre: 'Gabriela',
  rol: PersonaDelNegocio.colaboradora.rol,
);

class _SinPapel implements GeneradorPDF {
  @override
  Future<Never> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) =>
      throw UnimplementedError('estas pruebas no producen el papel');
}

class _SinCompartir implements CompartidorDeArchivo {
  @override
  Future<bool> compartirPdf(Uint8List bytes, String nombre) async => false;
}

/// La consulta de verdad, contando, con fallo y con espera a pedido.
class _Historial implements HistorialDeCliente {
  _Historial(this._de);

  final HistorialDeCliente _de;
  int lecturas = 0;
  bool falla = false;
  Completer<void>? puerta;

  @override
  Future<List<CompraDeCliente>> de(String clienteId) async {
    lecturas++;
    await puerta?.future;
    if (falla) {
      throw StateError('database is locked: texto crudo que nadie tiene que ver');
    }
    return _de.de(clienteId);
  }
}

class _Mundo {
  _Mundo(this.equipo, this.ana)
      : historial = _Historial(HistorialDeClienteSqlite(equipo.db));

  final EquipoSqlite equipo;
  final Cliente ana;
  final _Historial historial;

  /// Lo que hace la corrección cuando el detalle la pide.
  Future<void> Function(String facturaId)? alCorregir;

  late final ControlDeAcceso control = ControlDeAcceso(
    repositorioUsuarios: RepositorioUsuariosEnMemoria(),
    segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
    bitacora: BitacoraSqlite(equipo.db),
    reloj: equipo.reloj,
    identificadores: equipo.ids,
    autenticacion: Autenticacion(DerivadorFalso()),
  );

  late final EjecutorDeTransacciones _ejecutor =
      EjecutorDeTransacciones(MotorTransaccionalSqlite(equipo.db));

  late final ConsultarFacturas consultarFacturas = ConsultarFacturas(
    repositorio: equipo.documentos,
    pdf: _SinPapel(),
    clientes: equipo.clientes,
    cuentas: equipo.cuentas,
    reloj: equipo.reloj,
    compartidor: _SinCompartir(),
    guardador: GuardadorFalso(<String>[]),
  );

  late final ParaElDetalle para = ParaElDetalle(
    consultar: consultarFacturas,
    registrarAbono: registrarAbono,
    anularFactura: anularFactura,
    corregir: corregir,
    cuentas: equipo.cuentas,
    identificadores: equipo.ids,
  );

  late final RegistrarAbono registrarAbono = RegistrarAbono(
    cuentas: equipo.cuentas,
    documentos: equipo.documentos,
    ejecutor: _ejecutor,
    reloj: equipo.reloj,
  );

  late final AnularFactura anularFactura = AnularFactura(
    documentos: equipo.documentos,
    cuentas: equipo.cuentas,
    bitacora: BitacoraSqlite(equipo.db),
    ejecutor: _ejecutor,
    reloj: equipo.reloj,
    identificadores: equipo.ids,
  );

  bool seGuarda = true;

  Future<ResultadoDeCorreccion?> corregir(CorreccionPreparada preparada) async {
    if (!seGuarda) {
      return null;
    }
    await alCorregir!(preparada.factura.id);
    return const CorreccionGuardada();
  }

  Widget compras({Sesion? sesion, Cliente? cliente}) => PantallaDeCompras(
        sesion: sesion ?? _rafael,
        controlDeAcceso: control,
        consultar: ConsultarHistorialDeCliente(historial: historial, padron: equipo.clientes),
        cliente: cliente ?? ana,
        para: para,
      );

  Widget clientes({Future<void> Function(BuildContext, Cliente)? verCompras}) => PantallaDeClientes(
        sesion: _rafael,
        controlDeAcceso: control,
        consultar: ConsultarPadron(equipo.clientes),
        registrar: RegistrarCliente(
          repositorio: equipo.clientes,
          secuencia: const SecuenciaDeClientesSqlite(),
          ejecutor: _ejecutor,
          reloj: equipo.reloj,
          identificadores: equipo.ids,
        ),
        editar: EditarCliente(
          repositorio: equipo.clientes,
          bitacora: BitacoraSqlite(equipo.db),
          ejecutor: _ejecutor,
          reloj: equipo.reloj,
          identificadores: equipo.ids,
        ),
        verCompras: verCompras,
      );
}

Future<_Mundo> _mundo() async {
  final EquipoSqlite equipo = await EquipoSqlite.nuevo(
    EquipoDelNegocio.celularRafael,
    fabrica: databaseFactoryFfiNoIsolate,
  );
  return _Mundo(equipo, await equipo.registrarCliente('Ana Mora', whatsapp: '8888-8888'));
}

Future<void> _montar(WidgetTester t, Widget pantalla) async {
  await t.pumpWidget(MaterialApp(home: pantalla));
  await t.pumpAndSettle();
}

/// Alta a propósito, para que el detalle se construya entero.
void _alta(WidgetTester t) {
  t.view.physicalSize = const Size(800, 2000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> _tocar(WidgetTester t, Finder donde) async {
  await t.ensureVisible(donde);
  await t.pumpAndSettle();
  await t.tap(donde);
  await t.pumpAndSettle();
}

Future<void> _abrir(WidgetTester t, Factura factura) =>
    _tocar(t, find.byKey(Key('factura-${factura.id}')));

Future<void> _volver(WidgetTester t) async {
  await t.pageBack();
  await t.pumpAndSettle();
}

String _texto(WidgetTester t, String clave) => t.widget<Text>(find.byKey(Key(clave))).data!;

void _cifras(WidgetTester t, {required String cuantas, required String total, required String debe}) {
  expect(_texto(t, 'cuantas-facturas'), 'Facturas: $cuantas');
  expect(_texto(t, 'total-comprado'), 'Total comprado: $total');
  expect(_texto(t, 'debe-el-cliente'), 'Debe: $debe');
}

List<Key?> _filas(WidgetTester t) =>
    <Key?>[for (final ListTile f in t.widgetList<ListTile>(find.byType(ListTile))) f.key];

const String _sinCompras = 'Todavía no registra compras.';
const String _noSeLeyo = 'No se pudo leer lo que compró. Intente de nuevo.';
final Finder _boton = find.widgetWithText(OutlinedButton, 'Ver lo que compró');

void main() {
  setUpAll(sqfliteFfiInit);

  testWidgets('nombre, código, las cifras y las facturas de la más nueva a la más vieja',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final Factura vieja = await m.equipo.emitir(cliente: m.ana.id, precio: 1000);
    m.equipo.pasan(const Duration(days: 1));
    final Factura fiada = await m.equipo.emitir(cliente: m.ana.id, precio: 4000, pagado: 1000);
    m.equipo.pasan(const Duration(days: 1));
    final Factura anulada = await m.equipo.emitir(cliente: m.ana.id, precio: 9000);
    await m.equipo.anular(anulada.id);

    await _montar(t, m.compras());

    expect(find.text('Ana Mora'), findsNWidgets(4));
    expect(find.byType(TarjetaDeFila), findsNWidgets(3));
    expect(find.text('Cliente ${m.ana.codigo.presentado}'), findsOneWidget);
    _cifras(t, cuantas: '2', total: '₡5 000', debe: '₡3 000');
    expect(_filas(t), <Key>[
      Key('factura-${anulada.id}'),
      Key('factura-${fiada.id}'),
      Key('factura-${vieja.id}'),
    ]);
    expect(find.byKey(Key('fiada-${fiada.id}')), findsOneWidget);
    expect(find.byKey(Key('anulada-${anulada.id}')), findsOneWidget);
    expect(find.textContaining('misma persona'), findsNothing);
    expect(find.text(_sinCompras), findsNothing);
  });

  testWidgets('tocar una factura abre su detalle completo, y dos toques abren uno',
      (WidgetTester t) async {
    _alta(t);
    final _Mundo m = await _mundo();
    final Factura una = await m.equipo.emitir(cliente: m.ana.id);
    await _montar(t, m.compras());

    final ListTile fila = t.widget<ListTile>(find.byKey(Key('factura-${una.id}')));
    fila.onTap!();
    fila.onTap!();
    await t.pumpAndSettle();

    expect(find.byKey(const Key('ver-documento')), findsOneWidget);
    expect(find.byKey(const Key('anular-factura')), findsOneWidget);
    await _volver(t);
    expect(find.byKey(const Key('ver-documento')), findsNothing);
    expect(m.historial.lecturas, 1, reason: 'no cambió nada: no hace falta releer');
    await _abrir(t, una);
    expect(find.byKey(const Key('ver-documento')), findsOneWidget);
  });

  testWidgets('un abono parcial cambia lo que debe', (WidgetTester t) async {
    _alta(t);
    final _Mundo m = await _mundo();
    final Factura una = await m.equipo.emitir(cliente: m.ana.id, precio: 4000, pagado: 0);
    await _montar(t, m.compras());
    _cifras(t, cuantas: '1', total: '₡4 000', debe: '₡4 000');

    await _abrir(t, una);
    await t.enterText(find.byKey(const Key('monto-del-abono')), '1500');
    await _tocar(t, find.byKey(const Key('registrar-abono')));
    await _tocar(t, find.byKey(const Key('terminar-abono')));
    await _volver(t);

    _cifras(t, cuantas: '1', total: '₡4 000', debe: '₡2 500');
  });

  testWidgets('abonar una venta que se anuló mientras tanto: lo dice y deja de ofrecerlo',
      (WidgetTester t) async {
    _alta(t);
    final _Mundo m = await _mundo();
    final Factura una = await m.equipo.emitir(cliente: m.ana.id, precio: 4000, pagado: 0);
    await _montar(t, m.compras());
    await _abrir(t, una);
    await t.enterText(find.byKey(const Key('monto-del-abono')), '1500');
    await m.equipo.anular(una.id);
    await _tocar(t, find.byKey(const Key('registrar-abono')));

    expect(_texto(t, 'error-del-detalle'), contains('ya no tiene ninguna deuda abierta'));
    expect(find.byKey(const Key('registrar-abono')), findsNothing);
    expect(find.byKey(const Key('saldo-de-la-factura')), findsNothing);
    await _volver(t);
    _cifras(t, cuantas: '0', total: '₡0', debe: '₡0');
  });

  testWidgets('anular desde ahí cambia la lista y las cifras', (WidgetTester t) async {
    _alta(t);
    final _Mundo m = await _mundo();
    final Factura una = await m.equipo.emitir(cliente: m.ana.id, precio: 4000);
    await _montar(t, m.compras());

    await _abrir(t, una);
    await _tocar(t, find.byKey(const Key('anular-factura')));
    await t.enterText(find.byKey(const Key('motivo-de-anulacion')), 'La devolvió');
    await _tocar(t, find.byKey(const Key('confirmar-anulacion')));
    await _volver(t);

    _cifras(t, cuantas: '0', total: '₡0', debe: '₡0');
    expect(find.byKey(Key('anulada-${una.id}')), findsOneWidget);
    expect(find.text(_sinCompras), findsNothing, reason: 'caso borde');
  });

  testWidgets('si al anular resulta que entró un abono, lo que debe se vuelve a leer',
      (WidgetTester t) async {
    _alta(t);
    final _Mundo m = await _mundo();
    final Factura una = await m.equipo.emitir(cliente: m.ana.id, precio: 4000, pagado: 0);
    await m.equipo.abonar(una.id, 1000);
    await _montar(t, m.compras());

    await _abrir(t, una);
    await _tocar(t, find.byKey(const Key('anular-factura')));
    await t.enterText(find.byKey(const Key('motivo-de-anulacion')), 'La devolvió');
    await _tocar(t, find.byKey(const Key('confirmar-anulacion')));
    await m.equipo.abonar(una.id, 500);
    await _tocar(t, find.byKey(const Key('confirmar-devolucion')));
    await _volver(t);

    _cifras(t, cuantas: '1', total: '₡4 000', debe: '₡2 500');
  });

  testWidgets('corregida a otro cliente, sale de la lista', (WidgetTester t) async {
    _alta(t);
    final _Mundo m = await _mundo();
    final Cliente luis = await m.equipo.registrarCliente('Luis Rojas');
    final Factura una = await m.equipo.emitir(cliente: m.ana.id, precio: 4000);
    m.alCorregir = (String id) => m.equipo.corregir(id, precio: 4000, cliente: luis.id);
    await _montar(t, m.compras());

    await _abrir(t, una);
    await _tocar(t, find.byKey(const Key('corregir-factura')));
    await _volver(t);

    expect(find.byKey(Key('factura-${una.id}')), findsNothing);
    expect(find.text(_sinCompras), findsOneWidget);
  });

  testWidgets('la colaboradora no lo abre, se le dice por qué y no se lee nada',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final Factura una = await m.equipo.emitir(cliente: m.ana.id);

    await _montar(t, m.compras(sesion: _gabriela));

    final Permiso permiso =
        await m.control.autorizar(_gabriela, Accion.consultarHistorialDeCliente);
    expect(find.text((permiso as Denegado).motivo), findsOneWidget);
    expect(find.byKey(Key('factura-${una.id}')), findsNothing);
    expect(find.byKey(const Key('total-comprado')), findsNothing);
    expect(m.historial.lecturas, 0);
  });

  testWidgets('sin compras lo dice', (WidgetTester t) async {
    final _Mundo m = await _mundo();

    await _montar(t, m.compras());

    expect(find.text(_sinCompras), findsOneWidget);
    expect(find.text(_noSeLeyo), findsNothing);
  });

  testWidgets('mientras lee lo dice, y un fallo no parece «sin compras» y deja reintentar',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final Factura una = await m.equipo.emitir(cliente: m.ana.id);
    m.historial
      ..falla = true
      ..puerta = Completer<void>();
    await t.pumpWidget(MaterialApp(home: m.compras()));
    await t.pump();
    expect(find.text('Cargando…'), findsOneWidget);
    expect(find.text(_sinCompras), findsNothing);

    m.historial.puerta!.complete();
    await t.pumpAndSettle();

    expect(find.text(_noSeLeyo), findsOneWidget);
    expect(find.text(_sinCompras), findsNothing);
    expect(find.textContaining('database'), findsNothing);
    m.historial.falla = false;
    await _tocar(t, find.widgetWithText(FilledButton, 'Reintentar'));
    expect(find.byKey(Key('factura-${una.id}')), findsOneWidget);
  });

  testWidgets('avisa de quien parece la misma persona, y no suma lo suyo',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final Cliente otra = await m.equipo.registrarCliente('ANA MORA');
    await m.equipo.emitir(cliente: m.ana.id, precio: 1000);
    await m.equipo.emitir(cliente: otra.id, precio: 9000);

    await _montar(t, m.compras());

    expect(
      find.text('Puede ser la misma persona que ANA MORA (${otra.codigo.presentado}). '
          'Sus compras no están sumadas acá.'),
      findsOneWidget,
    );
    _cifras(t, cuantas: '1', total: '₡1 000', debe: '₡0');
  });

  testWidgets('si no se puede releer tras un abono, no quedan cifras viejas sin aviso',
      (WidgetTester t) async {
    _alta(t);
    final _Mundo m = await _mundo();
    final Factura una = await m.equipo.emitir(cliente: m.ana.id, precio: 4000, pagado: 0);
    await _montar(t, m.compras());

    await _abrir(t, una);
    await t.enterText(find.byKey(const Key('monto-del-abono')), '1500');
    await _tocar(t, find.byKey(const Key('registrar-abono')));
    await _tocar(t, find.byKey(const Key('terminar-abono')));
    m.historial.falla = true;
    await _volver(t);

    expect(find.text(_noSeLeyo), findsOneWidget);
    expect(find.byKey(const Key('debe-el-cliente')), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Reintentar'), findsOneWidget);
  });

  testWidgets('si una factura no abre, se dice por qué y queda a la vista aun abajo del todo',
      (WidgetTester t) async {
    t.view.physicalSize = const Size(320 * 3, 568 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final _Mundo m = await _mundo();
    final Factura primera = await m.equipo.emitir(cliente: m.ana.id);
    for (int i = 0; i < 30; i++) {
      m.equipo.pasan(const Duration(minutes: 1));
      await m.equipo.emitir(cliente: m.ana.id);
    }
    await _montar(t, m.compras());
    final Finder ultima = find.byKey(Key('factura-${primera.id}'));
    await t.scrollUntilVisible(ultima, 200, scrollable: find.byType(Scrollable).first);
    await t.ensureVisible(ultima);
    await t.pumpAndSettle();
    await m.equipo.db.execute('PRAGMA foreign_keys = OFF');
    await m.equipo.db.delete('documentos', where: 'id = ?', whereArgs: <Object?>[primera.id]);

    await t.tap(ultima);
    await t.pumpAndSettle();

    final Finder aviso = find.text('Esa factura ya no está disponible');
    expect(aviso, findsOneWidget);
    expect(t.getRect(aviso).top,
        greaterThanOrEqualTo(t.getRect(find.byType(AppBar)).bottom));
    expect(t.getRect(aviso).bottom, lessThanOrEqualTo(568));
  });

  /// Abre una fiada de ₡4 000, deja que [porFuera] mueva la deuda y hace [despues] en el detalle.
  Future<void> conLaDeudaMovida(
    WidgetTester t,
    Future<void> Function(_Mundo m, String facturaId) porFuera,
    Future<void> Function() despues, {
    required String debe,
  }) async {
    _alta(t);
    final _Mundo m = await _mundo();
    final Factura una = await m.equipo.emitir(cliente: m.ana.id, precio: 4000, pagado: 0);
    await _montar(t, m.compras());
    await _abrir(t, una);
    await porFuera(m, una.id);

    await despues();
    await _volver(t);

    expect(_texto(t, 'debe-el-cliente'), 'Debe: $debe');
  }

  Future<void> abonarEnElDetalle(WidgetTester t) async {
    await t.enterText(find.byKey(const Key('monto-del-abono')), '100');
    await _tocar(t, find.byKey(const Key('registrar-abono')));
  }

  testWidgets('la saldaron por fuera y el abono lo descubre: se relee', (WidgetTester t) async {
    await conLaDeudaMovida(
      t,
      (_Mundo m, String id) => m.equipo.abonar(id, 4000),
      () => abonarEnElDetalle(t),
      debe: '₡0',
    );
  });

  testWidgets('la cuenta ya no está y el abono lo descubre: se relee', (WidgetTester t) async {
    await conLaDeudaMovida(
      t,
      (_Mundo m, String id) async => m.equipo.db
          .delete('cuentas_por_cobrar', where: 'documento_id = ?', whereArgs: <Object?>[id]),
      () => abonarEnElDetalle(t),
      debe: '₡0',
    );
  });

  testWidgets('abonaron por fuera y se ve al ir a anular, aunque se cancele: se relee',
      (WidgetTester t) async {
    await conLaDeudaMovida(
      t,
      (_Mundo m, String id) => m.equipo.abonar(id, 1000),
      () async {
        await _tocar(t, find.byKey(const Key('anular-factura')));
        await t.enterText(find.byKey(const Key('motivo-de-anulacion')), 'La devolvió');
        await _tocar(t, find.byKey(const Key('confirmar-anulacion')));
        await _tocar(t, find.byKey(const Key('cancelar-devolucion')));
      },
      debe: '₡3 000',
    );
  });

  testWidgets('abonaron por fuera y se ve al ir a corregir, aunque no se guarde: se relee',
      (WidgetTester t) async {
    _alta(t);
    final _Mundo m = await _mundo();
    final Factura una = await m.equipo.emitir(cliente: m.ana.id, precio: 4000, pagado: 0);
    await _montar(t, m.compras());
    await _abrir(t, una);
    await m.equipo.abonar(una.id, 1000);
    m.seGuarda = false;

    await _tocar(t, find.byKey(const Key('corregir-factura')));
    await _volver(t);

    expect(_texto(t, 'debe-el-cliente'), 'Debe: ₡3 000');
  });

  testWidgets('sin compras también se avisa de quien parece la misma persona',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    await m.equipo.registrarCliente('ANA MORA');

    await _montar(t, m.compras());

    expect(find.text(_sinCompras), findsOneWidget);
    expect(find.textContaining('misma persona'), findsOneWidget);
  });

  testWidgets('si otra ventana cambió al cliente, se abre con lo último que se leyó',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final List<Cliente> vistos = <Cliente>[];
    await _montar(t, m.clientes(verCompras: (BuildContext _, Cliente c) async => vistos.add(c)));
    await _tocar(t, find.text('Ana Mora'));
    await m.equipo.editarCliente(m.ana.id, 'Ana Mora Vargas');
    await t.enterText(find.widgetWithText(TextField, 'Nombre'), 'Ana a medio escribir');
    await _tocar(t, find.widgetWithText(FilledButton, 'Guardar cambios'));

    await _tocar(t, _boton);

    expect(vistos.single.nombre, 'Ana Mora Vargas');
  });

  for (final double escala in <double>[1, 2]) {
    testWidgets('320x568 con la letra a $escala, todo se alcanza y se toca',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(320 * 3, 568 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      t.platformDispatcher.textScaleFactorTestValue = escala;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final _Mundo m = await _mundo();
      await m.equipo.registrarCliente('Ana Mora');
      final Factura primera = await m.equipo.emitir(cliente: m.ana.id, precio: 9000000, pagado: 0);
      for (int i = 0; i < 4; i++) {
        m.equipo.pasan(const Duration(minutes: 1));
        await m.equipo.emitir(cliente: m.ana.id);
      }
      await _montar(t, m.compras());
      expect(t.takeException(), isNull);

      final Finder ultima = find.byKey(Key('factura-${primera.id}'));
      await t.scrollUntilVisible(ultima, 100, scrollable: find.byType(Scrollable).first);
      await t.ensureVisible(ultima);
      await t.pumpAndSettle();
      await t.tap(ultima);
      await t.pumpAndSettle();

      expect(find.byType(AppBar), findsOneWidget);
      expect(find.text(primera.numero.presentado), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('en 320x568 y letra a 2, el botón del formulario se alcanza y se toca',
      (WidgetTester t) async {
    t.view.physicalSize = const Size(320 * 3, 568 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final _Mundo m = await _mundo();
    int veces = 0;
    await _montar(t, m.clientes(verCompras: (BuildContext _, Cliente _) async => veces++));

    await _tocar(t, find.text('Ana Mora'));
    await _tocar(t, _boton);

    expect(veces, 1);
    expect(t.takeException(), isNull);
  });

  testWidgets('el botón sale solo al editar, y abre con el cliente guardado sin perder lo escrito',
      (WidgetTester t) async {
    final _Mundo m = await _mundo();
    final List<Cliente> vistos = <Cliente>[];
    await _montar(
      t,
      m.clientes(verCompras: (BuildContext context, Cliente cliente) {
        vistos.add(cliente);
        return Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => m.compras(cliente: cliente)));
      }),
    );

    await _tocar(t, find.widgetWithText(FilledButton, 'Registrar cliente'));
    expect(_boton, findsNothing);
    await _volver(t);

    await _tocar(t, find.text('Ana Mora'));
    await t.enterText(find.widgetWithText(TextField, 'Nombre'), 'Ana a medio escribir');
    await t.ensureVisible(_boton);
    await t.pumpAndSettle();
    final OutlinedButton boton = t.widget<OutlinedButton>(_boton);
    boton.onPressed!();
    boton.onPressed!();
    await t.pumpAndSettle();

    expect(vistos.single.id, m.ana.id);
    expect(vistos.single.nombre, 'Ana Mora');
    expect(find.byType(PantallaDeCompras), findsOneWidget);
    await _volver(t);
    expect(find.byType(FormularioDeCliente), findsOneWidget);
    expect(find.text('Ana a medio escribir'), findsOneWidget);
    await _tocar(t, _boton);
    expect(vistos, hasLength(2));
  });

  testWidgets('el listado de facturas no se relee por un abono parcial', (WidgetTester t) async {
    _alta(t);
    final _Mundo m = await _mundo();
    final Factura una = await m.equipo.emitir(cliente: m.ana.id, precio: 4000, pagado: 0);
    await _montar(
      t,
      PantallaDeFacturas(
        sesion: _rafael,
        controlDeAcceso: m.control,
        consultar: m.consultarFacturas,
        registrarAbono: m.registrarAbono,
        anularFactura: m.anularFactura,
        corregir: m.corregir,
        cuentas: m.equipo.cuentas,
        identificadores: m.equipo.ids,
        reloj: m.equipo.reloj,
      ),
    );
    final Factura despues = await m.equipo.emitir(precio: 100);

    await _abrir(t, una);
    await t.enterText(find.byKey(const Key('monto-del-abono')), '1500');
    await _tocar(t, find.byKey(const Key('registrar-abono')));
    await _tocar(t, find.byKey(const Key('terminar-abono')));
    await _volver(t);

    expect(find.byKey(Key('factura-${despues.id}')), findsNothing);
  });
}
