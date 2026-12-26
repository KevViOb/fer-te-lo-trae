import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';

import 'package:fertelotrae/adaptadores/entrada/pantalla_de_cierre_de_caja.dart';
import 'package:fertelotrae/adaptadores/entrada/control_de_periodo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_totales_de_periodo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/exportar_ventas.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/hoja_de_ventas.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/registro_de_ventas.dart';
import 'package:fertelotrae/nucleo/dominio/caja/venta_exportada.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import '../aplicacion/dobles.dart';

/// Las 15:00 del 6 de septiembre.
final DateTime _tarde = DateTime.utc(2026, 9, 6, 15);

/// Las 22:30 del 6.
final DateTime _deNoche = DateTime.utc(2026, 9, 6, 22, 30);

const String _contrasena = 'la-del-propietario';

const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);

Future<Usuario> _propietario() async {
  const List<int> sal = <int>[7, 7, 7, 7];
  final List<int> hash = await DerivadorFalso().derivar(
    contrasena: _contrasena,
    sal: sal,
    parametros: PoliticaContrasena.vigentes,
  );
  return Usuario(
    id: 'id-rafael',
    nombre: 'rafael',
    rol: Rol.propietario,
    credencial: Credencial(
      parametros: PoliticaContrasena.vigentes,
      sal: sal,
      hash: hash,
    ),
  );
}

/// El doble del puerto.
class _Documentos implements RepositorioDocumentos {
  /// El unico doble del proyecto que desglosa de verdad, porque esta pantalla es quien lo consume.
  @override
  Future<IngresosPorForma> ingresosPorFormaDe(Periodo periodo) async {
    formasPedidas.add('${periodo.desde.texto}..${periodo.hasta.texto}');
    if (fallaTotales) {
      throw StateError('la base no contesto');
    }

    final bool hayIngresos =
        !totalEnCero && (periodo.granularidad != Granularidad.dia || cierre != null);

    return hayIngresos
        ? IngresosPorForma(
            periodo: periodo,
            montos: <FormaDePago, Colones>{
              FormaDePago.efectivo: Colones.de(50000),
              FormaDePago.sinpe: Colones.de(40000),
            },
          )
        : IngresosPorForma.enCero(periodo);
  }

  /// El reporte de lo más vendido, también con comportamiento real.
  @override
  Future<LoMasVendido> loMasVendidoDe(Periodo periodo) async {
    vendidoPedido.add('${periodo.desde.texto}..${periodo.hasta.texto}');
    if (fallaTotales) {
      throw StateError('la base no contesto');
    }
    final bool hayVentas =
        !totalEnCero && (periodo.granularidad != Granularidad.dia || cierre != null);

    return LoMasVendido.de(
      periodo,
      hayVentas
          ? const <ArticuloVendido>[
              ArticuloVendido(
                  descripcion: 'tenis', tipo: TipoDeArticulo.producto, cantidad: 5),
              ArticuloVendido(
                  descripcion: 'ruedo', tipo: TipoDeArticulo.servicio, cantidad: 2),
            ]
          : const <ArticuloVendido>[],
    );
  }

  /// Los rangos que se le pidieron al reporte, para distinguir «mostró algo» de «mostró lo del
  /// período correcto», y para contar cuántas consultas salen por búsqueda.
  final List<String> vendidoPedido = <String>[];

  @override
  Future<TotalDelPeriodo> totalDe(Periodo periodo) async {
    rangosPedidos.add('${periodo.desde.texto}..${periodo.hasta.texto}');
    await esperaTotales?.future;
    if (fallaTotales) {
      throw StateError('la base no contestó');
    }
    return totalEnCero
        ? TotalDelPeriodo.enCero(periodo)
        : TotalDelPeriodo(
            periodo: periodo,
            facturas: 3,
            vendido: Colones.de(135000),
            recibido: Colones.de(90000),
          );
  }

  @override
  Future<List<TotalDelPeriodo>> serieMensualDe(int anio) async {
    aniosPedidos.add(anio);
    if (fallaTotales) {
      throw StateError('la base no contestó');
    }
    return <TotalDelPeriodo>[
      for (int mes = 1; mes <= 12; mes++)
        () {
          final Periodo p =
              Periodo.mes(DiaContable.deTexto('$anio-${mes.toString().padLeft(2, '0')}-01'));

          return mes == 9 && !totalEnCero
              ? TotalDelPeriodo(
                  periodo: p,
                  facturas: 3,
                  vendido: Colones.de(135000),
                  recibido: Colones.de(90000),
                )
              : TotalDelPeriodo.enCero(p);
        }(),
    ];
  }

  _Documentos({
    this.cierre,
    this.falla = false,
    this.totalEnCero = false,
    this.fallaTotales = false,
  });

  final CierreCaja? cierre;
  final bool falla;
  final bool totalEnCero;
  bool fallaTotales;

  /// Si se pone, el total del período queda esperando hasta que se complete.
  Completer<void>? esperaTotales;
  final List<String> pedidos = <String>[];
  final List<String> rangosPedidos = <String>[];
  final List<int> aniosPedidos = <int>[];
  final List<String> formasPedidas = <String>[];

  @override
  Future<CierreCaja> cierreDe(DiaContable dia) async {
    pedidos.add(dia.texto);
    if (falla) {
      throw StateError('la base no contestó');
    }
    final CierreCaja? c = cierre;
    if (c == null) {
      return CierreCaja.enCero(dia);
    }
    return CierreCaja(
      dia: dia,
      facturas: c.facturas,
      vendido: c.vendido,
      recibido: c.recibido,
    );
  }

  @override
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no guarda');
  @override
  Future<Factura?> porId(String id) => throw UnimplementedError('este doble no busca facturas');
  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista facturas');
  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');
  @override
  Future<Cotizacion?> cotizacionPorId(String id) =>
      throw UnimplementedError('este doble no busca cotizaciones');
  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) =>
      throw UnimplementedError('este doble no cruza cotización con factura');
  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca convertidas');
  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca pagadas');

  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula facturas');
  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) =>
      throw UnimplementedError('este doble no mide conversión');
}

/// Una escala no lineal como la de Android 14 al 200 %.
class _EscalaDeAndroid14 extends TextScaler {
  const _EscalaDeAndroid14();

  static const List<(double, double)> _tabla = <(double, double)>[
    (0, 0), (8, 16), (12, 24), (14, 28), (18, 36), (24, 40), (30, 44), (100, 100),
  ];

  @override
  double scale(double fontSize) {
    for (int i = 1; i < _tabla.length; i++) {
      final (double sp, double dp) = _tabla[i];
      if (fontSize <= sp) {
        final (double antes, double dpAntes) = _tabla[i - 1];
        return dpAntes + (fontSize - antes) * (dp - dpAntes) / (sp - antes);
      }
    }
    return fontSize;
  }

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => 2;
}

