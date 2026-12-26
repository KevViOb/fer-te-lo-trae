import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/entrada/tarjeta_de_fila.dart';
import 'package:fertelotrae/adaptadores/entrada/cobro_de_factura.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_deudores.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_facturas.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_abono.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 9, 6, 15);
final DateTime _laVenta = DateTime.utc(2026, 8, 20, 16, 30);

const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);

DeudaDeCliente _deuda(String id, String nombre, int saldo, {int cuentas = 1, int codigo = 8000}) =>
    DeudaDeCliente(
      clienteId: id,
      codigo: CodigoCliente(codigo),
      nombre: nombre,
      saldo: Colones.de(saldo),
      cuentas: cuentas,
    );

/// Los dos medios, y por el constructor real de cada uno.
Abono _abonoSinpe(String id, int monto) => Abono(
      pago: PagoElectronico(
        id: id,
        monto: Colones.de(monto),
        fechaHora: _ahora,
        canal: CanalElectronico.sinpe,
        referencia: null,
      ),
      cuentaId: 'cxc-1',
      diaContable: DiaContable.deEmision(_ahora),
      usuarioId: 'u-rafael',
    );

Abono _abonoEfectivo(String id, int monto) => Abono(
      pago: PagoEfectivo(
        id: id,
        monto: Colones.de(monto),
        fechaHora: _ahora,
        efectivoEntregado: Colones.de(monto),
      ),
      cuentaId: 'cxc-1',
      diaContable: DiaContable.deEmision(_ahora),
      usuarioId: 'u-rafael',
    );

CuentaDeLaDeuda _cuenta({
  String cuentaId = 'cxc-1',
  int numero = 8001,
  int original = 45000,
  int saldo = 30000,
  List<Abono> abonos = const <Abono>[],
}) =>
    CuentaDeLaDeuda(
      cuentaId: cuentaId,
      facturaId: 'f-$cuentaId',
      numero: NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: numero),
      fechaHora: _laVenta,
      montoOriginal: Colones.de(original),
      saldo: Colones.de(saldo),
      abonos: abonos,
    );

/// El doble del puerto.
class _Cuentas implements RepositorioCuentasPorCobrar {
  _Cuentas({
    this.deudores = const <DeudaDeCliente>[],
    this.detalle = const <CuentaDeLaDeuda>[],
    this.fallaLaLista = false,
    this.fallaElDetalle = false,
  });

  final List<DeudaDeCliente> deudores;
  final List<CuentaDeLaDeuda> detalle;
  final bool fallaLaLista;
  final bool fallaElDetalle;
  final List<String> consultados = <String>[];

  @override
  Future<List<Abono>> abonosDe(String documentoId) async =>
      const <Abono>[];

  @override
  Future<List<DeudaDeCliente>> quienesDeben() async {
    if (fallaLaLista) {
      throw StateError('la base no contestó');
    }
    return deudores;
  }

  @override
  Future<List<CuentaDeLaDeuda>> deudaDe(String clienteId) async {
    consultados.add(clienteId);
    if (fallaElDetalle) {
      throw StateError('la base no contestó');
    }
    return detalle;
  }

