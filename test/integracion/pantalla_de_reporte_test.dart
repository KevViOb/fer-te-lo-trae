import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/adaptadores/entrada/pantalla_de_reporte_de_cotizaciones.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_conversion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import '../aplicacion/dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 9, 15, 15);

const String _contrasena = 'la-del-propietario';

const Sesion _rafael =
    Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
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

Widget _pantalla({
  required _Documentos documentos,
  Sesion sesion = _rafael,
  ResultadoSegundoFactor factor = ResultadoSegundoFactor.concedido,
  List<Usuario> usuarios = const <Usuario>[],
  SegundoFactorFalso? huella,
}) =>
    MaterialApp(
      home: _construir(
        documentos: documentos,
        sesion: sesion,
        factor: factor,
        usuarios: usuarios,
        huella: huella,
      ),
    );

PantallaDeReporteDeCotizaciones _construir({
  required _Documentos documentos,
  Sesion sesion = _rafael,
  ResultadoSegundoFactor factor = ResultadoSegundoFactor.concedido,
  List<Usuario> usuarios = const <Usuario>[],
  SegundoFactorFalso? huella,
}) =>
    PantallaDeReporteDeCotizaciones(
      sesion: sesion,
      controlDeAcceso: ControlDeAcceso(
        repositorioUsuarios: RepositorioUsuariosEnMemoria(usuarios),
        segundoFactor: huella ?? SegundoFactorFalso(factor),
        bitacora: BitacoraEnMemoria(),
        reloj: RelojFijo(_ahora),
        identificadores: GeneradorEnSecuencia(),
        autenticacion: Autenticacion(DerivadorFalso()),
      ),
      consultar: ConsultarConversion(repositorio: documentos),
      reloj: RelojFijo(_ahora),
    );

Widget _pantallaConRuta({
  required _Documentos documentos,
  required SegundoFactorFalso huella,
}) =>
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _construir(documentos: documentos, huella: huella),
              ),
            ),
            child: const Text('Abrir el reporte'),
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