/// Los tres puertos de la exportación.
class _Exportacion implements RegistroDeVentas, HojaDeVentas, GuardadorDeArchivo {
  final List<Periodo> periodos = <Periodo>[];
  final List<String> nombres = <String>[];
  ResultadoDeGuardado resultado = ResultadoDeGuardado.guardado;
  Object? fallo;
  Object? falloAlConsultar;

  /// Si se pone, el guardado queda esperando hasta que se complete.
  Completer<void>? espera;

  @override
  Future<List<VentaExportada>> del(Periodo periodo) async {
    periodos.add(periodo);
    if (falloAlConsultar != null) {
      throw falloAlConsultar!;
    }
    return const <VentaExportada>[];
  }

  @override
  Future<Uint8List> armar(List<VentaExportada> ventas) async => Uint8List(3);

  @override
  Future<ResultadoDeGuardado> guardar(Uint8List bytes, String nombre) async {
    nombres.add(nombre);
    await espera?.future;
    if (fallo != null) {
      throw fallo!;
    }
    return resultado;
  }
}

/// La pantalla, sin ruta de la que salir.
Widget _pantalla({
  required _Documentos documentos,
  Sesion sesion = _rafael,
  DateTime? ahora,
  ResultadoSegundoFactor factor = ResultadoSegundoFactor.concedido,
  List<Usuario> usuarios = const <Usuario>[],
  SegundoFactorFalso? huella,
  _Exportacion? exportacion,
  ValueNotifier<TextScaler>? letra,
}) =>
    MaterialApp(
      builder: letra == null
          ? null
          : (BuildContext context, Widget? hijo) => ValueListenableBuilder<TextScaler>(
                valueListenable: letra,
                builder: (_, TextScaler escala, _) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: escala),
                  child: hijo!,
                ),
              ),
      home: _construir(
        exportacion: exportacion,
        documentos: documentos,
        sesion: sesion,
        ahora: ahora,
        factor: factor,
        usuarios: usuarios,
        huella: huella,
      ),
    );

PantallaDeCierreDeCaja _construir({
  required _Documentos documentos,
  Sesion sesion = _rafael,
  DateTime? ahora,
  ResultadoSegundoFactor factor = ResultadoSegundoFactor.concedido,
  List<Usuario> usuarios = const <Usuario>[],
  SegundoFactorFalso? huella,
  _Exportacion? exportacion,
}) {
  final _Exportacion salida = exportacion ?? _Exportacion();
  return PantallaDeCierreDeCaja(
      sesion: sesion,
      controlDeAcceso: ControlDeAcceso(
        repositorioUsuarios: RepositorioUsuariosEnMemoria(usuarios),
        segundoFactor: huella ?? SegundoFactorFalso(factor),
        bitacora: BitacoraEnMemoria(),
        reloj: RelojFijo(ahora ?? _tarde),
        identificadores: GeneradorEnSecuencia(),
        autenticacion: Autenticacion(DerivadorFalso()),
      ),
      consultar: ConsultarCierreDeCaja(documentos),
      consultarTotales: ConsultarTotalesDePeriodo(documentos),
      consultarIngresos: ConsultarIngresosPorForma(documentos),
      consultarVendido: ConsultarLoMasVendido(documentos),
      exportar: ExportarVentas(
        registro: salida,
        hoja: salida,
        guardador: salida,
        bitacora: BitacoraEnMemoria(),
        reloj: RelojFijo(ahora ?? _tarde),
        identificadores: GeneradorEnSecuencia(),
      ),
      reloj: RelojFijo(ahora ?? _tarde),
    );
}

Widget _pantallaConRuta({
  required _Documentos documentos,
  required SegundoFactorFalso huella,
  Sesion sesion = _rafael,
  DateTime? ahora,
  _Exportacion? exportacion,
}) =>
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _construir(
                  exportacion: exportacion,
                  documentos: documentos,
                  sesion: sesion,
                  ahora: ahora,
                  huella: huella,
                ),
              ),
            ),
            child: const Text('Abrir el cierre'),
          ),
        ),
      ),
    );

/// Monta la pantalla y no espera a que todo se estabilice.
Future<void> _montarConDialogo(WidgetTester t, Widget pantalla) async {
  await t.pumpWidget(pantalla);
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
}

CierreCaja _cierre({int facturas = 3, int vendido = 135000, int recibido = 90000}) => CierreCaja(
      dia: DiaContable.deTexto('2026-09-06'),
      facturas: facturas,
      vendido: Colones.de(vendido),
      recibido: Colones.de(recibido),
    );