  @override
  Future<void> anular(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('esta pantalla no anula cuentas');
  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('esta pantalla no abre cuentas');
  @override
  Future<Colones> saldoDe(String clienteId) =>
      throw UnimplementedError('esta pantalla no consolida un saldo');
  @override
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId) =>
      throw UnimplementedError('esta pantalla no busca por factura');
  @override
  Future<void> registrarAbono(Abono abono, CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('esta pantalla no registra abonos');
}

class _SinDocumentos extends Fake implements RepositorioDocumentos {}

class _SinFacturas extends Fake implements ConsultarFacturas {}

class _SinMotor extends Fake implements MotorTransaccional {}

Widget _pantalla(_Cuentas cuentas, {Sesion sesion = _rafael}) => MaterialApp(
      home: PantallaDeDeudores(
        sesion: sesion,
        controlDeAcceso: ControlDeAcceso(
          repositorioUsuarios: RepositorioUsuariosEnMemoria(),
          segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
          bitacora: BitacoraEnMemoria(),
          reloj: RelojFijo(_ahora),
          identificadores: GeneradorEnSecuencia(),
          autenticacion: Autenticacion(DerivadorFalso()),
        ),
        consultar: ConsultarCuentasPorCobrar(cuentas),

        paraCobrar: ParaCobrar(
          registrarAbono: RegistrarAbono(
            cuentas: cuentas,
            documentos: _SinDocumentos(),
            ejecutor: EjecutorDeTransacciones(_SinMotor()),
            reloj: RelojFijo(_ahora),
          ),
          consultar: _SinFacturas(),
          identificadores: GeneradorEnSecuencia(),
        ),
      ),
    );

void main() {
  group('la lista de deudores', () {
    testWidgets('muestra a cada cliente con su saldo, en el orden en que vinieron',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(deudores: <DeudaDeCliente>[
        _deuda('id-bea', 'Bea', 90000, cuentas: 3, codigo: 8002),
        _deuda('id-ana', 'Ana', 30000, codigo: 8001),
      ])));
      await t.pumpAndSettle();

      expect(find.text('Bea'), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('₡90 000'), findsOneWidget);
      expect(find.text('₡30 000'), findsOneWidget);
      expect(find.byType(TarjetaDeFila), findsNWidgets(2));

      final Iterable<Widget> filas = t.widgetList(find.byType(TarjetaDeFila));
      expect(
        filas.map((Widget w) => (w as TarjetaDeFila).titulo).toList(),
        <String>['Bea', 'Ana'],
        reason: 'La consulta ordena del que más debe al que menos y la pantalla lo respeta.',
      );
    });