void main() {
  group('el reporte que ve el propietario', () {
    testWidgets('muestra los tres números: entregadas, convertidas y el porcentaje',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(
        documentos: _Documentos(const TasaDeConversion(entregadas: 10, convertidas: 4)),
      ));
      await t.pumpAndSettle();

      expect(find.text('40 %'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.textContaining('Cotizaciones entregadas'), findsOneWidget);
      expect(find.textContaining('Convertidas en venta'), findsOneWidget);
    });

    testWidgets('abre en el mes en curso y no en el día', (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(const TasaDeConversion(entregadas: 3, convertidas: 1));

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      expect(documentos.pedido?.granularidad, Granularidad.mes);
      expect(documentos.pedido?.desde.texto, '2026-09-01');
      expect(documentos.pedido?.hasta.texto, '2026-09-30');
    });

    testWidgets('sin cotizaciones dice cero y explica por qué', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(
        documentos: _Documentos(const TasaDeConversion(entregadas: 0, convertidas: 0)),
      ));
      await t.pumpAndSettle();

      expect(find.text('0 %'), findsOneWidget);

      expect(find.textContaining('No se entregó ninguna cotización'), findsOneWidget);
    });

    testWidgets('con cotizaciones y ninguna convertida NO aparece ese aviso',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(
        documentos: _Documentos(const TasaDeConversion(entregadas: 5, convertidas: 0)),
      ));
      await t.pumpAndSettle();

      expect(find.text('0 %'), findsOneWidget);
      expect(find.textContaining('No se entregó ninguna cotización'), findsNothing);
    });
  });

  group('el segundo factor, sus cuatro ramas', () {
    testWidgets('concedido · se ve el reporte', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(
        documentos: _Documentos(const TasaDeConversion(entregadas: 2, convertidas: 1)),
      ));
      await t.pumpAndSettle();

      expect(find.text('50 %'), findsOneWidget);
    });

    testWidgets('cancelado · no se ve el reporte sin la contraseña',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(const TasaDeConversion(entregadas: 2, convertidas: 1));

      await _montarConDialogo(t, _pantalla(
        documentos: documentos,
        factor: ResultadoSegundoFactor.negado,
        usuarios: <Usuario>[await _propietario()],
      ));
      expect(find.widgetWithText(TextField, 'Contraseña'), findsOneWidget);
      await t.tap(find.text('Cancelar'));
      await t.pumpAndSettle();

      expect(find.text('50 %'), findsNothing);
      expect(find.textContaining('No se confirmó la identidad'), findsOneWidget);
      expect(documentos.veces, 0);
    });

    testWidgets('sin biometría configurada · pide la contraseña del propietario',
        (WidgetTester t) async {
      await _montarConDialogo(t, _pantalla(
        documentos: _Documentos(const TasaDeConversion(entregadas: 4, convertidas: 3)),
        factor: ResultadoSegundoFactor.noConfigurado,
        usuarios: <Usuario>[await _propietario()],
      ));

      expect(find.widgetWithText(TextField, 'Contraseña'), findsOneWidget);
    });

    testWidgets('bloqueada por intentos · conduce al mismo diálogo', (WidgetTester t) async {
      await _montarConDialogo(t, _pantalla(
        documentos: _Documentos(const TasaDeConversion(entregadas: 4, convertidas: 3)),
        factor: ResultadoSegundoFactor.bloqueadoTemporalmente,
        usuarios: <Usuario>[await _propietario()],
      ));

      expect(find.widgetWithText(TextField, 'Contraseña'), findsOneWidget);
    });
  });

  group('el camino alternativo por contraseña', () {
    testWidgets('la contraseña correcta abre el reporte', (WidgetTester t) async {
      await _montarConDialogo(t, _pantalla(
        documentos: _Documentos(const TasaDeConversion(entregadas: 4, convertidas: 3)),
        factor: ResultadoSegundoFactor.noConfigurado,
        usuarios: <Usuario>[await _propietario()],
      ));

      await t.enterText(find.byType(TextField), _contrasena);
      await t.tap(find.text('Confirmar'));
      await t.pumpAndSettle();

      expect(find.text('75 %'), findsOneWidget);
    });

    testWidgets('la contraseña equivocada no abre nada', (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(const TasaDeConversion(entregadas: 4, convertidas: 3));

      await _montarConDialogo(t, _pantalla(
        documentos: documentos,
        factor: ResultadoSegundoFactor.noConfigurado,
        usuarios: <Usuario>[await _propietario()],
      ));

      await t.enterText(find.byType(TextField), 'no es esa');
      await t.tap(find.text('Confirmar'));
      await t.pumpAndSettle();

      expect(find.text('75 %'), findsNothing);
      expect(documentos.veces, 0);
    });

    testWidgets('cerrar el diálogo sin escribir tampoco abre nada', (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(const TasaDeConversion(entregadas: 4, convertidas: 3));

      await _montarConDialogo(t, _pantalla(
        documentos: documentos,
        factor: ResultadoSegundoFactor.noConfigurado,
        usuarios: <Usuario>[await _propietario()],
      ));

      await t.tap(find.text('Cancelar'));
      await t.pumpAndSettle();

      expect(find.text('75 %'), findsNothing);
      expect(documentos.veces, 0);
    });

    testWidgets('el campo aparece vacío al reabrir, sin la contraseña anterior',
        (WidgetTester t) async {
      await _montarConDialogo(t, _pantalla(
        documentos: _Documentos(const TasaDeConversion(entregadas: 4, convertidas: 3)),
        factor: ResultadoSegundoFactor.noConfigurado,
        usuarios: <Usuario>[await _propietario()],
      ));

      await t.enterText(find.byType(TextField), 'la equivocada');
      await t.tap(find.text('Confirmar'));
      await t.pumpAndSettle();

      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();
      await t.tap(find.text('Buscar'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));

      final TextField campo = t.widget<TextField>(find.byType(TextField));
      expect(campo.controller?.text, isEmpty,
          reason: 'La contraseña del intento anterior no puede seguir en el campo');
    });

    testWidgets('sin propietario registrado no hay camino alternativo', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(
        documentos: _Documentos(const TasaDeConversion(entregadas: 4, convertidas: 3)),
        factor: ResultadoSegundoFactor.noConfigurado,
      ));
      await t.pumpAndSettle();

      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('No hay propietario registrado'), findsOneWidget);
    });
  });

  group('la colaboradora no consulta reportes', () {
    testWidgets('entra a la pantalla y recibe el mensaje, no una pantalla vacía',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(const TasaDeConversion(entregadas: 9, convertidas: 9));

      await t.pumpWidget(_pantalla(documentos: documentos, sesion: _gabriela));
      await t.pumpAndSettle();

      expect(find.textContaining('Su rol no permite esta operación'), findsOneWidget);
      expect(find.text('100 %'), findsNothing);
      expect(documentos.veces, 0);
    });
  });

  group('el filtro por período', () {
    testWidgets('cambiar a año vuelve a consultar con el rango del año',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(const TasaDeConversion(entregadas: 20, convertidas: 5));

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();
      await t.tap(find.text('Año'));
      await t.pumpAndSettle();
      await t.tap(find.text('Buscar'));
      await t.pumpAndSettle();

      expect(documentos.pedido?.granularidad, Granularidad.anio);
      expect(documentos.pedido?.desde.texto, '2026-01-01');
      expect(find.text('25 %'), findsOneWidget);
    });
  });

  group('el permiso vale mientras la pantalla esté abierta', () {
    testWidgets('buscar otro período NO vuelve a pedir la huella', (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(const TasaDeConversion(entregadas: 20, convertidas: 5));
      final SegundoFactorFalso huella =
          SegundoFactorFalso(ResultadoSegundoFactor.concedido);

      await t.pumpWidget(_pantalla(documentos: documentos, huella: huella));
      await t.pumpAndSettle();

      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();
      await t.tap(find.text('Año'));
      await t.pumpAndSettle();
      await t.tap(find.text('Buscar'));
      await t.pumpAndSettle();

      expect(
        documentos.pedido?.granularidad,
        Granularidad.anio,
        reason: 'La segunda búsqueda sí ocurrió: lo que no se repitió es la huella.',
      );
      expect(huella.vecesSolicitado, 1);
    });

    testWidgets('el permiso muere con la ruta, y volver a entrar la pide de nuevo',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(const TasaDeConversion(entregadas: 20, convertidas: 5));
      final SegundoFactorFalso huella =
          SegundoFactorFalso(ResultadoSegundoFactor.concedido);

      await t.pumpWidget(_pantallaConRuta(documentos: documentos, huella: huella));
      await t.tap(find.text('Abrir el reporte'));
      await t.pumpAndSettle();
      expect(huella.vecesSolicitado, 1);

      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      await t.tap(find.text('Abrir el reporte'));
      await t.pumpAndSettle();

      expect(huella.vecesSolicitado, 2);
    });

    testWidgets('un rechazo NO se guarda: reintentar vuelve a pedirla', (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(const TasaDeConversion(entregadas: 20, convertidas: 5));
      final SegundoFactorFalso huella = SegundoFactorFalso(ResultadoSegundoFactor.negado);

      await t.pumpWidget(_pantalla(documentos: documentos, huella: huella));
      await t.pumpAndSettle();
      expect(huella.vecesSolicitado, 1);

      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();
      await t.tap(find.text('Buscar'));
      await t.pumpAndSettle();

      expect(huella.vecesSolicitado, 2);
    });
  });

  group('un fallo posterior no borra el reporte que ya estaba', () {
    testWidgets('el error aparece AL LADO de los números, no en su lugar',
        (WidgetTester t) async {
      final _Documentos documentos =
          _Documentos(const TasaDeConversion(entregadas: 20, convertidas: 5));

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();
      expect(find.text('25 %'), findsOneWidget);

      documentos.falla = true;
      await t.tap(find.text('Filtro'));
      await t.pumpAndSettle();
      await t.tap(find.text('Año'));
      await t.pumpAndSettle();
      await t.tap(find.text('Buscar'));
      await t.pumpAndSettle();

      expect(
        find.text('No se pudo calcular el reporte. Intente de nuevo'),
        findsOneWidget,
      );
      expect(
        find.text('25 %'),
        findsOneWidget,
        reason: 'El reporte anterior sigue en pantalla. Borrarlo dejaría a Rafael sin el número '
            'que ya tenía por culpa de una consulta que ni siquiera pidió reemplazarlo.',
      );
    });
  });

  group('lo que el informe de cobertura pidió', () {
    testWidgets('si la consulta falla, se explica en vez de no pasar nada',
        (WidgetTester t) async {
      await t.pumpWidget(_pantalla(
        documentos: _Documentos(
          const TasaDeConversion(entregadas: 4, convertidas: 1),
          falla: true,
        ),
      ));
      await t.pumpAndSettle();

      expect(find.textContaining('No se pudo calcular el reporte'), findsOneWidget);
      expect(find.text('25 %'), findsNothing);
    });

    testWidgets('la contraseña se puede confirmar con la tecla de envío',
        (WidgetTester t) async {
      await _montarConDialogo(t, _pantalla(
        documentos: _Documentos(const TasaDeConversion(entregadas: 4, convertidas: 3)),
        factor: ResultadoSegundoFactor.noConfigurado,
        usuarios: <Usuario>[await _propietario()],
      ));

      await t.enterText(find.byType(TextField), _contrasena);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();

      expect(find.text('75 %'), findsOneWidget);
    });

    testWidgets('en franja angosta el filtro se abre y se cierra desde abajo',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(360 * 3, 640 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);

      await t.pumpWidget(_pantalla(
        documentos: _Documentos(const TasaDeConversion(entregadas: 10, convertidas: 4)),
      ));
      await t.pumpAndSettle();

      await t.tap(find.byType(FloatingActionButton));
      await t.pumpAndSettle();
      expect(find.text('Buscar'), findsOneWidget);

      await t.tap(find.text('Cerrar'));
      await t.pumpAndSettle();
      expect(find.text('Buscar'), findsNothing);
    });
  });

  group('una mano en el teléfono', () {
    testWidgets('en franja angosta el filtro queda en la mitad de abajo',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(360 * 3, 640 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);

      await t.pumpWidget(_pantalla(
        documentos: _Documentos(const TasaDeConversion(entregadas: 10, convertidas: 4)),
      ));
      await t.pumpAndSettle();

      final double alto = t.view.physicalSize.height / t.view.devicePixelRatio;
      final Offset centro = t.getCenter(find.byType(FloatingActionButton));

      expect(centro.dy, greaterThan(alto / 2));
    });
  });
}

class _Documentos implements RepositorioDocumentos {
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
  _Documentos(this.tasa, {this.falla = false});

  final TasaDeConversion tasa;

  /// Para ejercer la rama del fallo.
  bool falla;

  int veces = 0;
  Periodo? pedido;

  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) async {
    veces++;
    pedido = periodo;
    if (falla) {
      throw StateError('la base no contestó');
    }
    return tasa;
  }

  @override
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no guarda');

  @override
  Future<Factura?> porId(String id) => throw UnimplementedError('este doble no lee facturas');

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista facturas');

  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');

  @override
  Future<Cotizacion?> cotizacionPorId(String id) =>
      throw UnimplementedError('este doble no lee cotizaciones');

  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) =>
      throw UnimplementedError('este doble no busca la factura de una cotizacion');

  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca cotizaciones convertidas');
}