void main() {
  group('los tres números', () {
    testWidgets('muestra cuántas facturas, cuánto se vendió y cuánto entró',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();

      expect(find.text('3'), findsOneWidget);
      expect(find.text('₡135 000'), findsOneWidget);

      expect((t.widget(find.byKey(const Key('recibido'))) as Text).data, '₡90 000');
    });

    testWidgets('en el desglose el total se ve más grande que cada forma', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.byKey(const Key('total-desglose')), 200,
          scrollable: find.byType(Scrollable).first);

      double letra(Finder f) => t
          .widget<RichText>(find.descendant(of: f, matching: find.byType(RichText)))
          .text
          .style!
          .fontSize!;
      final double forma = letra(find
          .descendant(
              of: find.byKey(Key('forma-${FormaDePago.values.first.clave}')),
              matching: find.textContaining('₡'))
          .first);
      expect(forma, greaterThanOrEqualTo(16));
      final Finder fila = find.byKey(Key('forma-${FormaDePago.values.first.clave}'));
      expect(t.getRect(find.descendant(of: fila, matching: find.textContaining('₡'))).right,
          closeTo(t.getRect(fila).right, 1), reason: 'el monto va contra la derecha');
      expect(letra(find.byKey(const Key('total-desglose'))), greaterThan(forma + 4));
    });

    testWidgets('cada número lleva su etiqueta, no son tres cifras sueltas',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();

      expect(find.text('Facturas emitidas'), findsOneWidget);
      expect(find.text('Monto vendido'), findsOneWidget);
      expect(find.text('Dinero recibido'), findsOneWidget);
    });

    testWidgets('explica por qué lo vendido y lo recibido difieren', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('por-que-difieren')), findsOneWidget);
    });

    testWidgets('si coinciden, esa explicación NO aparece', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(
        documentos: _Documentos(cierre: _cierre(vendido: 90000, recibido: 90000)),
      ));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('por-que-difieren')), findsNothing);
    });
  });

  group('el día que se ofrece primero lleva el corte de las 22:00', () {
    testWidgets('a las 15:00 abre en el día de hoy', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos, ahora: _tarde));
      await t.pumpAndSettle();

      expect(documentos.pedidos, <String>['2026-09-06']);
      expect(find.text('Día 06/09/2026'), findsOneWidget);
    });

    testWidgets('a las 22:30 abre en el día SIGUIENTE, igual que la venta que se emita',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos, ahora: _deNoche));
      await t.pumpAndSettle();

      expect(documentos.pedidos, <String>['2026-09-07']);
      expect(find.text('Día 07/09/2026'), findsOneWidget);
    });
  });

  group('un día sin ventas', () {
    testWidgets('muestra los ceros Y dice que no hubo ventas', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos()));
      await t.pumpAndSettle();

      expect((t.widget(find.byKey(const Key('facturas'))) as Text).data, '0');
      expect((t.widget(find.byKey(const Key('vendido'))) as Text).data, '₡0');
      expect((t.widget(find.byKey(const Key('recibido'))) as Text).data, '₡0');
      expect(find.byKey(const Key('sin-ventas')), findsOneWidget);
      expect(find.byKey(const Key('error-cierre')), findsNothing);
    });

    testWidgets('un día con ventas NO muestra ese aviso', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('sin-ventas')), findsNothing);
    });

    testWidgets('un día sin ventas pero con abonos NO dice que no hubo nada', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(
        documentos: _Documentos(cierre: _cierre(facturas: 0, vendido: 0, recibido: 45000)),
      ));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('sin-ventas')), findsOneWidget);
      expect(find.text('₡45 000'), findsOneWidget);
      expect(
        find.byKey(const Key('por-que-difieren')),
        findsOneWidget,
        reason: 'Sin esto, «no hubo ventas» al lado de ₡45 000 recibidos parece un defecto.',
      );
    });
  });

  group('elegir otro día', () {
    testWidgets('se puede abrir el selector de día', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('elegir-dia')));
      await t.pumpAndSettle();

      expect(find.byType(DatePickerDialog), findsOneWidget);
    });

    testWidgets('elegir otro día vuelve a consultar, con ESE día', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      expect(documentos.pedidos, <String>['2026-09-06']);

      await t.tap(find.byKey(const Key('elegir-dia')));
      await t.pumpAndSettle();
      await t.tap(find.text('4'));
      await t.tap(find.text('Aceptar'));
      await t.pumpAndSettle();

      expect(documentos.pedidos, <String>['2026-09-06', '2026-09-04']);
      expect(find.text('Día 04/09/2026'), findsOneWidget);
    });

    testWidgets('cancelar el selector no vuelve a consultar', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('elegir-dia')));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancelar'));
      await t.pumpAndSettle();

      expect(
        documentos.pedidos,
        <String>['2026-09-06'],
        reason: 'Cancelar no cambia el día, así que volver a consultar sería trabajo y una '
            'segunda pasada por el segundo factor sin que nadie pidiera nada.',
      );
    });

    testWidgets('ahora SÍ ofrece las cuatro granularidades', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('abrir-filtro')));
      await t.pumpAndSettle();

      expect(find.text('Día'), findsOneWidget);
      expect(find.text('Semana'), findsOneWidget);
      expect(find.text('Mes'), findsOneWidget);
      expect(find.text('Año'), findsOneWidget);
    });
  });

  group('el permiso vale mientras la pantalla esté abierta', () {
    testWidgets('cambiar de día NO vuelve a pedir la huella', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());
      final SegundoFactorFalso huella =
          SegundoFactorFalso(ResultadoSegundoFactor.concedido);

      await t.pumpWidget(_pantalla(documentos: documentos, huella: huella));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('elegir-dia')));
      await t.pumpAndSettle();
      await t.tap(find.text('4'));
      await t.tap(find.text('Aceptar'));
      await t.pumpAndSettle();

      expect(
        documentos.pedidos,
        <String>['2026-09-06', '2026-09-04'],
        reason: 'Los dos días se consultaron: lo que no se repitió es la huella, no la consulta.',
      );
      expect(huella.vecesSolicitado, 1);
    });

    testWidgets('el permiso muere con la ruta, y volver a entrar la pide de nuevo',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());
      final SegundoFactorFalso huella =
          SegundoFactorFalso(ResultadoSegundoFactor.concedido);

      await t.pumpWidget(_pantallaConRuta(documentos: documentos, huella: huella));
      await t.tap(find.text('Abrir el cierre'));
      await t.pumpAndSettle();
      expect(huella.vecesSolicitado, 1);

      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();

      await t.tap(find.text('Abrir el cierre'));
      await t.pumpAndSettle();

      expect(
        huella.vecesSolicitado,
        2,
        reason: 'Salir del módulo y volver a entrar es exactamente lo que el segundo factor '
            'protege: el supuesto de la decisión es alguien que toma el teléfono desbloqueado.',
      );
    });

    testWidgets('un rechazo NO se guarda: reintentar vuelve a pedirla', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());
      final SegundoFactorFalso huella = SegundoFactorFalso(ResultadoSegundoFactor.negado);

      await t.pumpWidget(_pantalla(documentos: documentos, huella: huella));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('error-cierre')), findsOneWidget);
      expect(huella.vecesSolicitado, 1);

      await t.tap(find.byKey(const Key('elegir-dia')));
      await t.pumpAndSettle();
      await t.tap(find.text('4'));
      await t.tap(find.text('Aceptar'));
      await t.pumpAndSettle();

      expect(huella.vecesSolicitado, 2);
    });
  });

  group('el segundo factor, sus cuatro ramas', () {
    testWidgets('concedido · se ven los números', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();

      expect(find.text('₡135 000'), findsOneWidget);
    });

    testWidgets('cancelado · no se ven hasta confirmar con la contraseña',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await _montarConDialogo(t, _pantalla(
        documentos: documentos,
        factor: ResultadoSegundoFactor.negado,
        usuarios: <Usuario>[await _propietario()],
      ));

      expect(find.text('₡135 000'), findsNothing);
      expect(documentos.pedidos, isEmpty, reason: 'Sin permiso no se lee nada.');

      await t.enterText(find.widgetWithText(TextField, 'Contraseña'), _contrasena);
      await t.tap(find.text('Confirmar'));
      await t.pumpAndSettle();

      expect(find.text('₡135 000'), findsOneWidget);
    });

    testWidgets('sin biometría configurada · pide la contraseña del propietario',
        (WidgetTester t) async {
      await _montarConDialogo(t, _pantalla(
        documentos: _Documentos(cierre: _cierre()),
        factor: ResultadoSegundoFactor.noConfigurado,
        usuarios: <Usuario>[await _propietario()],
      ));

      expect(find.widgetWithText(TextField, 'Contraseña'), findsOneWidget);
      expect(
        find.textContaining('para ver el cierre de caja'),
        findsOneWidget,
        reason: 'El diálogo extraído recibe el motivo por parámetro, y decir a qué se está '
            'entrando es la única señal que Rafael tiene de qué está autorizando.',
      );
    });

    testWidgets('bloqueada por intentos · conduce al mismo diálogo', (WidgetTester t) async {
      await _montarConDialogo(t, _pantalla(
        documentos: _Documentos(cierre: _cierre()),
        factor: ResultadoSegundoFactor.bloqueadoTemporalmente,
        usuarios: <Usuario>[await _propietario()],
      ));

      expect(find.widgetWithText(TextField, 'Contraseña'), findsOneWidget);
    });
  });

  group('el camino alternativo por contraseña', () {
    testWidgets('la contraseña correcta abre el cierre', (WidgetTester t) async {
      await _montarConDialogo(t, _pantalla(
        documentos: _Documentos(cierre: _cierre()),
        factor: ResultadoSegundoFactor.noConfigurado,
        usuarios: <Usuario>[await _propietario()],
      ));

      await t.enterText(find.byType(TextField), _contrasena);
      await t.tap(find.text('Confirmar'));
      await t.pumpAndSettle();

      expect(find.text('₡135 000'), findsOneWidget);
    });

    testWidgets('cancelar el diálogo no abre nada, y no es un error', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await _montarConDialogo(t, _pantalla(
        documentos: documentos,
        factor: ResultadoSegundoFactor.noConfigurado,
        usuarios: <Usuario>[await _propietario()],
      ));

      await t.tap(find.text('Cancelar'));
      await t.pumpAndSettle();

      expect(find.text('₡135 000'), findsNothing);
      expect(find.byKey(const Key('error-cierre')), findsOneWidget);
      expect(documentos.pedidos, isEmpty);
    });
  });

  group('el permiso', () {
    testWidgets('la colaboradora recibe el motivo y no los números', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos, sesion: _gabriela));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('error-cierre')), findsOneWidget);
      expect(find.text('₡135 000'), findsNothing);
      expect(documentos.pedidos, isEmpty);
    });
  });

  group('la franja angosta', () {
    testWidgets('los tres números y el selector de día entran sin desplazar',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();

      final double alto = t.getSize(find.byType(MaterialApp)).height;
      final double ultimo = t.getBottomLeft(find.byKey(const Key('recibido'))).dy;

      expect(
        ultimo,
        lessThan(alto),
        reason: 'El dinero recibido es el último de los tres y el que Rafael más busca. Si '
            'queda fuera, la pantalla contesta a medias.',
      );
      expect(t.getTopLeft(find.byKey(const Key('elegir-dia'))).dy, greaterThanOrEqualTo(0));
    });

    testWidgets('en escritorio es el mismo widget, no una implementación aparte',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(1400, 900);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();

      expect(find.byType(PantallaDeCierreDeCaja), findsOneWidget);
      expect(find.text('₡135 000'), findsOneWidget);
    });
  });

  group('cuando la lectura falla', () {
    testWidgets('lo dice, y no se confunde con un día sin ventas', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos(falla: true)));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('error-cierre')), findsOneWidget);
      expect(find.byKey(const Key('sin-ventas')), findsNothing);
      expect(find.text('0'), findsNothing);
    });
  });

  group('la semana, el mes y el año', () {
    /// Elige una granularidad en el filtro y consulta.
    Future<void> elegir(WidgetTester t, String chip) async {
      await t.tap(find.byKey(const Key('abrir-filtro')));
      await t.pumpAndSettle();
      await t.tap(find.text(chip));
      await t.pumpAndSettle();
      await t.tap(find.text('Buscar'));
      await t.pumpAndSettle();
    }

    testWidgets('el mes muestra UNA FILA POR MES, no un total', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Mes');

      expect(documentos.aniosPedidos, <int>[2026]);
      expect(find.byKey(const Key('fila-2026-01')), findsOneWidget);

      await t.scrollUntilVisible(find.byKey(const Key('fila-2026-12')), 300);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('fila-2026-12')), findsOneWidget);
    });

    testWidgets('cada fila lleva los TRES números del requisito', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Mes');

      await t.scrollUntilVisible(find.byKey(const Key('fila-2026-09')), 300);
      await t.pumpAndSettle();

      expect(find.text('09/2026'), findsOneWidget);
      expect(find.text('₡135 000'), findsOneWidget);
      expect(find.text('₡90 000'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('el año muestra el acumulado, no doce filas', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Año');

      expect(documentos.rangosPedidos, <String>['2026-01-01..2026-12-31']);
      expect(find.byKey(const Key('fila-2026-01')), findsNothing);
      expect(find.byKey(const Key('vendido')), findsOneWidget);
    });

    testWidgets('la semana también es un agregado', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Semana');

      expect(documentos.rangosPedidos, <String>['2026-08-31..2026-09-06']);
      expect(find.byKey(const Key('fila-2026-01')), findsNothing);
      expect(find.byKey(const Key('vendido')), findsOneWidget);
    });

    testWidgets('el día sigue haciendo lo de la historia', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      expect(documentos.pedidos, <String>['2026-09-06']);
      expect(documentos.rangosPedidos, isEmpty);
      expect(documentos.aniosPedidos, isEmpty);
    });

    testWidgets('un año sin ventas dice que no hubo nada, nombrando el período',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre(), totalEnCero: true);

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Año');

      expect(find.byKey(const Key('sin-ventas-periodo')), findsOneWidget);
      expect(find.textContaining('2026'), findsWidgets);
    });

    testWidgets('una SERIE entera en cero también lo dice, nombrando el año',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre(), totalEnCero: true);

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Mes');

      await t.scrollUntilVisible(find.byKey(const Key('sin-ventas-periodo')), 300);
      await t.pumpAndSettle();

      expect(find.text('No hubo ventas en 2026.'), findsOneWidget);
    });

    testWidgets('el filtro elige otro día y se cierra sin buscar', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('abrir-filtro')));
      await t.pumpAndSettle();

      await t.tap(find.descendant(
        of: find.byType(ControlDePeriodo),
        matching: find.byIcon(Icons.event),
      ));
      await t.pumpAndSettle();
      await t.tap(find.text('4'));
      await t.tap(find.text('Aceptar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cerrar'));
      await t.pumpAndSettle();

      expect(
        documentos.pedidos,
        <String>['2026-09-06'],
        reason: 'Elegir un día en el filtro y cerrarlo no consulta: para eso está «Buscar».',
      );
    });

    testWidgets('cambiar de granularidad NO vuelve a pedir la huella',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());
      final SegundoFactorFalso huella = SegundoFactorFalso(ResultadoSegundoFactor.concedido);

      await t.pumpWidget(_pantalla(documentos: documentos, huella: huella));
      await t.pumpAndSettle();
      await elegir(t, 'Mes');
      await elegir(t, 'Año');

      expect(huella.vecesSolicitado, 1);
    });

    testWidgets('un fallo al traer la serie se dice, y no se confunde con ceros',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre(), fallaTotales: true);

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Mes');

      expect(find.byKey(const Key('error-cierre')), findsOneWidget);
    });

    testWidgets('el AGREGADO también explica por qué difieren',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Año');

      expect(find.byKey(const Key('por-que-difieren')), findsOneWidget);
    });

    testWidgets('si en el agregado coinciden, la explicación NO aparece',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre(), totalEnCero: true);

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Año');

      expect(find.byKey(const Key('por-que-difieren')), findsNothing);
    });

    testWidgets('la SERIE lo explica una vez, no doce',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Mes');

      await t.scrollUntilVisible(find.byKey(const Key('por-que-difieren')), 300);
      await t.pumpAndSettle();

      expect(find.byKey(const Key('por-que-difieren')), findsOneWidget);
    });

    testWidgets('una serie entera en cero no explica ninguna diferencia',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre(), totalEnCero: true);

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Mes');

      expect(find.byKey(const Key('por-que-difieren')), findsNothing);
    });

    testWidgets('el período que viaja con la SERIE es el AÑO, no un mes suelto',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre(), totalEnCero: true);

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Mes');

      await t.scrollUntilVisible(find.byKey(const Key('sin-ventas-periodo')), 300);
      await t.pumpAndSettle();

      expect(find.text('No hubo ventas en 2026.'), findsOneWidget);
      expect(find.textContaining('en el mes del'), findsNothing);
    });

    testWidgets('la serie lleva encabezado: cuatro columnas de números sin rótulo no se leen',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Mes');

      expect(find.byKey(const Key('encabezado-serie')), findsOneWidget);
      expect(find.text('Vendido'), findsOneWidget);
      expect(find.text('Recibido'), findsOneWidget);
    });

    testWidgets('en franja angosta la serie es alcanzable con el pulgar',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(360 * 3, 640 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);

      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();
      await elegir(t, 'Mes');

      await t.scrollUntilVisible(find.byKey(const Key('fila-2026-12')), 300);
      await t.pumpAndSettle();

      expect(find.byKey(const Key('fila-2026-12')), findsOneWidget);
    });
  });

  group('por dónde entró el dinero', () {
    /// Elige una granularidad en el filtro y consulta.
    Future<void> elegir(WidgetTester t, String chip) async {
      await t.tap(find.byKey(const Key('abrir-filtro')));
      await t.pumpAndSettle();
      await t.tap(find.text(chip));
      await t.pumpAndSettle();
      await t.tap(find.text('Buscar'));
      await t.pumpAndSettle();
    }

    testWidgets('el DÍA muestra el desglose con las tres formas y su suma',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      expect(documentos.formasPedidas, <String>['2026-09-06..2026-09-06']);
      expect(find.byKey(const Key('forma-EFECTIVO')), findsOneWidget);
      expect(find.byKey(const Key('forma-SINPE')), findsOneWidget);
      expect(find.byKey(const Key('forma-TRANSFERENCIA')), findsOneWidget);
    });

    testWidgets('la forma que no se usó aparece en CERO, no se saltea',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('forma-TRANSFERENCIA')),
          matching: find.text('₡0'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('la SEMANA y el AÑO también lo llevan', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Semana');

      expect(documentos.formasPedidas.last, '2026-08-31..2026-09-06');
      expect(find.byKey(const Key('forma-EFECTIVO')), findsOneWidget);

      await elegir(t, 'Año');

      expect(documentos.formasPedidas.last, '2026-01-01..2026-12-31');
      expect(find.byKey(const Key('forma-EFECTIVO')), findsOneWidget);
    });

    testWidgets('el MES no lo lleva, y lo DICE', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      final int antes = documentos.formasPedidas.length;
      await elegir(t, 'Mes');

      expect(find.byKey(const Key('forma-EFECTIVO')), findsNothing);
      await t.scrollUntilVisible(find.byKey(const Key('sin-desglose')), 300);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('sin-desglose')), findsOneWidget);
      expect(documentos.formasPedidas, hasLength(antes),
          reason: 'con el mes NO se pide el desglose: sería una consulta que nadie mira');
    });

    testWidgets('la suma del desglose y «Dinero recibido» son el mismo número',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('recibido')), findsOneWidget);
      expect(find.byKey(const Key('total-desglose')), findsOneWidget);
      expect(
        (t.widget(find.byKey(const Key('total-desglose'))) as Text).data,
        (t.widget(find.byKey(const Key('recibido'))) as Text).data,
      );
    });

    testWidgets('y en el AÑO también, donde los dos números vienen de casos DISTINTOS',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Año');

      await t.scrollUntilVisible(find.byKey(const Key('total-desglose')), 300);
      await t.pumpAndSettle();

      expect(
        (t.widget(find.byKey(const Key('total-desglose'))) as Text).data,
        (t.widget(find.byKey(const Key('recibido'))) as Text).data,
      );
    });

    testWidgets('un período sin ingresos muestra las tres en cero', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre(), totalEnCero: true);

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, 'Año');

      expect(find.byKey(const Key('forma-EFECTIVO')), findsOneWidget);
      expect(
        (t.widget(find.byKey(const Key('total-desglose'))) as Text).data,
        '₡0',
      );
    });

    testWidgets('si el desglose falla se dice, y no se confunde con ceros',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre(), fallaTotales: true);

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('error-cierre')), findsOneWidget);
      expect(find.byKey(const Key('forma-EFECTIVO')), findsNothing);
    });

    testWidgets('en franja angosta el desglose se alcanza con el pulgar',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(390 * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);

      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();

      await t.scrollUntilVisible(find.byKey(const Key('total-desglose')), 300);
      await t.pumpAndSettle();

      expect(find.byKey(const Key('total-desglose')), findsOneWidget);
      expect(find.byKey(const Key('forma-TRANSFERENCIA')), findsOneWidget);
    });

    testWidgets('DOS consultas por búsqueda y UNA sola huella', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());
      final SegundoFactorFalso huella =
          SegundoFactorFalso(ResultadoSegundoFactor.concedido);

      await t.pumpWidget(_pantalla(documentos: documentos, huella: huella));
      await t.pumpAndSettle();
      await elegir(t, 'Año');

      expect(documentos.formasPedidas, hasLength(2));
      expect(huella.vecesSolicitado, 1, reason: 'dos consultas por búsqueda, una sola huella');
    });
  });

  group('lo que más se vendió, en la pantalla', () {
    /// Elige una granularidad en el filtro y consulta.
    Future<void> elegir(WidgetTester t, String chip) async {
      await t.tap(find.byKey(const Key('abrir-filtro')));
      await t.pumpAndSettle();
      await t.tap(find.text(chip));
      await t.pumpAndSettle();
      await t.tap(find.text('Buscar'));
      await t.pumpAndSettle();
    }

    testWidgets('el DÍA muestra el reporte, con su descripción y su cantidad',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      expect(documentos.vendidoPedido, <String>['2026-09-06..2026-09-06']);

      await t.scrollUntilVisible(find.byKey(const Key('lo-mas-vendido')), 300);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('lo-mas-vendido')), findsOneWidget);
      expect(find.byKey(const Key('vendido-PRODUCTO-tenis')), findsOneWidget);
      expect(
        find.descendant(of: find.byKey(const Key('vendido-PRODUCTO-tenis')), matching: find.text('5')),
        findsOneWidget,
      );
    });

    testWidgets('cada renglón dice si es producto o servicio', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.byKey(const Key('lo-mas-vendido')), 300);
      await t.pumpAndSettle();

      expect(
        find.descendant(
            of: find.byKey(const Key('vendido-PRODUCTO-tenis')), matching: find.text('Producto')),
        findsOneWidget,
      );
      expect(
        find.descendant(
            of: find.byKey(const Key('vendido-SERVICIO-ruedo')), matching: find.text('Servicio')),
        findsOneWidget,
      );
    });

    /// Una granularidad por prueba, y no las dos en una.
    Future<void> conElChip(WidgetTester t, String chip, String rangoEsperado) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await elegir(t, chip);

      expect(documentos.vendidoPedido.last, rangoEsperado);
      await t.scrollUntilVisible(find.byKey(const Key('vendido-PRODUCTO-tenis')), 300);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('vendido-PRODUCTO-tenis')), findsOneWidget);
    }

    testWidgets('la SEMANA también lo lleva', (WidgetTester t) async {
      await conElChip(t, 'Semana', '2026-08-31..2026-09-06');
    });

    testWidgets('el AÑO también lo lleva', (WidgetTester t) async {
      await conElChip(t, 'Año', '2026-01-01..2026-12-31');
    });

    testWidgets('el MES no lo lleva, y lo DICE con SU motivo', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      final int antes = documentos.vendidoPedido.length;
      await elegir(t, 'Mes');

      expect(find.byKey(const Key('lo-mas-vendido')), findsNothing);
      await t.scrollUntilVisible(find.byKey(const Key('sin-lo-mas-vendido')), 300);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('sin-lo-mas-vendido')), findsOneWidget);
      expect(documentos.vendidoPedido, hasLength(antes),
          reason: 'con el mes NO se pide el reporte: sería una consulta que nadie mira');
    });

    testWidgets('un período sin ventas lo dice, no deja el hueco',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos();

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.byKey(const Key('vendido-vacio')), 300);
      await t.pumpAndSettle();

      expect(find.byKey(const Key('vendido-vacio')), findsOneWidget);
    });

    testWidgets('si la consulta falla se dice, y no se confunde con un período vacío',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre(), fallaTotales: true);

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('vendido-vacio')), findsNothing);
      expect(find.byKey(const Key('lo-mas-vendido')), findsNothing);
    });

    testWidgets('TRES consultas por búsqueda y UNA sola huella',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(cierre: _cierre());
      final SegundoFactorFalso huella = SegundoFactorFalso(ResultadoSegundoFactor.concedido);

      await t.pumpWidget(_pantalla(documentos: documentos, huella: huella));
      await t.pumpAndSettle();
      await elegir(t, 'Semana');

      expect(documentos.vendidoPedido, hasLength(2));
      expect(documentos.formasPedidas, hasLength(2));
      expect(huella.vecesSolicitado, 1,
          reason: 'tres consultas por búsqueda, una sola huella');
    });

    testWidgets('el reporte entra en franja angosta', (WidgetTester t) async {
      t.view.physicalSize = const Size(360 * 3, 640 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);

      final _Documentos documentos = _Documentos(cierre: _cierre());

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.byKey(const Key('vendido-PRODUCTO-tenis')), 300);
      await t.pumpAndSettle();

      expect(find.byKey(const Key('vendido-PRODUCTO-tenis')), findsOneWidget);
      expect(t.takeException(), isNull,
          reason: 'un Row que desborda no cambia de tamaño: pinta la franja y lanza');
    });
  });

  group('exportar las ventas desde el cierre', () {
    final Finder boton = find.byKey(const Key('exportar-ventas'));
    const String aviso =
        'El archivo lleva nombres de clientes y lo que deben. Quien lo tenga puede leerlo.';

    Future<_Exportacion> montar(
      WidgetTester t, {
      SegundoFactorFalso? huella,
      DateTime? ahora,
      List<Usuario> usuarios = const <Usuario>[],
    }) async {
      final _Exportacion exportacion = _Exportacion();
      await t.pumpWidget(_pantalla(
        documentos: _Documentos(cierre: _cierre()),
        exportacion: exportacion,
        huella: huella,
        ahora: ahora,
        usuarios: usuarios,
      ));
      await t.pumpAndSettle();
      return exportacion;
    }

    Future<void> pedir(WidgetTester t, String granularidad) async {
      await t.tap(find.byKey(const Key('abrir-filtro')));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(ChoiceChip, granularidad));
      await t.pump();
      await t.tap(find.widgetWithText(FilledButton, 'Buscar'));
      await t.pumpAndSettle();
    }

    /// Toca el botón y sigue adelante en el aviso.
    Future<void> exportar(WidgetTester t) async {
      await t.tap(boton);
      await t.pumpAndSettle();
      await t.tap(find.text('Seguir'));
      await t.pumpAndSettle();
    }

    VoidCallback manejador(WidgetTester t) => t.widget<ButtonStyleButton>(boton).onPressed!;

    final Map<String, (String, String)> vistas = <String, (String, String)>{
      'Día': ('Exportar el 06/09/2026', 'ventas-2026-09-06-a-2026-09-06.xlsx'),
      'Semana': (
        'Exportar la semana del 31/08/2026 al 06/09/2026',
        'ventas-2026-08-31-a-2026-09-06.xlsx'
      ),

      'Mes': ('Exportar 2026', 'ventas-2026-01-01-a-2026-12-31.xlsx'),
      'Año': ('Exportar 2026', 'ventas-2026-01-01-a-2026-12-31.xlsx'),
    };

    for (final MapEntry<String, (String, String)> vista in vistas.entries) {
      testWidgets('en «${vista.key}» el botón nombra lo que exporta, y exporta eso',
          (WidgetTester t) async {
        final _Exportacion exportacion = await montar(t);
        await pedir(t, vista.key);

        expect(find.descendant(of: boton, matching: find.text(vista.value.$1)), findsOneWidget);
        await exportar(t);

        expect(exportacion.nombres, <String>[vista.value.$2]);
      });
    }

    testWidgets('con el filtro a medio elegir exporta lo que está en pantalla',
        (WidgetTester t) async {
      final _Exportacion exportacion = await montar(t);
      await t.tap(find.byKey(const Key('abrir-filtro')));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(ChoiceChip, 'Año'));
      await t.pumpAndSettle();

      expect(find.descendant(of: boton, matching: find.text('Exportar el 06/09/2026')),
          findsOneWidget);
      await exportar(t);

      expect(exportacion.periodos, <Periodo>[Periodo.dia(DiaContable.deTexto('2026-09-06'))]);
    });

    testWidgets('sin resultado en pantalla no hay qué exportar', (WidgetTester t) async {
      await montar(t, huella: SegundoFactorFalso(ResultadoSegundoFactor.negado));

      expect(boton, findsNothing);
    });

    testWidgets('a la colaboradora no se le ofrece', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos(), sesion: _gabriela));
      await t.pumpAndSettle();

      expect(boton, findsNothing);
    });

    testWidgets('avisa qué lleva el archivo, y «Cancelar» no sigue', (WidgetTester t) async {
      final SegundoFactorFalso huella = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final _Exportacion exportacion = await montar(t, huella: huella);

      await t.tap(boton);
      await t.pumpAndSettle();
      expect(find.text(aviso), findsOneWidget);
      await t.tap(find.text('Cancelar'));
      await t.pumpAndSettle();

      expect(huella.vecesSolicitado, 1, reason: 'Solo la del cierre.');
      expect(exportacion.periodos, isEmpty);
      expect(exportacion.nombres, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      expect(manejador(t), isNotNull);
    });

    testWidgets('pide confirmar la identidad en CADA exportación, con su motivo',
        (WidgetTester t) async {
      final SegundoFactorFalso huella = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final _Exportacion exportacion = await montar(t, huella: huella);

      await exportar(t);
      await exportar(t);

      expect(huella.vecesSolicitado, 3);
      expect(huella.ultimoMotivo, 'Confirme su identidad para exportar las ventas. Si prefiere la contraseña, cancele');
      expect(exportacion.nombres, hasLength(2));
    });

    testWidgets('si no confirma, dice el motivo y no sale nada', (WidgetTester t) async {
      final SegundoFactorFalso huella = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final _Exportacion exportacion =
          await montar(t, huella: huella, usuarios: <Usuario>[await _propietario()]);
      huella.respuesta = ResultadoSegundoFactor.negado;

      await exportar(t);
      await t.tap(find.text('Cancelar'));
      await t.pumpAndSettle();

      expect(find.text('No se confirmó la identidad'), findsOneWidget);
      expect(exportacion.periodos, isEmpty);
      expect(exportacion.nombres, isEmpty);
    });

    testWidgets('sin biometría pide la contraseña, para exportar las ventas',
        (WidgetTester t) async {
      final SegundoFactorFalso huella = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      final _Exportacion exportacion =
          await montar(t, huella: huella, usuarios: <Usuario>[await _propietario()]);
      huella.respuesta = ResultadoSegundoFactor.noConfigurado;

      await exportar(t);
      expect(find.textContaining('contraseña del propietario para exportar las ventas'),
          findsOneWidget);
      await t.enterText(find.byType(TextField), _contrasena);
      await t.tap(find.text('Confirmar'));
      await t.pumpAndSettle();

      expect(exportacion.nombres, hasLength(1));
    });

    testWidgets('dos toques en el mismo cuadro, un solo archivo', (WidgetTester t) async {
      final _Exportacion exportacion = await montar(t);
      final VoidCallback tocar = manejador(t);

      tocar();
      tocar();
      await t.pumpAndSettle();
      expect(find.text(aviso), findsOneWidget);
      await t.tap(find.text('Seguir'));
      await t.pumpAndSettle();

      expect(exportacion.nombres, hasLength(1));
    });

    testWidgets('mientras guarda lo dice y no acepta otro toque', (WidgetTester t) async {
      final _Exportacion exportacion = await montar(t);
      exportacion.espera = Completer<void>();

      await exportar(t);

      expect(find.descendant(of: boton, matching: find.text('Exportando las ventas…')),
          findsOneWidget);
      expect(t.widget<ButtonStyleButton>(boton).onPressed, isNull);

      exportacion.espera!.complete();
      await t.pumpAndSettle();
      expect(manejador(t), isNotNull);
    });

    testWidgets('mientras guarda, «atrás» no saca de la pantalla', (WidgetTester t) async {
      final _Exportacion exportacion = _Exportacion()..espera = Completer<void>();
      await t.pumpWidget(_pantallaConRuta(
        documentos: _Documentos(cierre: _cierre()),
        huella: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
        exportacion: exportacion,
      ));
      await t.tap(find.text('Abrir el cierre'));
      await t.pumpAndSettle();
      await exportar(t);

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(PantallaDeCierreDeCaja), findsOneWidget);

      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Se está exportando el archivo: espere a que termine.'), findsOneWidget);
      expect(find.byType(PantallaDeCierreDeCaja), findsOneWidget);

      exportacion.espera!.complete();
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(PantallaDeCierreDeCaja), findsNothing);
    });

    testWidgets('al terminar dice que guardó', (WidgetTester t) async {
      await montar(t);

      await exportar(t);

      expect(find.text('Se guardó el archivo de las ventas.'), findsOneWidget);
    });

    testWidgets('cancelar al elegir dónde guardar no muestra nada',
        (WidgetTester t) async {
      final _Exportacion exportacion = await montar(t);
      exportacion.resultado = ResultadoDeGuardado.cancelado;

      await exportar(t);

      expect(exportacion.nombres, hasLength(1));
      expect(find.byType(SnackBar), findsNothing);
      expect(manejador(t), isNotNull);
    });

    testWidgets('si falla antes de guardar no habla de un archivo a medias',
        (WidgetTester t) async {
      final _Exportacion exportacion = await montar(t);
      exportacion.falloAlConsultar = StateError('la base no contestó');

      await exportar(t);

      expect(find.text('No se pudieron exportar las ventas. Intente de nuevo.'), findsOneWidget);
      expect(exportacion.nombres, isEmpty);
      expect(manejador(t), isNotNull);
    });

    testWidgets('si falla al guardar lo dice, sin texto crudo y sin afirmar que guardó',
        (WidgetTester t) async {
      final _Exportacion exportacion = await montar(t);
      exportacion.fallo = StateError('errno 32 C:/ruta/ficticia');

      await exportar(t);

      expect(
        find.text('No se pudieron exportar las ventas. Si quedó un archivo a medias, bórrelo. '
            'Si estaba abierto, ciérrelo e intente de nuevo.'),
        findsOneWidget,
      );
      expect(find.textContaining('errno'), findsNothing);
      expect(find.textContaining('Se guardó'), findsNothing);
      expect(manejador(t), isNotNull);
    });

    testWidgets('el botón es lo primero del cuerpo, antes del filtro', (WidgetTester t) async {
      await montar(t);
      await t.tap(find.byKey(const Key('abrir-filtro')));
      await t.pumpAndSettle();

      expect(find.descendant(of: find.byType(AppBar), matching: boton), findsNothing);
      expect(t.getRect(boton).bottom, lessThanOrEqualTo(t.getRect(find.byType(Card)).top));
    });

    const Map<String, TextScaler> letras = <String, TextScaler>{
      'normal': TextScaler.noScaling,
      'al doble': TextScaler.linear(2),
      'al doble como Android 14': _EscalaDeAndroid14(),
    };
    const Map<String, String> nombresLargos = <String, String>{
      'Día': 'Exportar el 30/12/2026',
      'Semana': 'Exportar la semana del 28/12/2026 al 03/01/2027',
      'Mes': 'Exportar 2026',
      'Año': 'Exportar 2026',
    };

    for (final Size pantalla in const <Size>[Size(320, 568), Size(568, 320)]) {
      for (final MapEntry<String, TextScaler> letra in letras.entries) {
        testWidgets(
            '${pantalla.width.toInt()}x${pantalla.height.toInt()}, letra ${letra.key}: '
            'el nombre entero, sin tapar el título ni «Filtro»', (WidgetTester t) async {
          addTearDown(t.view.reset);
          final ValueNotifier<TextScaler> escala =
              ValueNotifier<TextScaler>(TextScaler.noScaling);
          await t.pumpWidget(_pantalla(
            documentos: _Documentos(totalEnCero: true),
            ahora: DateTime.utc(2026, 12, 30, 15),
            letra: escala,
          ));
          await t.pumpAndSettle();

          for (final MapEntry<String, String> vista in nombresLargos.entries) {
            t.view.reset();
            escala.value = TextScaler.noScaling;
            await t.pumpAndSettle();
            await pedir(t, vista.key);
            t.view.physicalSize = pantalla;
            t.view.devicePixelRatio = 1;
            escala.value = letra.value;
            await t.pumpAndSettle();

            final Rect caja = t.getRect(boton);
            final Finder filtro = find.byKey(const Key('abrir-filtro'));
            expect(caja.overlaps(t.getRect(find.text('Cierre de caja'))), isFalse,
                reason: vista.key);
            expect(caja.overlaps(t.getRect(filtro)), isFalse, reason: vista.key);
            expect(filtro.hitTestable(), findsOneWidget, reason: vista.key);
            expect(boton.hitTestable(), findsOneWidget, reason: vista.key);

            final Finder nombre = find.descendant(of: boton, matching: find.text(vista.value));
            final Rect texto = t.getRect(nombre);
            final RenderParagraph parrafo = t.renderObject<RenderParagraph>(nombre);
            expect(parrafo.size.height,
                greaterThanOrEqualTo(parrafo.getMaxIntrinsicHeight(parrafo.size.width)),
                reason: vista.key);

            expect(parrafo.maxLines, isNull, reason: vista.key);
            expect(parrafo.didExceedMaxLines, isFalse, reason: vista.key);
            expect((Offset.zero & pantalla).contains(texto.topLeft), isTrue, reason: vista.key);
            expect(texto.right, lessThanOrEqualTo(pantalla.width), reason: vista.key);
            expect(texto.bottom, lessThanOrEqualTo(pantalla.height), reason: vista.key);
            expect(caja.contains(texto.topLeft), isTrue, reason: vista.key);
            expect(texto.bottom, lessThanOrEqualTo(caja.bottom), reason: vista.key);
          }
        });
      }
    }

    testWidgets('en 320x568 el aviso y el resultado se alcanzan',
        (WidgetTester t) async {
      addTearDown(t.view.reset);
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      final _Exportacion exportacion = await montar(t);

      await t.tap(boton);
      await t.pumpAndSettle();
      expect(find.text(aviso).hitTestable(), findsOneWidget);
      expect(find.text('Cancelar').hitTestable(), findsOneWidget);
      await t.tap(find.text('Seguir'));
      await t.pumpAndSettle();

      expect(find.text('Se guardó el archivo de las ventas.').hitTestable(), findsOneWidget);
      expect(exportacion.nombres, hasLength(1));
    });

    final Map<String, Future<void> Function(WidgetTester)> formasDeCerrar =
        <String, Future<void> Function(WidgetTester)>{
      'con «atrás»': (WidgetTester t) => t.binding.handlePopRoute(),
      'tocando fuera': (WidgetTester t) => t.tapAt(const Offset(5, 5)),
    };
    for (final MapEntry<String, Future<void> Function(WidgetTester)> forma
        in formasDeCerrar.entries) {
      testWidgets('cerrar el aviso ${forma.key} no exporta', (WidgetTester t) async {
        final SegundoFactorFalso huella = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
        final _Exportacion exportacion = await montar(t, huella: huella);

        await t.tap(boton);
        await t.pumpAndSettle();
        await forma.value(t);
        await t.pumpAndSettle();

        expect(find.text(aviso), findsNothing);
        expect(huella.vecesSolicitado, 1, reason: 'Solo la del cierre.');
        expect(exportacion.periodos, isEmpty);
      });
    }

    testWidgets('si una consulta falla después de un resultado, el botón se va',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos();
      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      await pedir(t, 'Año');
      expect(boton, findsOneWidget);

      documentos.fallaTotales = true;
      await pedir(t, 'Semana');

      expect(find.byKey(const Key('error-cierre')), findsOneWidget);
      expect(boton, findsNothing);
    });

    testWidgets('mientras consulta, el botón no se puede tocar', (WidgetTester t) async {
      final _Documentos documentos = _Documentos();
      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      documentos.esperaTotales = Completer<void>();

      await t.tap(find.byKey(const Key('abrir-filtro')));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(ChoiceChip, 'Año'));
      await t.pump();
      await t.tap(find.widgetWithText(FilledButton, 'Buscar'));
      await t.pump();

      expect(t.widget<ButtonStyleButton>(boton).onPressed, isNull);

      documentos.esperaTotales!.complete();
      await t.pumpAndSettle();
      expect(manejador(t), isNotNull);
    });
  });

  group('un toque doble abre una sola vez', () {
    testWidgets('el calendario del día', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos(cierre: _cierre())));
      await t.pumpAndSettle();
      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();
      final VoidCallback tocar = t.widget<ButtonStyleButton>(find.ancestor(
          of: find.text('Día 06/09/2026'), matching: find.bySubtype<ButtonStyleButton>())).onPressed!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(find.byType(DatePickerDialog, skipOffstage: false), findsOneWidget);
    });
  });
}