    testWidgets('dice cuántas facturas componen la deuda, no solo cuánto',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(deudores: <DeudaDeCliente>[
        _deuda('id-bea', 'Bea', 90000, cuentas: 3, codigo: 8002),
        _deuda('id-ana', 'Ana', 30000, codigo: 8001),
      ])));
      await t.pumpAndSettle();

      expect(find.text('Cliente 8002 · 3 facturas'), findsOneWidget);
      expect(
        find.text('Cliente 8001 · 1 factura'),
        findsOneWidget,
        reason: '«1 facturas» es la clase de detalle que hace que una pantalla se lea como '
            'generada y no como escrita.',
      );
    });

    testWidgets('el total por cobrar es la suma de lo que muestra', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(deudores: <DeudaDeCliente>[
        _deuda('id-bea', 'Bea', 90000),
        _deuda('id-ana', 'Ana', 30000),
        _deuda('id-caro', 'Caro', 5000),
      ])));
      await t.pumpAndSettle();

      expect(find.text('Total por cobrar: ₡125 000'), findsOneWidget);
    });

    testWidgets('el total va arriba, antes de la lista', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(deudores: <DeudaDeCliente>[
        _deuda('id-ana', 'Ana', 30000),
      ])));
      await t.pumpAndSettle();

      final double alturaDelTotal = t.getTopLeft(find.byKey(const Key('total-por-cobrar'))).dy;
      final double alturaDeLaFila = t.getTopLeft(find.byKey(const Key('deudor-id-ana'))).dy;
      expect(alturaDelTotal, lessThan(alturaDeLaFila));
    });
  });

  testWidgets('en el teléfono el total baja de renglón entero, sin partir la cifra',
      (WidgetTester t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_pantalla(_Cuentas(deudores: <DeudaDeCliente>[
      _deuda('id-bea', 'Bea', 12500000, codigo: 8002),
    ])));
    await t.pumpAndSettle();

    expect(find.text('Total por cobrar:\n₡12 500 000'), findsOneWidget);
  });

  group('cuando nadie debe', () {
    testWidgets('lo dice, en vez de dejar la pantalla en blanco', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas()));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('nadie-debe')), findsOneWidget);
      expect(find.textContaining('No hay cuentas pendientes'), findsOneWidget);
      expect(find.byType(ListTile), findsNothing);
    });

    testWidgets('no muestra un total de cero encabezando una lista vacía',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas()));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('total-por-cobrar')), findsNothing);
    });
  });

  group('el permiso, que es la primera vez que esta fila se consume', () {
    testWidgets('la colaboradora recibe el motivo y no la lista', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(
        _Cuentas(deudores: <DeudaDeCliente>[_deuda('id-ana', 'Ana', 30000)]),
        sesion: _gabriela,
      ));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('error-deudores')), findsOneWidget);
      expect(find.text('Ana'), findsNothing);
      expect(find.byKey(const Key('total-por-cobrar')), findsNothing);
    });

    testWidgets('el propietario sí la ve', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(
        _Cuentas(deudores: <DeudaDeCliente>[_deuda('id-ana', 'Ana', 30000)]),
      ));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('error-deudores')), findsNothing);
      expect(find.text('Ana'), findsOneWidget);
    });
  });

  group('cuando la lectura falla', () {
    testWidgets('lo dice, y no se confunde con que nadie deba', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(fallaLaLista: true)));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('error-deudores')), findsOneWidget);
      expect(
        find.byKey(const Key('nadie-debe')),
        findsNothing,
        reason: 'Decir «nadie le debe nada» cuando la base no contestó es la peor respuesta '
            'posible: Rafael dejaría de cobrar.',
      );
    });
  });

  group('el detalle de un cliente', () {
    testWidgets('se abre tocando la fila, y pregunta por ese cliente', (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas(
        deudores: <DeudaDeCliente>[
          _deuda('id-bea', 'Bea', 90000, cuentas: 2),
          _deuda('id-ana', 'Ana', 30000),
        ],
        detalle: <CuentaDeLaDeuda>[_cuenta()],
      );
      await t.pumpWidget(_pantalla(cuentas));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('deudor-id-ana')));
      await t.pumpAndSettle();

      expect(
        cuentas.consultados,
        <String>['id-ana'],
        reason: 'Tocar a Ana y abrir la deuda de Bea es el defecto que este doble existe para '
            'poder ver: sin registrar a quién se preguntó, las dos pantallas se verían igual.',
      );
    });

    testWidgets('muestra cada factura con su fecha, lo fiado y lo que falta',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(
        deudores: <DeudaDeCliente>[_deuda('id-ana', 'Ana', 30000)],
        detalle: <CuentaDeLaDeuda>[_cuenta()],
      )));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('deudor-id-ana')));
      await t.pumpAndSettle();

      expect(find.text('F-8001'), findsOneWidget);
      expect(find.text('Se fió ₡45 000 · debe ₡30 000'), findsOneWidget);
      expect(
        find.textContaining('20/08/2026'),
        findsOneWidget,
        reason: 'Una deuda de hace tres meses y una de ayer se cobran distinto.',
      );
      expect(find.text('Debe ₡30 000'), findsOneWidget);
    });

    testWidgets('lista los abonos con su forma de pago, y cuánto lleva abonado',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(
        deudores: <DeudaDeCliente>[_deuda('id-ana', 'Ana', 30000)],
        detalle: <CuentaDeLaDeuda>[
          _cuenta(abonos: <Abono>[
            _abonoSinpe('ab-2', 10000),
            _abonoEfectivo('ab-1', 5000),
          ]),
        ],
      )));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('deudor-id-ana')));
      await t.pumpAndSettle();

      expect(find.text('Abonado a esta factura: ₡15 000'), findsOneWidget);
      expect(find.text('₡10 000'), findsOneWidget);
      expect(find.text('₡5 000'), findsOneWidget);
      expect(find.byKey(const Key('abono-ab-1')), findsOneWidget);
      expect(find.byKey(const Key('abono-ab-2')), findsOneWidget);
    });

    testWidgets('lo abonado se deriva del saldo y no de la suma de los abonos',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(
        deudores: <DeudaDeCliente>[_deuda('id-ana', 'Ana', 30000)],
        detalle: <CuentaDeLaDeuda>[
          _cuenta(
            original: 45000,
            saldo: 30000,
            abonos: <Abono>[_abonoEfectivo('ab-1', 5000)],
          ),
        ],
      )));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('deudor-id-ana')));
      await t.pumpAndSettle();

      expect(find.text('Abonado a esta factura: ₡15 000'), findsOneWidget);
      expect(find.text('Abonado a esta factura: ₡5 000'), findsNothing);
    });

    testWidgets('una factura sin abonos lo dice, en vez de dejar el hueco',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(
        deudores: <DeudaDeCliente>[_deuda('id-ana', 'Ana', 45000)],
        detalle: <CuentaDeLaDeuda>[_cuenta(original: 45000, saldo: 45000)],
      )));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('deudor-id-ana')));
      await t.pumpAndSettle();

      expect(find.textContaining('Todavía no ha abonado nada'), findsOneWidget);
    });

    testWidgets('el «Debe» de la cabecera sale de las facturas que muestra',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(
        deudores: <DeudaDeCliente>[_deuda('id-ana', 'Ana', 30000)],
        detalle: <CuentaDeLaDeuda>[
          _cuenta(cuentaId: 'cxc-1', numero: 8001, saldo: 30000),
          _cuenta(cuentaId: 'cxc-2', numero: 8002, saldo: 20000),
        ],
      )));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('deudor-id-ana')));
      await t.pumpAndSettle();

      expect(find.text('Debe ₡50 000'), findsOneWidget);
      expect(find.text('Debe ₡30 000'), findsNothing);
    });

    testWidgets('una cuenta cuyo saldo bajó no dice que no se abonó nada',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(
        deudores: <DeudaDeCliente>[_deuda('id-ana', 'Ana', 30000)],
        detalle: <CuentaDeLaDeuda>[_cuenta(original: 45000, saldo: 30000)],
      )));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('deudor-id-ana')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('sin-abonos-cxc-1')), findsNothing);
      expect(find.text('Abonado a esta factura: ₡15 000'), findsOneWidget);
    });

    testWidgets('volver del detalle deja la lista como estaba', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(
        deudores: <DeudaDeCliente>[
          _deuda('id-bea', 'Bea', 90000, cuentas: 3, codigo: 8002),
          _deuda('id-ana', 'Ana', 30000, codigo: 8001),
        ],
        detalle: <CuentaDeLaDeuda>[_cuenta()],
      )));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('deudor-id-ana')));
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();

      expect(find.text('Total por cobrar: ₡120 000'), findsOneWidget);
      expect(
        t
            .widgetList(find.byType(TarjetaDeFila))
            .map((Widget w) => (w as TarjetaDeFila).titulo)
            .toList(),
        <String>['Bea', 'Ana'],
      );
    });

    testWidgets('si el detalle no se puede leer, lo dice', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(_Cuentas(
        deudores: <DeudaDeCliente>[_deuda('id-ana', 'Ana', 30000)],
        fallaElDetalle: true,
      )));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('deudor-id-ana')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('error-detalle')), findsOneWidget);
      expect(
        find.byKey(const Key('debe-en-total')),
        findsOneWidget,
        reason: 'El total que trajo la lista sigue siendo cierto aunque el detalle falle: '
            'borrarlo sería perder información que ya se tenía.',
      );
    });
  });

  group('un toque doble abre una sola vez', () {
    testWidgets('la fila de quien debe', (WidgetTester t) async {
      final _Cuentas cuentas = _Cuentas(
        deudores: <DeudaDeCliente>[_deuda('id-ana', 'Ana', 30000)],
        detalle: <CuentaDeLaDeuda>[_cuenta()],
      );
      await t.pumpWidget(_pantalla(cuentas));
      await t.pumpAndSettle();
      final VoidCallback tocar = t
          .widget<InkWell>(find
              .descendant(of: find.byKey(const Key('deudor-id-ana')), matching: find.byType(InkWell), matchRoot: true)
              .first)
          .onTap!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(cuentas.consultados, <String>['id-ana']);
    });
  });
}
