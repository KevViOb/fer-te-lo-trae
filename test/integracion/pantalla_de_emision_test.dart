import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show DebugPrintCallback, debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/adaptadores/entrada/tarjeta_de_fila.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/buscar_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_saldo_del_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_emision.dart';
import 'package:fertelotrae/adaptadores/entrada/sugerencias_de_articulo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/compartir_documento.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_articulos_escritos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/articulos_escritos.dart';
import 'package:fertelotrae/nucleo/dominio/linea/articulo_escrito.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/documento_emitido.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_cotizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/compartidor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/emisor_comprobante.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/trabajo_aparte.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/adaptadores/entrada/formulario_de_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_clientes.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/resultado_de_codigo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/convertir_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/confirmacion_de_descuentos.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/guardar_documento.dart';
import '../aplicacion/dobles_de_respaldos.dart' show GuardadorFalso;
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import 'aplicacion_armada.dart' show letrasDeVerdad, ventanaChica;

final DateTime _ahora = DateTime.utc(2026, 8, 24, 15, 30);

const Sesion _rafael = Sesion(
  idUsuario: 'id-rafael',
  nombre: 'rafael',
  rol: Rol.propietario,
);

class _MotorDirecto implements MotorTransaccional {
  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) =>
      trabajo('contexto');
}

class _Secuencias implements SecuenciaDeDocumentos {
  _Secuencias({this.estadoDelTramo = const Holgado(1998), this.demoraDelEstado});

  final EstadoDeTramo estadoDelTramo;

  /// Cuánto tarda [estado] en contestar.
  final Duration? demoraDelEstado;

  int entregados = 0;
  int consultas = 0;

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {}

  @override
  Future<EstadoDeTramo> estado(SerieDeNumeracion serie, {UnidadDeTrabajo? uow}) async {
    consultas++;
    if (demoraDelEstado != null) {
      await Future<void>.delayed(demoraDelEstado!);
    }
    return estadoDelTramo;
  }

  @override
  Future<ResultadoDeNumeracion> siguiente(
    SerieDeNumeracion serie,
    UnidadDeTrabajo uow,
  ) async {
    if (estadoDelTramo is Agotado) {
      return const TramoAgotadoDelTodo(
        'El tramo de números de este equipo se agotó. Contacte a quien le da soporte.',
      );
    }
    entregados++;
    return NumeroAsignado(
      numero: NumeroDeDocumento(serie: serie, valor: 8000 + entregados - 1),
      estado: estadoDelTramo,
    );
  }

  @override
  Future<void> adelantarHasta(SerieDeNumeracion serie, int numero, UnidadDeTrabajo uow) async {}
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

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista facturas');

  _Documentos({this.compuerta});

  /// Deja la emisión en vuelo hasta que la prueba la suelte.
  final Completer<void>? compuerta;

  final List<Documento> guardadas = <Documento>[];

  @override
  Future<void> guardar(Documento factura, UnidadDeTrabajo uow) async {
    if (compuerta != null) {
      await compuerta!.future;
    }
    guardadas.add(factura);
  }

  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista cotizaciones');

  @override
  Future<Cotizacion?> cotizacionPorId(String id) =>
      throw UnimplementedError('este doble no lee cotizaciones');

  @override
  Future<Factura?> porId(String id) async => null;

  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) =>
      throw UnimplementedError('este doble no busca la factura de una cotizacion');

  /// Qué cotizaciones quedaron marcadas.
  final List<String> marcadas = <String>[];

  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) =>
      throw UnimplementedError('este doble no cuenta conversiones');

  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) async {
    final CotizacionYaConvertida? rechazo = yaConvertida;
    if (rechazo != null) {
      throw rechazo;
    }
    marcadas.add(cotizacionId);
  }

  /// Con qué se rechaza marcar, como si otra ventana la hubiera convertido primero.
  CotizacionYaConvertida? yaConvertida;
}

/// Los códigos de cliente de la computadora, para registrar desde la venta.
class _SecuenciaDeClientes implements SecuenciaDeClientes {
  int _ultimo = 8099;

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {
    _ultimo = bloque.desde - 1;
  }

  @override
  Future<ResultadoDeCodigo> siguiente(UnidadDeTrabajo uow) async =>
      CodigoAsignado(CodigoCliente(++_ultimo));
}

class _Pdf implements GeneradorPDF {
  _Pdf({this.falla = false});

  final bool falla;

  @override
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) async {
    if (falla) {
      throw StateError('no se pudo producir el documento');
    }
    return Uint8List.fromList(<int>[37, 80, 68, 70]);
  }
}

class _Emisor implements EmisorComprobante {
  @override
  Future<void> darPorEmitida(Factura factura) async {}
}

class _Compartidor implements CompartidorDeArchivo {
  final List<String> compartidos = <String>[];
  bool falla = false;

  @override
  Future<bool> compartirPdf(Uint8List bytes, String nombre) async {
    if (falla) {
      throw StateError('no hay con qué abrirlo');
    }
    compartidos.add(nombre);
    return true;
  }
}

class _Escenario {
  _Escenario({
    EstadoDeTramo estadoDelTramo = const Holgado(1998),
    Completer<void>? compuerta,
    bool pdfFalla = false,
    Duration? demoraDelEstado,
  }) {
    secuencias = _Secuencias(
      estadoDelTramo: estadoDelTramo,
      demoraDelEstado: demoraDelEstado,
    );
    documentos = _Documentos(compuerta: compuerta);
    compartidor = _Compartidor();
    clientes = _Clientes();
    cuentas = _CuentasEnMemoria();
    caso = EmitirFactura(
      documentos: documentos,
      cuentas: cuentas,
      secuencias: secuencias,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      pdf: _Pdf(falla: pdfFalla),
      clientes: clientes,
      emisor: _Emisor(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
    );
    casoDeCotizacion = EmitirCotizacion(
      documentos: documentos,
      secuencias: secuencias,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      pdf: _Pdf(falla: pdfFalla),
      clientes: clientes,
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
    );
  }

  late final _Secuencias secuencias;
  late final _Documentos documentos;
  late final _CuentasEnMemoria cuentas;
  late final _Clientes clientes;

  /// Deja un cliente en el padrón que el buscador de la pantalla consulta.
  void conCliente(String nombre, String id, int codigo) => clientes.padron.add(
        Cliente(
          id: id,
          codigo: CodigoCliente(codigo),
          nombre: nombre,
          creadoEn: _ahora,
        ),
      );
  /// Lo ya vendido, para las sugerencias.
  final _Articulos articulos = _Articulos();
  final _Aparte aparte = _Aparte();

  late final _Compartidor compartidor;
  GuardadorFalso guardador = GuardadorFalso(<String>[]);
  late final EmitirFactura caso;
  late final EmitirCotizacion casoDeCotizacion;

  /// El registro de siempre, con la cadena real sobre los dobles.
  late final RegistrarCliente registrar = RegistrarCliente(
    repositorio: clientes,
    secuencia: _SecuenciaDeClientes(),
    ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
    reloj: RelojFijo(_ahora),
    identificadores: GeneradorEnSecuencia(5000),
  );

  ControlDeAcceso get control => ControlDeAcceso(
        repositorioUsuarios: RepositorioUsuariosEnMemoria(),
        segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
        bitacora: BitacoraEnMemoria(),
        reloj: RelojFijo(_ahora),
        identificadores: GeneradorEnSecuencia(),
        autenticacion: Autenticacion(DerivadorFalso()),
      );

  Widget pantalla({
    Sesion sesion = _rafael,
    DocumentoAEmitir modo = DocumentoAEmitir.factura,
    ConversionPreparada? conversion,
  }) =>
      MaterialApp(
        home: PantallaDeEmision(
          modo: modo,
          conversion: conversion,
          sesion: sesion,
          reloj: RelojFijo(_ahora),
          controlDeAcceso: control,
          buscarClientes: BuscarClientes(clientes),
          registrarCliente: registrar,
          consultarSaldo: ConsultarSaldoDelCliente(cuentas),
          consultarArticulos: ConsultarArticulosEscritos(articulos, aparte),
          emitirFactura: caso,
          emitirCotizacion: casoDeCotizacion,
          compartir: CompartirDocumento(compartidor),
          guardar: GuardarDocumento(guardador),
          secuencias: secuencias,
          identificadores: GeneradorEnSecuencia(1000),
          dispositivoId: 'uuid-computadora',
        ),
      );
}

/// El armado del buscador, al momento.
class _Aparte implements TrabajoAparte {
  Completer<void>? espera;
  int trabajos = 0;

  @override
  Future<T> hacer<T>(T Function() trabajo) async {
    trabajos++;
    await espera?.future;
    return trabajo();
  }
}

class _Articulos implements ArticulosEscritos {
  final List<ArticuloEscrito> ya = <ArticuloEscrito>[];
  int lecturas = 0;
  bool falla = false;

  /// Si está, la lectura no contesta hasta que la prueba la suelte.
  Completer<void>? espera;

  @override
  Future<List<ArticuloEscrito>> vendidos() async {
    lecturas++;
    await espera?.future;
    if (falla) {
      throw StateError('la base no respondió');
    }
    return List<ArticuloEscrito>.of(ya);
  }
}

/// Escribe una línea y la agrega.
Future<void> _agregarLinea(
  WidgetTester t, {
  required String descripcion,
  required String precio,
  String cantidad = '1',
  int? descuentoEnColones,
  int? descuentoEnPorcentaje,
  DocumentoAEmitir modo = DocumentoAEmitir.factura,
}) async {
  await t.enterText(
      find.widgetWithText(TextField, modo.esCotizacion ? 'Qué se cotiza' : 'Qué se vendió'),
      descripcion);
  await t.enterText(find.widgetWithText(TextField, 'Cantidad'), cantidad);
  await t.enterText(find.widgetWithText(TextField, 'Precio unitario'), precio);
  await t.tap(find.text('Agregar a la ${modo.nombre}'));
  await t.pumpAndSettle();

  if (find.byKey(const Key('confirmar-descuento')).evaluate().isEmpty) {
    return;
  }
  await _responderDescuento(
    t,
    enColones: descuentoEnColones,
    enPorcentaje: descuentoEnPorcentaje,
  );
}

/// Contesta la pregunta del descuento que está en pantalla.
Future<void> _responderDescuento(
  WidgetTester t, {
  int? enColones,
  int? enPorcentaje,
}) async {
  if (enColones != null) {
    await t.tap(find.text('Sí, un monto en colones'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('valor-descuento')), '$enColones');
  } else if (enPorcentaje != null) {
    await t.tap(find.text('Sí, un porcentaje'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('valor-descuento')), '$enPorcentaje');
  }
  await t.tap(find.byKey(const Key('confirmar-descuento')));
  await t.pumpAndSettle();
}

/// Contesta la pregunta del envío.
Future<void> _responderEnvio(WidgetTester t, {int? monto}) async {
  if (monto != null) {
    await t.tap(find.text('Sí, se entrega a domicilio'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('monto-envio')), '$monto');
  }
  await t.tap(find.byKey(const Key('confirmar-envio')));
  await t.pumpAndSettle();
}

/// Termina la captura y recorre las preguntas obligatorias que separan la captura de la vista
/// previa.
Future<void> _cobrar(WidgetTester t) async {
  await t.tap(find.text('Continuar al cobro'));
  await t.pumpAndSettle();

  final String texto = t
      .widgetList<Text>(
        find.descendant(
          of: find.byKey(const Key('total-a-cobrar')),
          matching: find.byType(Text),
        ),
      )
      .last
      .data!;
  final int total = int.parse(texto.replaceAll(RegExp(r'[^0-9]'), ''));

  if (total == 0) {
    return;
  }

  await t.ensureVisible(find.text('SINPE Móvil'));
  await t.tap(find.text('SINPE Móvil'));
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const Key('monto-pago')), '$total');
  await t.ensureVisible(find.byKey(const Key('agregar-pago')));
  await t.tap(find.byKey(const Key('agregar-pago')));
  await t.pumpAndSettle();
}

Future<void> _revisar(
  WidgetTester t, {
  int? envio,
  int? descuentoAlEnvioEnColones,
  int? descuentoAlEnvioEnPorcentaje,
  int? descuentoTotalEnColones,
  int? descuentoTotalEnPorcentaje,
}) async {
  await t.tap(find.text('Revisar y emitir'));
  await t.pumpAndSettle();

  if (find.byKey(const Key('confirmar-envio')).evaluate().isEmpty &&
      find.byKey(const Key('confirmar-descuento')).evaluate().isEmpty) {
    return;
  }

  if (find.byKey(const Key('confirmar-envio')).evaluate().isNotEmpty) {
    await _responderEnvio(t, monto: envio);

    if (envio != null) {
      await _responderDescuento(
        t,
        enColones: descuentoAlEnvioEnColones,
        enPorcentaje: descuentoAlEnvioEnPorcentaje,
      );
    }
  }

  await _responderDescuento(
    t,
    enColones: descuentoTotalEnColones,
    enPorcentaje: descuentoTotalEnPorcentaje,
  );
}

void main() {
  group('la captura de líneas', () {
    testWidgets('agregar una línea la muestra con su subtotal', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');

      expect(find.text('Tenis'), findsOneWidget);
      expect(find.text('₡30 000'), findsWidgets);
    });

    testWidgets('cada línea suma al total de la vista previa', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _agregarLinea(t, descripcion: 'Sudadera', precio: '23000');
      await _revisar(t);

      expect(find.text('₡53 000'), findsWidgets);
    });

    testWidgets('quitar una línea la saca y recalcula', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _agregarLinea(t, descripcion: 'Sudadera', precio: '23000');

      await t.tap(find.byTooltip('Quitar').first);
      await t.pumpAndSettle();

      expect(find.text('Tenis'), findsNothing);
      expect(find.text('Sudadera'), findsOneWidget);
    });

    testWidgets('una cantidad de cero se rechaza y explica', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000', cantidad: '0');

      expect(find.textContaining('cantidad tiene que ser al menos uno'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Tenis'), findsNothing);
      expect(
        t.widget<TextField>(find.widgetWithText(TextField, 'Qué se vendió')).controller!.text,
        'Tenis',
      );
    });

    testWidgets('se puede agregar una línea de servicio', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await t.tap(find.text('Servicio'));
      await t.pumpAndSettle();
      await _agregarLinea(t, descripcion: 'Arreglo de ruedo', precio: '10000');

      expect(find.widgetWithText(ListTile, 'Arreglo de ruedo'), findsOneWidget);
      expect(find.byType(TarjetaDeFila), findsOneWidget);
      expect(find.text('₡10 000'), findsWidgets);
    });

    testWidgets('un precio negativo se rechaza', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '-500');

      expect(find.textContaining('precio no puede ser negativo'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Tenis'), findsNothing);
    });

    for (final (String que, String precio, String cantidad, String motivo)
        in <(String, String, String, String)>[
      ('un precio que pasa del tope', '1000000000000', '1', '₡999 999 999 999'),
      ('un precio por una cantidad que pasa del tope', '500000000000', '2', '₡999 999 999 999'),
      ('un precio que ni entra en un número', '99999999999999999999', '1', '₡999 999 999 999'),
      ('una cantidad que pasa del tope', '0', '1000000000000', 'cantidad no puede pasar de'),
      ('una cantidad que ni entra en un número', '0', '99999999999999999999',
          'cantidad no puede pasar de'),
    ]) {
      testWidgets('$que se rechaza y se explica', (WidgetTester t) async {
        await t.pumpWidget(_Escenario().pantalla());

        await _agregarLinea(t, descripcion: 'Tenis', precio: precio, cantidad: cantidad);

        expect(t.takeException(), isNull);
        expect(find.textContaining(motivo), findsOneWidget);
        expect(find.widgetWithText(ListTile, 'Tenis'), findsNothing);
        expect(find.widgetWithText(TextField, precio), findsOneWidget);
      });
    }

    testWidgets('una línea que ya no cabe en el documento se rechaza y se explica',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Casa', precio: '999999999999');
      await _agregarLinea(t, descripcion: 'Tenis', precio: '1');

      expect(t.takeException(), isNull);
      expect(find.textContaining('no puede sumar más de ₡999 999 999 999'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Casa'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Tenis'), findsNothing);
    });

    testWidgets('un precio de cero sí se acepta', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Llavero de regalo', precio: '0');

      expect(find.widgetWithText(ListTile, 'Llavero de regalo'), findsOneWidget);
    });

    testWidgets('una descripción vacía se rechaza', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: '   ', precio: '30000');

      expect(find.textContaining('necesita una descripción'), findsOneWidget);
    });

    testWidgets('el servicio no muestra talla, color ni marca', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      expect(find.text('Talla (opcional)'), findsOneWidget);

      await t.tap(find.text('Servicio'));
      await t.pumpAndSettle();

      expect(find.text('Talla (opcional)'), findsNothing);
      expect(find.text('Marca (opcional)'), findsNothing);
    });
  });

  group('la vista previa', () {
    testWidgets('emitir sin líneas se impide y se explica', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla());

      await _revisar(t);

      expect(find.textContaining('al menos un artículo'), findsOneWidget);
      expect(e.secuencias.entregados, 0);
    });

    testWidgets('mostrar la vista previa no consume ningún número', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);

      expect(find.text('Continuar al cobro'), findsOneWidget);
      expect(e.secuencias.entregados, 0);
      expect(e.documentos.guardadas, isEmpty);
    });

    testWidgets('la vista previa muestra cómo va el tramo', (WidgetTester t) async {
      final _Escenario e = _Escenario(estadoDelTramo: const PorAgotarse(87));
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);

      expect(find.textContaining('quedan 87 números'), findsOneWidget);
    });

    testWidgets('volver a editar no pierde ninguna línea', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _agregarLinea(t, descripcion: 'Sudadera', precio: '23000');

      await _revisar(t);
      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();

      expect(find.text('Tenis'), findsOneWidget);
      expect(find.text('Sudadera'), findsOneWidget);
      expect(find.text('Agregar a la factura'), findsOneWidget);
    });
  });

  group('la emisión', () {
    testWidgets('emitir guarda la factura y muestra su número', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(e.documentos.guardadas, hasLength(1));
      expect(find.textContaining('F-8000'), findsWidgets);
    });

    testWidgets('un doble toque emite una sola factura', (WidgetTester t) async {
      final Completer<void> compuerta = Completer<void>();
      final _Escenario e = _Escenario(compuerta: compuerta);
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);

      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.tap(find.text('Emitir factura'), warnIfMissed: false);

      await t.pump();
      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Se está guardando: espere a que termine.'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(PantallaDeEmision), findsOneWidget);

      compuerta.complete();
      await t.pumpAndSettle();

      expect(e.documentos.guardadas, hasLength(1));
      expect(
        e.secuencias.entregados,
        1,
        reason: 'Un segundo número consumido queda quemado para siempre: nada hace retroceder '
            'el consecutivo y la decisión rechazó ampliar los rangos.',
      );
    });

    testWidgets('mientras emite no se puede tocar ni el cobro, ni el cliente, ni el fiado',
        (WidgetTester t) async {
      final Completer<void> compuerta = Completer<void>();
      final _Escenario e = _Escenario(compuerta: compuerta)..conCliente('Ana Pérez', 'c-ana', 8000);
      await t.pumpWidget(e.pantalla());
      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);
      await t.ensureVisible(find.byKey(const Key('buscar-cliente')));
      await t.enterText(find.byKey(const Key('buscar-cliente')), 'ana');
      await t.pumpAndSettle();

      await t.tap(find.text('Emitir factura'));
      await t.pump();
      await t.pump();

      expect(
        t.widget<IconButton>(find.byKey(const Key('quitar-pago-0'))).onPressed,
        isNull,
      );
      expect(t.widget<OutlinedButton>(find.byKey(const Key('agregar-pago'))).onPressed, isNull);
      expect(t.widget<ListTile>(find.byKey(const Key('cliente-c-ana'))).onTap, isNull);
      expect(t.widget<SwitchListTile>(find.byKey(const Key('fiar-la-venta'))).onChanged, isNull);
      expect(
        t
            .widget<ButtonStyleButton>(
              find.ancestor(
                of: find.text('Registrar cliente nuevo'),
                matching: find.bySubtype<ButtonStyleButton>(),
              ),
            )
            .onPressed,
        isNull,
      );

      compuerta.complete();
      await t.pumpAndSettle();
      expect(e.documentos.guardadas, hasLength(1));
      expect(e.documentos.guardadas.single.clienteId, isNull);
    });

    for (final String control in <String>[
      'quitar-pago-0',
      'agregar-pago',
      'quitar-cliente',
      'cliente-c-ana',
      'registrar-cliente',
      'fiar-la-venta',
    ]) {
      final bool sinCliente = control == 'cliente-c-ana' || control == 'registrar-cliente';

      testWidgets('un toque en «$control» justo después de emitir tampoco entra',
          (WidgetTester t) async {
        t.view.physicalSize = const Size(600, 2000);
        t.view.devicePixelRatio = 1.0;
        addTearDown(t.view.reset);

        final Completer<void> compuerta = Completer<void>();
        final _Escenario e = _Escenario(compuerta: compuerta)
          ..conCliente('Ana Pérez', 'c-ana', 8000);
        await t.pumpWidget(e.pantalla());
        await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
        await _revisar(t);
        await _cobrar(t);
        await t.enterText(find.byKey(const Key('buscar-cliente')), 'ana');
        await t.pumpAndSettle();
        if (!sinCliente) {
          await t.tap(find.byKey(const Key('cliente-c-ana')));
          await t.pumpAndSettle();
        }
        await t.enterText(find.byKey(const Key('monto-pago')), '1000');
        await t.enterText(find.byKey(const Key('efectivo-entregado')), '1000');
        await t.pumpAndSettle();

        await t.tap(find.text('Emitir factura'));
        await t.tap(find.byKey(Key(control)));
        compuerta.completeError(StateError('la base no respondió'));
        await t.pumpAndSettle();

        expect(find.textContaining('No se pudo emitir'), findsOneWidget);
        expect(find.byKey(const Key('quitar-pago-0')), findsOneWidget);
        expect(find.byKey(const Key('quitar-pago-1')), findsNothing);
        expect(
          find.byKey(const Key('quitar-cliente')),
          sinCliente ? findsNothing : findsOneWidget,
        );
        expect(
          t.widget<SwitchListTile>(find.byKey(const Key('fiar-la-venta'))).value,
          isFalse,
        );
      });
    }

    testWidgets('si el documento falla, dice que la factura quedó emitida', (WidgetTester t) async {
      final _Escenario e = _Escenario(pdfFalla: true);
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(e.documentos.guardadas, hasLength(1));
      expect(find.textContaining('F-8000'), findsWidgets);
      expect(find.textContaining('quedó registrada'), findsOneWidget);
      expect(find.textContaining('NO la emita de nuevo'), findsOneWidget);
    });

    testWidgets('y no deja emitir otra vez', (WidgetTester t) async {
      final _Escenario e = _Escenario(pdfFalla: true);
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      await t.tap(find.text('Emitir factura'), warnIfMissed: false);
      await t.pumpAndSettle();

      expect(
        e.documentos.guardadas,
        hasLength(1),
        reason: 'Una segunda emisión quemaría otro número y duplicaría la venta.',
      );
      expect(e.secuencias.entregados, 1);
    });

    testWidgets('con el tramo por agotarse avisa después de emitir',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(estadoDelTramo: const PorAgotarse(87));
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(e.documentos.guardadas, hasLength(1));
      expect(find.textContaining('menos de cien'), findsOneWidget);
    });

    testWidgets('con el tramo agotado no emite y no promete ampliar',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(estadoDelTramo: const Agotado());
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(e.documentos.guardadas, isEmpty);
      expect(find.textContaining('se agotó'), findsWidgets);
      expect(find.textContaining('ampliar'), findsNothing);
    });

    testWidgets('a soporte se le niega y se le explica', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(
        e.pantalla(
          sesion: const Sesion(
            idUsuario: 'id-soporte',
            nombre: 'soporte',
            rol: Rol.soporte,
          ),
        ),
      );

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(e.documentos.guardadas, isEmpty);
      expect(e.secuencias.entregados, 0);

      expect(find.byKey(const Key('emitir-cobrado')), findsOneWidget);
    });

    testWidgets('terminar cierra la pantalla y devuelve lo emitido', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<DocumentoEmitido>(
                    builder: (_) => PantallaDeEmision(
                      modo: DocumentoAEmitir.factura,
                      sesion: _rafael,
                      reloj: RelojFijo(_ahora),
                      controlDeAcceso: e.control,
                      buscarClientes: BuscarClientes(e.clientes),
                      registrarCliente: e.registrar,
                      consultarSaldo: ConsultarSaldoDelCliente(e.cuentas),
                      consultarArticulos: ConsultarArticulosEscritos(e.articulos, e.aparte),
                      emitirFactura: e.caso,
                      emitirCotizacion: e.casoDeCotizacion,
                      compartir: CompartirDocumento(e.compartidor),
                      guardar: GuardarDocumento(e.guardador),
                      secuencias: e.secuencias,
                      identificadores: GeneradorEnSecuencia(1000),
                      dispositivoId: 'uuid-computadora',
                    ),
                  ),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );

      await t.tap(find.text('abrir'));
      await t.pumpAndSettle();
      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();
      await t.tap(find.text('Terminar'));
      await t.pumpAndSettle();

      expect(find.byType(PantallaDeEmision), findsNothing);
      expect(find.text('abrir'), findsOneWidget);
    });

    testWidgets('compartir entrega el PDF con el número como nombre',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();
      await t.tap(find.text('Compartir el documento'));
      await t.pumpAndSettle();

      expect(e.compartidor.compartidos, <String>['F-8000.pdf']);
    });

    testWidgets('emitir no comparte por su cuenta', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(e.compartidor.compartidos, isEmpty);
    });
  });

  group('el descuento por línea', () {
    testWidgets('capturar una línea desemboca siempre en la pregunta',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await t.enterText(find.widgetWithText(TextField, 'Qué se vendió'), 'Tenis');
      await t.enterText(find.widgetWithText(TextField, 'Precio unitario'), '30000');
      await t.tap(find.text('Agregar a la factura'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('confirmar-descuento')), findsOneWidget);
      expect(find.text('Agregar a la factura'), findsNothing);
    });

    testWidgets('la pregunta nombra sobre que se aplica', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await t.enterText(find.widgetWithText(TextField, 'Qué se vendió'), 'Tenis');
      await t.enterText(find.widgetWithText(TextField, 'Precio unitario'), '30000');
      await t.tap(find.text('Agregar a la factura'));
      await t.pumpAndSettle();

      expect(find.textContaining('Tenis'), findsWidgets);
      expect(find.textContaining('30 000'), findsWidgets);
    });

    testWidgets('un descuento en colones baja el total', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(
        t,
        descripcion: 'Tenis',
        precio: '30000',
        descuentoEnColones: 5000,
      );
      await _revisar(t);

      expect(find.textContaining('25 000'), findsWidgets);
    });

    testWidgets('un porcentaje también, y se ve la rebaja',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(
        t,
        descripcion: 'Tenis',
        precio: '30000',
        descuentoEnPorcentaje: 10,
      );

      expect(find.textContaining('30 000'), findsWidgets);
      expect(find.textContaining('3 000'), findsWidgets);
      expect(find.textContaining('27 000'), findsWidgets);
    });

    testWidgets('decir que no deja la línea entera', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);

      expect(find.textContaining('30 000'), findsWidgets);
    });

    testWidgets('desde la vista previa se corrige el descuento',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);

      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('descuento-1')));
      await t.pumpAndSettle();
      await _responderDescuento(t, enColones: 5000);

      expect(find.text('Agregar a la factura'), findsOneWidget);
      expect(find.textContaining('25 000'), findsWidgets);
    });

    testWidgets('y se puede quitar, y el total sube', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(
        t,
        descripcion: 'Tenis',
        precio: '30000',
        descuentoEnColones: 5000,
      );
      await _revisar(t);

      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('descuento-1')));
      await t.pumpAndSettle();
      await t.tap(find.text('No lleva descuento'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('confirmar-descuento')));
      await t.pumpAndSettle();

      expect(find.textContaining('30 000'), findsWidgets);
    });

    testWidgets('reabrir una línea con porcentaje llega con la respuesta puesta',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(
        t,
        descripcion: 'Tenis',
        precio: '30000',
        descuentoEnPorcentaje: 10,
      );

      await t.tap(find.byKey(const Key('descuento-1')));
      await t.pumpAndSettle();

      expect(find.widgetWithText(TextField, '10'), findsOneWidget);

      await t.enterText(find.byKey(const Key('valor-descuento')), '20');
      await t.tap(find.byKey(const Key('confirmar-descuento')));
      await t.pumpAndSettle();

      expect(find.textContaining('24 000'), findsWidgets);
    });

    testWidgets('cambiar de tipo reemplaza, no acumula',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await t.enterText(find.widgetWithText(TextField, 'Qué se vendió'), 'Tenis');
      await t.enterText(find.widgetWithText(TextField, 'Precio unitario'), '30000');
      await t.tap(find.text('Agregar a la factura'));
      await t.pumpAndSettle();

      await t.tap(find.text('Sí, un monto en colones'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('valor-descuento')), '5000');
      await t.tap(find.text('Sí, un porcentaje'));
      await t.pumpAndSettle();

      expect(find.widgetWithText(TextField, '5000'), findsNothing);

      await t.enterText(find.byKey(const Key('valor-descuento')), '10');
      await t.tap(find.byKey(const Key('confirmar-descuento')));
      await t.pumpAndSettle();

      expect(find.textContaining('27 000'), findsWidgets);
    });

    testWidgets('un porcentaje de más de 100 se rechaza y explica',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await t.enterText(find.widgetWithText(TextField, 'Qué se vendió'), 'Tenis');
      await t.enterText(find.widgetWithText(TextField, 'Precio unitario'), '30000');
      await t.tap(find.text('Agregar a la factura'));
      await t.pumpAndSettle();

      await t.tap(find.text('Sí, un porcentaje'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('valor-descuento')), '150');
      await t.tap(find.byKey(const Key('confirmar-descuento')));
      await t.pumpAndSettle();

      expect(find.textContaining('de 1 a 100'), findsOneWidget);

      expect(find.byKey(const Key('confirmar-descuento')), findsOneWidget);
      expect(find.widgetWithText(TextField, '150'), findsOneWidget);
    });

    testWidgets('sin escribir el monto se explica', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await t.enterText(find.widgetWithText(TextField, 'Qué se vendió'), 'Tenis');
      await t.enterText(find.widgetWithText(TextField, 'Precio unitario'), '30000');
      await t.tap(find.text('Agregar a la factura'));
      await t.pumpAndSettle();

      await t.tap(find.text('Sí, un monto en colones'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('confirmar-descuento')));
      await t.pumpAndSettle();

      expect(find.textContaining('Escriba cuánto'), findsOneWidget);
    });

    testWidgets('a soporte se le niega el descuento pero puede contestar que no',
        (WidgetTester t) async {
      const Sesion soporte = Sesion(
        idUsuario: 'id-soporte',
        nombre: 'soporte',
        rol: Rol.soporte,
      );
      await t.pumpWidget(_Escenario().pantalla(sesion: soporte));

      await t.enterText(find.widgetWithText(TextField, 'Qué se vendió'), 'Tenis');
      await t.enterText(find.widgetWithText(TextField, 'Precio unitario'), '30000');
      await t.tap(find.text('Agregar a la factura'));
      await t.pumpAndSettle();

      await t.tap(find.text('Sí, un monto en colones'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('valor-descuento')), '5000');
      await t.tap(find.byKey(const Key('confirmar-descuento')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('confirmar-descuento')), findsOneWidget);

      await t.tap(find.text('No lleva descuento'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('confirmar-descuento')));
      await t.pumpAndSettle();

      expect(find.text('Revisar y emitir'), findsOneWidget);
    });
  });

  group('el descuento al total', () {
    testWidgets('pasar a revisar desemboca siempre en la pregunta del total',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      await _responderEnvio(t);

      expect(find.byKey(const Key('confirmar-descuento')), findsOneWidget);
      expect(find.text('Continuar al cobro'), findsNothing);
    });

    testWidgets('la pregunta dice que es sobre el total y muestra el subtotal',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      await _responderEnvio(t);

      expect(find.text('¿Le hace descuento al total de la venta?'), findsOneWidget);
      expect(find.textContaining('Subtotal de la venta:'), findsOneWidget);
    });

    testWidgets('el caso de los 54 000', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(
        t,
        descripcion: 'Tenis',
        precio: '30000',
        descuentoEnPorcentaje: 10,
      );
      await _agregarLinea(t, descripcion: 'Sudadera', precio: '23000');
      await _agregarLinea(t, descripcion: 'Arreglo de ruedo', precio: '10000');

      await _revisar(t, descuentoTotalEnPorcentaje: 10);

      expect(find.textContaining('60 000'), findsWidgets);
      expect(find.textContaining('6 000'), findsWidgets);
      expect(find.textContaining('54 000'), findsWidgets);
    });

    testWidgets('un descuento al total en colones', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t, descuentoTotalEnColones: 5000);

      expect(find.textContaining('25 000'), findsWidgets);
    });

    testWidgets('decir que no deja el total igual al subtotal', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);

      expect(find.textContaining('30 000'), findsWidgets);

      expect(find.textContaining('Descuento'), findsNothing);
    });

    testWidgets('se puede corregir volviendo a editar', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t, descuentoTotalEnPorcentaje: 10);
      expect(find.textContaining('27 000'), findsWidgets);

      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();

      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      await _responderEnvio(t);
      expect(find.widgetWithText(TextField, '10'), findsOneWidget);

      await t.tap(find.text('No lleva descuento'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('confirmar-descuento')));
      await t.pumpAndSettle();

      expect(find.textContaining('30 000'), findsWidgets);
    });

    testWidgets('un porcentaje fuera de rango se rechaza y explica',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      await _responderEnvio(t);

      await t.tap(find.text('Sí, un porcentaje'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('valor-descuento')), '150');
      await t.tap(find.byKey(const Key('confirmar-descuento')));
      await t.pumpAndSettle();

      expect(find.textContaining('de 1 a 100'), findsOneWidget);
      expect(find.text('Continuar al cobro'), findsNothing);
    });

    testWidgets('quitar una línea recalcula la rebaja del total',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _agregarLinea(t, descripcion: 'Sudadera', precio: '20000');
      await _revisar(t, descuentoTotalEnPorcentaje: 10);
      expect(find.textContaining('45 000'), findsWidgets);

      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Quitar').last);
      await t.pumpAndSettle();

      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      await _responderEnvio(t);
      expect(find.widgetWithText(TextField, '10'), findsOneWidget);
      await t.tap(find.byKey(const Key('confirmar-descuento')));
      await t.pumpAndSettle();

      expect(find.textContaining('27 000'), findsWidgets);
    });

    testWidgets('contestar la del total no rebota al formulario (code-review)',
        (WidgetTester t) async {
      await t.pumpWidget(
        _Escenario(demoraDelEstado: const Duration(milliseconds: 200)).pantalla(),
      );

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      await _responderEnvio(t);
      await t.tap(find.byKey(const Key('confirmar-descuento')));

      await t.pump();
      await t.pump(const Duration(milliseconds: 50));

      expect(
        find.widgetWithText(TextField, 'Qué se vendió'),
        findsNothing,
        reason: 'no puede volver a la captura, ni de paso',
      );

      await t.pumpAndSettle();
      expect(find.text('Continuar al cobro'), findsOneWidget);
    });

    testWidgets('a soporte se le niega el descuento al total', (WidgetTester t) async {
      const Sesion soporte = Sesion(
        idUsuario: 'id-soporte',
        nombre: 'soporte',
        rol: Rol.soporte,
      );
      await t.pumpWidget(_Escenario().pantalla(sesion: soporte));

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      await _responderEnvio(t);

      await t.tap(find.text('Sí, un porcentaje'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('valor-descuento')), '10');
      await t.tap(find.byKey(const Key('confirmar-descuento')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('confirmar-descuento')), findsOneWidget);

      await t.tap(find.text('No lleva descuento'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('confirmar-descuento')));
      await t.pumpAndSettle();

      expect(find.text('Continuar al cobro'), findsOneWidget);
    });
  });

  group('la disposición', () {
    testWidgets('en el teléfono la acción principal queda en la franja de abajo',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(_Escenario().pantalla());
      await t.pumpAndSettle();

      final double alto = t.getSize(find.byType(MaterialApp)).height;
      final double boton = t.getCenter(find.text('Revisar y emitir')).dy;

      expect(
        boton,
        greaterThan(alto * 0.75),
        reason: 'La acción principal tiene que quedar al alcance del pulgar.',
      );
    });

    testWidgets('en escritorio es el mismo widget, no una implementación aparte',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(1400, 900);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(_Escenario().pantalla());
      await t.pumpAndSettle();

      expect(find.byType(PantallaDeEmision), findsOneWidget);
      expect(find.text('Revisar y emitir'), findsOneWidget);
    });
  });

  group('el envío a domicilio', () {
    testWidgets('pasar a revisar desemboca siempre en la pregunta del envío',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('confirmar-envio')), findsOneWidget);
      expect(find.text('Continuar al cobro'), findsNothing);
    });

    testWidgets('la pregunta nombra el envío y muestra el total de la venta',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      expect(find.text('¿Esta venta lleva envío a domicilio?'), findsOneWidget);
      expect(find.text('Total de la venta: ₡30 000'), findsOneWidget);
    });

    testWidgets('el monto solo se pide si la respuesta es sí',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('monto-envio')), findsNothing);

      await t.tap(find.text('Sí, se entrega a domicilio'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('monto-envio')), findsOneWidget);
    });

    testWidgets('contestar que no deja el documento sin línea de envío',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);

      expect(find.text('Envío a domicilio'), findsNothing);
    });

    testWidgets('contestar que sí agrega una línea que suma al total',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t, envio: 3000);

      expect(find.text('Envío a domicilio'), findsOneWidget);
    });

    testWidgets('un monto vacío se rechaza y explica', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();
      await t.tap(find.text('Sí, se entrega a domicilio'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('confirmar-envio')));
      await t.pumpAndSettle();

      expect(find.text('Escriba cuánto cuesta el envío'), findsOneWidget);
      expect(find.byKey(const Key('confirmar-envio')), findsOneWidget);
    });

    testWidgets('un monto negativo se rechaza y explica', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();
      await t.tap(find.text('Sí, se entrega a domicilio'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('monto-envio')), '-3000');
      await t.tap(find.byKey(const Key('confirmar-envio')));
      await t.pumpAndSettle();

      expect(find.text('El envío no puede ser negativo'), findsOneWidget);
      expect(find.byKey(const Key('confirmar-envio')), findsOneWidget);
    });

    testWidgets('un envío que pasa del tope, o que ya no cabe, se rechaza y se explica',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Casa', precio: '999999999999');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();
      await t.tap(find.text('Sí, se entrega a domicilio'));
      await t.pumpAndSettle();
      for (final (String monto, String motivo) in <(String, String)>[
        ('1000000000000', 'Ningún importe puede pasar de ₡999 999 999 999'),
        ('99999999999999999999', 'Ningún importe puede pasar de ₡999 999 999 999'),
        ('1', 'no puede sumar más de ₡999 999 999 999'),
      ]) {
        await t.enterText(find.byKey(const Key('monto-envio')), monto);
        await t.tap(find.byKey(const Key('confirmar-envio')));
        await t.pumpAndSettle();

        expect(t.takeException(), isNull);
        expect(find.textContaining(motivo), findsOneWidget, reason: monto);
        expect(find.byKey(const Key('confirmar-envio')), findsOneWidget);
      }
    });

    testWidgets('un envío de cero se acepta y se muestra', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t, envio: 0);

      expect(find.text('Envío a domicilio'), findsOneWidget);
    });

    testWidgets('capturar el monto abre la pregunta del descuento del envío',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();
      await _responderEnvio(t, monto: 3450);

      expect(find.text('¿Le hace descuento a Envío a domicilio?'), findsOneWidget);
      expect(find.text('Precio de la línea: ₡3 450'), findsOneWidget);
    });

    testWidgets('contestar el descuento del envío sigue a la pregunta del total',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();
      await _responderEnvio(t, monto: 3450);
      await _responderDescuento(t, enPorcentaje: 7);

      expect(find.text('¿Le hace descuento al total de la venta?'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Qué se vendió'), findsNothing);
    });

    testWidgets('un 41 % sobre el envío muestra la alerta y no emite',
        (WidgetTester t) async {
      final _Escenario escenario = _Escenario();
      await t.pumpWidget(escenario.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t, envio: 5000, descuentoAlEnvioEnPorcentaje: 41);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(find.text('Confirme el descuento'), findsOneWidget);
      expect(find.textContaining('Envío a domicilio'), findsWidgets);
      expect(escenario.documentos.guardadas, isEmpty);
    });

    testWidgets('volver a editar y revisar no vuelve a preguntar por el envío',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t, envio: 3000);

      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('confirmar-envio')), findsNothing);
      expect(find.byKey(const Key('confirmar-descuento')), findsOneWidget);

      await _responderDescuento(t);

      expect(find.text('Envío a domicilio'), findsOneWidget);
    });

    testWidgets('contestar que no y volver a editar no deja nada colgado',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);

      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();

      expect(find.text('Envío a domicilio'), findsNothing);

      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('confirmar-envio')), findsOneWidget);
      expect(find.byKey(const Key('monto-envio')), findsNothing);
    });

    testWidgets('el envío rebajable desde la lista de captura',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t, envio: 3450);

      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('descuento-2')), findsOneWidget);

      await t.tap(find.byKey(const Key('descuento-2')));
      await t.pumpAndSettle();

      expect(find.text('¿Le hace descuento a Envío a domicilio?'), findsOneWidget);

      await _responderDescuento(t, enPorcentaje: 7);
      await _revisar(t);

      expect(find.text('₡3 208'), findsOneWidget);
      expect(find.text('₡33 208'), findsWidgets);
    });

    testWidgets('quitar el envío permite volver a ponerlo', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t, envio: 3000);

      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.delete_outline).last);
      await t.pumpAndSettle();
      await _revisar(t, envio: 4000);

      expect(find.text('Envío a domicilio'), findsOneWidget);
    });

    testWidgets('con solo el envío no se puede revisar ni emitir',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t, envio: 3000);

      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.delete_outline).first);
      await t.pumpAndSettle();
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      expect(find.text('La factura necesita al menos un artículo o servicio'), findsOneWidget);
      expect(find.byKey(const Key('confirmar-envio')), findsNothing);
    });

    testWidgets('la factura con envío se emite y llega al documento',
        (WidgetTester t) async {
      final _Escenario escenario = _Escenario();
      await t.pumpWidget(escenario.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t, envio: 3000);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(escenario.documentos.guardadas.single.total, Colones.de(33000));
      expect(
        escenario.documentos.guardadas.single.lineas.last.lineaImpresa(),
        'Envío a domicilio',
      );
    });

    testWidgets('la pregunta entra en la franja angosta sin empujar la acción',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(_Escenario().pantalla());
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();
      await t.tap(find.text('Sí, se entrega a domicilio'));
      await t.pumpAndSettle();

      final double alto = t.getSize(find.byType(MaterialApp)).height;
      expect(t.getCenter(find.byKey(const Key('confirmar-envio'))).dy,
          greaterThan(alto * 0.75));
    });
  });

  group('la venta fiada en la pantalla', () {
    bool apagado(WidgetTester t, String clave) =>
        t.widget<FilledButton>(find.byKey(Key(clave))).onPressed == null;

    Future<void> llegarAlCobro(WidgetTester t) async {
      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();
    }

    Future<void> elegirCliente(WidgetTester t, String texto, String id) async {
      await t.ensureVisible(find.byKey(const Key('buscar-cliente')));
      await t.enterText(find.byKey(const Key('buscar-cliente')), texto);
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(Key('cliente-$id')));
      await t.tap(find.byKey(Key('cliente-$id')));
      await t.pumpAndSettle();
    }

    Future<void> marcarFiada(WidgetTester t) async {
      await t.ensureVisible(find.byKey(const Key('fiar-la-venta')));
      await t.tap(find.byKey(const Key('fiar-la-venta')));
      await t.pumpAndSettle();
    }

    testWidgets('marcar fiada enciende el botón sin registrar ningún pago',
        (WidgetTester t) async {
      final _Escenario e = _Escenario()..conCliente('Ana Pérez', 'c-ana', 8000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      expect(apagado(t, 'emitir-cobrado'), isTrue);

      await elegirCliente(t, 'ana', 'c-ana');
      await marcarFiada(t);

      expect(apagado(t, 'emitir-cobrado'), isFalse);
      expect(find.textContaining('Se le debe'), findsOneWidget);
    });

    testWidgets('la venta fiada llega al núcleo con su cliente y abre la deuda',
        (WidgetTester t) async {
      final _Escenario e = _Escenario()..conCliente('Ana Pérez', 'c-ana', 8000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await marcarFiada(t);
      await t.ensureVisible(find.byKey(const Key('emitir-cobrado')));
      await t.tap(find.byKey(const Key('emitir-cobrado')));
      await t.pumpAndSettle();

      expect(e.cuentas.abiertas, hasLength(1));
      expect(e.cuentas.abiertas.single.clienteId, 'c-ana');
      expect(e.cuentas.abiertas.single.montoOriginal, Colones.de(30000));
      expect(e.documentos.guardadas.single.clienteId, 'c-ana');
    });

    testWidgets('fiar sin cliente lo dice antes de emitir', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());
      await llegarAlCobro(t);
      await marcarFiada(t);

      expect(find.textContaining('hay que elegir el cliente'), findsOneWidget);
    });

    testWidgets('y si igual se emite, el núcleo lo rechaza y se explica',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await marcarFiada(t);
      await t.ensureVisible(find.byKey(const Key('emitir-cobrado')));
      await t.tap(find.byKey(const Key('emitir-cobrado')));
      await t.pumpAndSettle();

      expect(find.textContaining('elegir a quién se le fía'), findsOneWidget);
      expect(e.documentos.guardadas, isEmpty);
      expect(e.cuentas.abiertas, isEmpty);
    });

    testWidgets('fiar una parte deja la deuda por el faltante', (WidgetTester t) async {
      final _Escenario e = _Escenario()..conCliente('Ana Pérez', 'c-ana', 8000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await t.ensureVisible(find.text('SINPE Móvil'));
      await t.tap(find.text('SINPE Móvil'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('monto-pago')), '10000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();
      await marcarFiada(t);
      await t.ensureVisible(find.byKey(const Key('emitir-cobrado')));
      await t.tap(find.byKey(const Key('emitir-cobrado')));
      await t.pumpAndSettle();

      expect(e.cuentas.abiertas.single.montoOriginal, Colones.de(20000));
    });

    testWidgets('el buscador encuentra por nombre y por código', (WidgetTester t) async {
      final _Escenario e = _Escenario()
        ..conCliente('Ana Pérez', 'c-ana', 8000)
        ..conCliente('Bruno Solís', 'c-bruno', 8001);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);

      await t.ensureVisible(find.byKey(const Key('buscar-cliente')));
      await t.enterText(find.byKey(const Key('buscar-cliente')), 'bruno');
      await t.pumpAndSettle();
      expect(find.byKey(const Key('cliente-c-bruno')), findsOneWidget);
      expect(find.byKey(const Key('cliente-c-ana')), findsNothing);

      await t.enterText(find.byKey(const Key('buscar-cliente')), '8000');
      await t.pumpAndSettle();
      expect(find.byKey(const Key('cliente-c-ana')), findsOneWidget);
    });

    testWidgets('sin coincidencias lo dice en vez de quedarse mudo', (WidgetTester t) async {
      final _Escenario e = _Escenario()..conCliente('Ana Pérez', 'c-ana', 8000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);

      await t.ensureVisible(find.byKey(const Key('buscar-cliente')));
      await t.enterText(find.byKey(const Key('buscar-cliente')), 'zzz');
      await t.pumpAndSettle();

      expect(find.text('Ningún cliente coincide'), findsOneWidget);
    });

    testWidgets('un guion o un «+» es como no haber escrito nada', (WidgetTester t) async {
      final _Escenario e = _Escenario()..conCliente('Ana Pérez', 'c-ana', 8000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await t.ensureVisible(find.byKey(const Key('buscar-cliente')));

      for (final String escrito in <String>['-', '+', '+506 ']) {
        await t.enterText(find.byKey(const Key('buscar-cliente')), escrito);
        await t.pumpAndSettle();

        expect(find.text('Ningún cliente coincide'), findsNothing, reason: escrito);
        expect(e.clientes.busquedas, 0, reason: escrito);
      }
    });

    testWidgets('el cliente elegido se puede quitar', (WidgetTester t) async {
      final _Escenario e = _Escenario()..conCliente('Ana Pérez', 'c-ana', 8000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      expect(find.byKey(const Key('cliente-elegido')), findsOneWidget);

      await t.ensureVisible(find.byKey(const Key('quitar-cliente')));
      await t.tap(find.byKey(const Key('quitar-cliente')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('cliente-elegido')), findsNothing);
      expect(find.byKey(const Key('buscar-cliente')), findsOneWidget);
    });

    testWidgets('registrar un cliente nuevo desde el cobro vuelve con él elegido y la venta intacta',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);

      await t.ensureVisible(find.byKey(const Key('registrar-cliente')));
      await t.tap(find.byKey(const Key('registrar-cliente')));
      await t.pumpAndSettle();
      expect(find.byType(FormularioDeCliente), findsOneWidget);

      await t.enterText(find.widgetWithText(TextField, 'Nombre'), 'Ana Pérez');
      await t.tap(find.text('Registrar cliente'));
      await t.pumpAndSettle();

      expect(find.byType(FormularioDeCliente), findsNothing);
      expect(find.byKey(const Key('cliente-elegido')), findsOneWidget);
      expect(find.text('Cliente 8100'), findsOneWidget, reason: 'El código lo asigna el tramo.');

      await t.ensureVisible(find.text('SINPE Móvil'));
      await t.tap(find.text('SINPE Móvil'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('monto-pago')), '30000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('emitir-cobrado')));
      await t.tap(find.byKey(const Key('emitir-cobrado')));
      await t.pumpAndSettle();

      expect(e.clientes.padron.single.nombre, 'Ana Pérez');
      expect(
        e.documentos.guardadas.single.clienteId,
        e.clientes.padron.single.id,
        reason: 'La venta sale a nombre del cliente recién registrado.',
      );
      expect(
        e.documentos.guardadas.single.lineas.single.descripcion,
        'Tenis',
        reason: 'Lo cargado sobrevive a ir al formulario y volver.',
      );
    });

    testWidgets('con un homónimo en la lista, registrar sigue a mano', (WidgetTester t) async {
      final _Escenario e = _Escenario()..conCliente('Ana Pérez', 'c-ana', 8000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);

      await t.ensureVisible(find.byKey(const Key('buscar-cliente')));
      await t.enterText(find.byKey(const Key('buscar-cliente')), 'ana pérez');
      await t.pumpAndSettle();

      expect(find.byKey(const Key('cliente-c-ana')), findsOneWidget);
      expect(find.text('Ningún cliente coincide'), findsNothing);
      expect(find.byKey(const Key('registrar-cliente')), findsOneWidget);
    });

    testWidgets('volver del formulario sin guardar no elige a nadie', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);

      await t.ensureVisible(find.byKey(const Key('registrar-cliente')));
      await t.tap(find.byKey(const Key('registrar-cliente')));
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();

      expect(find.byType(FormularioDeCliente), findsNothing);
      expect(find.byKey(const Key('cliente-elegido')), findsNothing);
      expect(find.byKey(const Key('buscar-cliente')), findsOneWidget);
      expect(e.clientes.padron, isEmpty);
    });

    testWidgets('una venta sin fiar no abre ninguna deuda, y lleva su cliente igual',
        (WidgetTester t) async {
      final _Escenario e = _Escenario()..conCliente('Ana Pérez', 'c-ana', 8000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await t.ensureVisible(find.text('SINPE Móvil'));
      await t.tap(find.text('SINPE Móvil'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('monto-pago')), '30000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('emitir-cobrado')));
      await t.tap(find.byKey(const Key('emitir-cobrado')));
      await t.pumpAndSettle();

      expect(e.cuentas.abiertas, isEmpty);
      expect(e.documentos.guardadas.single.clienteId, 'c-ana');
    });

    testWidgets('volver a editar el documento descarta el fiado', (WidgetTester t) async {
      final _Escenario e = _Escenario()..conCliente('Ana Pérez', 'c-ana', 8000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await marcarFiada(t);
      expect(apagado(t, 'emitir-cobrado'), isFalse);

      await t.ensureVisible(find.text('Volver a revisar'));
      await t.tap(find.text('Volver a revisar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();
      await _agregarLinea(t, descripcion: 'Gorra', precio: '5000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      expect(apagado(t, 'emitir-cobrado'), isTrue);
    });

    testWidgets('el interruptor entra en la franja angosta sin empujar la acción',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);

      final _Escenario e = _Escenario()..conCliente('Ana Pérez', 'c-ana', 8000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await t.ensureVisible(find.byKey(const Key('fiar-la-venta')));

      final double ancho = t.view.physicalSize.width / t.view.devicePixelRatio;
      final double alto = t.view.physicalSize.height / t.view.devicePixelRatio;

      expect(t.getRect(find.byKey(const Key('fiar-la-venta'))).right, lessThanOrEqualTo(ancho));
      expect(
        t.getCenter(find.byKey(const Key('emitir-cobrado'))).dy,
        greaterThan(alto * 0.7),
        reason: 'La acción principal va abajo, al alcance del pulgar.',
      );
    });
  });

  group('el aviso de que el cliente ya debe', () {
    Future<void> llegarAlCobro(WidgetTester t) async {
      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();
    }

    Future<void> elegirCliente(WidgetTester t, String texto, String id) async {
      await t.ensureVisible(find.byKey(const Key('buscar-cliente')));
      await t.enterText(find.byKey(const Key('buscar-cliente')), texto);
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(Key('cliente-$id')));
      await t.tap(find.byKey(Key('cliente-$id')));
      await t.pumpAndSettle();
    }

    Future<void> marcarFiada(WidgetTester t) async {
      await t.ensureVisible(find.byKey(const Key('fiar-la-venta')));
      await t.tap(find.byKey(const Key('fiar-la-venta')));
      await t.pumpAndSettle();
    }

    /// Un escenario con Ana Pérez debiendo [debe] de antes.
    _Escenario conDeuda(int debe) {
      final _Escenario e = _Escenario()..conCliente('Ana Pérez', 'c-ana', 8000);
      e.cuentas.deudaSembrada['c-ana'] = Colones.de(debe);
      return e;
    }

    testWidgets('al marcar el fiado aparece el aviso con el saldo que ya debe',
        (WidgetTester t) async {
      final _Escenario e = conDeuda(45000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');

      expect(
        find.byKey(const Key('aviso-de-deuda')),
        findsNothing,
        reason: 'Antes de marcar el fiado no hay nada que advertir: la venta se está cobrando.',
      );

      await marcarFiada(t);

      expect(find.byKey(const Key('aviso-de-deuda')), findsOneWidget);
      expect(find.textContaining('₡45 000'), findsWidgets);
    });

    testWidgets('un cliente que no debe nada no dispara ningún aviso',
        (WidgetTester t) async {
      final _Escenario e = _Escenario()..conCliente('Ana Pérez', 'c-ana', 8000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await marcarFiada(t);

      expect(
        find.byKey(const Key('aviso-de-deuda')),
        findsNothing,
        reason: 'El caso borde afirma una AUSENCIA, y una prueba de presencia no dice nada sobre '
            'ella (B-01 del `code-review` de la historia).',
      );
    });

    testWidgets('desmarcar el fiado borra el aviso', (WidgetTester t) async {
      final _Escenario e = conDeuda(45000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await marcarFiada(t);
      expect(find.byKey(const Key('aviso-de-deuda')), findsOneWidget);

      await marcarFiada(t);

      expect(
        find.byKey(const Key('aviso-de-deuda')),
        findsNothing,
        reason: 'Sin deuda que dejar no hay nada que advertir. Es la misma forma con que '
            '`alCambiarElDocumento()` descarta lo cobrado cuando el documento cambia.',
      );
    });

    testWidgets('quitar el cliente borra el aviso, aunque el fiado siga marcado',
        (WidgetTester t) async {
      final _Escenario e = conDeuda(45000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await marcarFiada(t);

      await t.ensureVisible(find.byKey(const Key('quitar-cliente')));
      await t.tap(find.byKey(const Key('quitar-cliente')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('aviso-de-deuda')), findsNothing);
      expect(find.textContaining('hay que elegir el cliente'), findsOneWidget);
    });

    testWidgets('elegir OTRO cliente vuelve a preguntar, y el saldo es el suyo',
        (WidgetTester t) async {
      final _Escenario e = conDeuda(45000)..conCliente('Bea Mora', 'c-bea', 8001);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await marcarFiada(t);
      expect(find.textContaining('₡45 000'), findsWidgets);

      await t.ensureVisible(find.byKey(const Key('quitar-cliente')));
      await t.tap(find.byKey(const Key('quitar-cliente')));
      await t.pumpAndSettle();
      await elegirCliente(t, 'bea', 'c-bea');

      expect(
        find.byKey(const Key('aviso-de-deuda')),
        findsNothing,
        reason: 'Bea no debe nada. Mostrar el saldo de Ana sobre Bea sería peor que no mostrar '
            'ninguno: es un número correcto atribuido a la persona equivocada.',
      );
    });

    testWidgets('emitir muestra la confirmación, y confirmar abre la segunda cuenta',
        (WidgetTester t) async {
      final _Escenario e = conDeuda(45000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await marcarFiada(t);
      await t.ensureVisible(find.byKey(const Key('emitir-cobrado')));
      await t.tap(find.byKey(const Key('emitir-cobrado')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('saldo-que-ya-debe')), findsOneWidget);
      expect(
        e.cuentas.abiertas,
        isEmpty,
        reason: 'Mostrar el aviso no puede haber emitido nada todavía.',
      );

      await t.tap(find.byKey(const Key('fiar-de-todos-modos')));
      await t.pumpAndSettle();

      expect(e.cuentas.abiertas, hasLength(1));
      expect(e.cuentas.abiertas.single.clienteId, 'c-ana');
      expect(e.cuentas.abiertas.single.montoOriginal, Colones.de(30000));
    });

    testWidgets('volver del aviso no emite nada y devuelve al cobro', (WidgetTester t) async {
      final _Escenario e = conDeuda(45000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await marcarFiada(t);
      await t.ensureVisible(find.byKey(const Key('emitir-cobrado')));
      await t.tap(find.byKey(const Key('emitir-cobrado')));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('volver-del-aviso')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('emitir-cobrado')), findsOneWidget);
      expect(e.documentos.guardadas, isEmpty);
      expect(e.cuentas.abiertas, isEmpty);
    });

    testWidgets('una venta cobrada entera a un cliente que debe emite sin pasar por el aviso',
        (WidgetTester t) async {
      final _Escenario e = conDeuda(45000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await t.ensureVisible(find.text('SINPE Móvil'));
      await t.tap(find.text('SINPE Móvil'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('monto-pago')), '30000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('emitir-cobrado')));
      await t.tap(find.byKey(const Key('emitir-cobrado')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('saldo-que-ya-debe')), findsNothing);
      expect(e.documentos.guardadas, hasLength(1));
      expect(e.cuentas.abiertas, isEmpty);
    });

    testWidgets('editar el documento borra el aviso, porque desmarca el fiado',
        (WidgetTester t) async {
      final _Escenario e = conDeuda(45000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await marcarFiada(t);
      expect(find.byKey(const Key('aviso-de-deuda')), findsOneWidget);

      await t.ensureVisible(find.text('Volver a revisar'));
      await t.tap(find.text('Volver a revisar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();
      await _agregarLinea(t, descripcion: 'Sudadera', precio: '23000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      expect(
        t.widget<SwitchListTile>(find.byKey(const Key('fiar-la-venta'))).value,
        isFalse,
        reason: 'El dominio desmarcó el fiado al cambiar el documento.',
      );
      expect(
        find.byKey(const Key('aviso-de-deuda')),
        findsNothing,
        reason: 'Sin fiado marcado no hay deuda nueva que advertir, así que el aviso no puede '
            'sobrevivir a la condición que lo produjo.',
      );

      await t.ensureVisible(find.text('SINPE Móvil'));
      await t.tap(find.text('SINPE Móvil'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('monto-pago')), '53000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('emitir-cobrado')));
      await t.tap(find.byKey(const Key('emitir-cobrado')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('saldo-que-ya-debe')), findsNothing);
      expect(e.documentos.guardadas, hasLength(1));
      expect(e.cuentas.abiertas, isEmpty);
    });

    testWidgets('si la consulta falla no se calla, y el paso de cobro sigue entero',
        (WidgetTester t) async {
      final _Escenario e = conDeuda(45000);
      e.cuentas.fallaAlConsultar = true;
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await marcarFiada(t);

      expect(find.textContaining('No se pudo consultar'), findsOneWidget);
      expect(
        find.byKey(const Key('fiar-la-venta')),
        findsOneWidget,
        reason: 'El paso de cobro tiene que seguir en pie: el fallo es de la consulta, no de '
            'la venta.',
      );
      expect(find.byKey(const Key('aviso-de-deuda')), findsNothing);
    });

    testWidgets('el aviso entra en la franja angosta sin empujar la acción',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);

      final _Escenario e = conDeuda(45000);
      await t.pumpWidget(e.pantalla());
      await llegarAlCobro(t);
      await elegirCliente(t, 'ana', 'c-ana');
      await marcarFiada(t);
      await t.ensureVisible(find.byKey(const Key('emitir-cobrado')));
      await t.tap(find.byKey(const Key('emitir-cobrado')));
      await t.pumpAndSettle();

      final double ancho = t.view.physicalSize.width / t.view.devicePixelRatio;
      final double alto = t.view.physicalSize.height / t.view.devicePixelRatio;

      expect(
        t.getRect(find.byKey(const Key('saldo-que-ya-debe'))).right,
        lessThanOrEqualTo(ancho),
      );
      expect(
        t.getCenter(find.byKey(const Key('fiar-de-todos-modos'))).dy,
        greaterThan(alto * 0.7),
        reason: 'La acción principal va abajo, al alcance del pulgar.',
      );
    });
  });

  group('el cobro', () {
    testWidgets('la vista previa lleva al cobro y no emite',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      expect(find.text('Total a cobrar'), findsOneWidget);
      expect(e.documentos.guardadas, isEmpty);
    });

    testWidgets('emitir queda apagado mientras los montos no igualen el total',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      expect(t.widget<FilledButton>(find.byKey(const Key('emitir-cobrado'))).onPressed, isNull);

      await t.enterText(find.byKey(const Key('monto-pago')), '30000');
      await t.enterText(find.byKey(const Key('efectivo-entregado')), '30000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();

      expect(
        t.widget<FilledButton>(find.byKey(const Key('emitir-cobrado'))).onPressed,
        isNotNull,
      );
    });

    testWidgets('el medio decide qué campos se piden', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('efectivo-entregado')), findsOneWidget);
      expect(find.byKey(const Key('referencia-pago')), findsNothing);

      await t.ensureVisible(find.text('SINPE Móvil'));
      await t.tap(find.text('SINPE Móvil'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('referencia-pago')), findsOneWidget);
      expect(find.byKey(const Key('efectivo-entregado')), findsNothing);

      await t.tap(find.text('Transferencia'));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('referencia-pago')), findsOneWidget);
    });

    testWidgets('pagando justo no aparece ningún renglón de vuelto',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      await t.enterText(find.byKey(const Key('monto-pago')), '30000');
      await t.enterText(find.byKey(const Key('efectivo-entregado')), '30000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();

      expect(find.text('Vuelto'), findsNothing);

      await t.ensureVisible(find.byKey(const Key('quitar-pago-0')));
      await t.tap(find.byKey(const Key('quitar-pago-0')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('monto-pago')), '30000');
      await t.enterText(find.byKey(const Key('efectivo-entregado')), '32000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();

      expect(find.text('Vuelto'), findsOneWidget);
      expect(find.text('₡2 000'), findsOneWidget);
    });

    testWidgets('mientras falta, dice cuánto falta', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      await t.enterText(find.byKey(const Key('monto-pago')), '20000');
      await t.enterText(find.byKey(const Key('efectivo-entregado')), '20000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();

      expect(find.text('Faltan ₡10 000'), findsOneWidget);
    });

    testWidgets('el vuelto sale contra la porción en efectivo, no contra el total',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '54000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      await t.ensureVisible(find.text('SINPE Móvil'));
      await t.tap(find.text('SINPE Móvil'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('monto-pago')), '30000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();

      await t.ensureVisible(find.text('Efectivo').last);
      await t.tap(find.text('Efectivo').last);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('monto-pago')), '24000');
      await t.enterText(find.byKey(const Key('efectivo-entregado')), '25000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();

      expect(find.text('Vuelto'), findsOneWidget);
      expect(find.text('₡1 000'), findsWidgets);
      expect(find.text('₡25 000'), findsNothing);
    });

    testWidgets('un pago que pasa del tope se explica', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      for (final (String monto, String entregado) in <(String, String)>[
        ('1000000000000', '1000000000000'),
        ('30000', '99999999999999999999'),
      ]) {
        await t.enterText(find.byKey(const Key('monto-pago')), monto);
        await t.enterText(find.byKey(const Key('efectivo-entregado')), entregado);
        await t.ensureVisible(find.byKey(const Key('agregar-pago')));
        await t.tap(find.byKey(const Key('agregar-pago')));
        await t.pumpAndSettle();

        expect(find.textContaining('Ningún importe puede pasar de'), findsOneWidget);
        expect(find.byKey(const Key('quitar-pago-0')), findsNothing);
      }
    });

    testWidgets('un pago en efectivo con menos de lo que aporta se explica',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      await t.enterText(find.byKey(const Key('monto-pago')), '30000');
      await t.enterText(find.byKey(const Key('efectivo-entregado')), '20000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();

      expect(find.textContaining('El efectivo entregado no alcanza'), findsOneWidget);
      expect(find.text('Registrado'), findsOneWidget);
    });

    testWidgets('un pago de cero se explica', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      await t.enterText(find.byKey(const Key('monto-pago')), '0');
      await t.enterText(find.byKey(const Key('efectivo-entregado')), '0');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();

      expect(find.text('Escriba cuánto se paga por este medio'), findsOneWidget);
    });

    testWidgets('el efectivo entregado en blanco se explica', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      await t.enterText(find.byKey(const Key('monto-pago')), '30000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();

      expect(find.text('Escriba cuánto efectivo entregó el cliente'), findsOneWidget);
    });

    testWidgets('un efectivo entregado negativo se explica', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      await t.enterText(find.byKey(const Key('monto-pago')), '30000');
      await t.enterText(find.byKey(const Key('efectivo-entregado')), '-5000');
      await t.ensureVisible(find.byKey(const Key('agregar-pago')));
      await t.tap(find.byKey(const Key('agregar-pago')));
      await t.pumpAndSettle();

      expect(find.text('Los importes no pueden ser negativos'), findsOneWidget);
    });

    testWidgets('se puede quitar un pago registrado', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);

      expect(find.text('Faltan ₡30 000'), findsNothing);

      await t.ensureVisible(find.byKey(const Key('quitar-pago-0')));
      await t.tap(find.byKey(const Key('quitar-pago-0')));
      await t.pumpAndSettle();

      expect(find.text('Faltan ₡30 000'), findsOneWidget);
    });

    testWidgets('volver a revisar sin editar conserva lo cobrado',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);

      await t.ensureVisible(find.text('Volver a revisar'));
      await t.tap(find.text('Volver a revisar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      expect(find.text('Faltan ₡30 000'), findsNothing);
      expect(
        t.widget<FilledButton>(find.byKey(const Key('emitir-cobrado'))).onPressed,
        isNotNull,
      );
    });

    testWidgets('editar el documento descarta lo cobrado',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);

      await t.ensureVisible(find.text('Volver a revisar'));
      await t.tap(find.text('Volver a revisar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Sudadera', precio: '23000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      expect(find.text('Faltan ₡53 000'), findsOneWidget);
    });

    testWidgets('la factura emitida guarda sus pagos y su vuelto', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect((e.documentos.guardadas.single as Factura).pagos, hasLength(1));
      expect(
        (e.documentos.guardadas.single as Factura).pagos.single.forma,
        FormaDePago.sinpe,
      );
    });

    testWidgets('el cobro entra en la franja angosta sin empujar la acción',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(_Escenario().pantalla());
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();

      final double alto = t.getSize(find.byType(MaterialApp)).height;
      expect(
        t.getCenter(find.byKey(const Key('emitir-cobrado'))).dy,
        greaterThan(alto * 0.75),
      );
    });
  });

  group('la alerta del descuento excesivo', () {
    testWidgets('un 41 % en una línea muestra la alerta y no emite',
        (WidgetTester t) async {
      final _Escenario escenario = _Escenario();
      await t.pumpWidget(escenario.pantalla());
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000',
          descuentoEnPorcentaje: 41);
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(find.text('Confirme el descuento'), findsOneWidget);
      expect(escenario.documentos.guardadas, isEmpty);
    });

    testWidgets('la alerta dice cuál, sobre qué base y de cuánto',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000',
          descuentoEnPorcentaje: 41);
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(find.textContaining('Tenis'), findsWidgets);
      expect(find.textContaining('₡12 300'), findsOneWidget);
      expect(find.textContaining('₡30 000'), findsWidgets);
    });

    testWidgets('el descuento del total dispara sin ninguna línea rebajada',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t, descuentoTotalEnPorcentaje: 60);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(find.text('Confirme el descuento'), findsOneWidget);
      expect(find.textContaining('el total de la venta'), findsOneWidget);
    });

    testWidgets('una línea y el total excesivos aparecen los dos',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla());
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000',
          descuentoEnPorcentaje: 50);
      await _revisar(t, descuentoTotalEnPorcentaje: 60);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(find.text('2 descuentos superan el 40 %'), findsOneWidget);
      expect(find.textContaining('Tenis'), findsWidgets);
      expect(find.textContaining('el total de la venta'), findsOneWidget);
    });

    testWidgets('confirmar emite con el descuento tal como se puso',
        (WidgetTester t) async {
      final _Escenario escenario = _Escenario();
      await t.pumpWidget(escenario.pantalla());
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000',
          descuentoEnPorcentaje: 41);
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();
      await t.tap(find.text('Sí, es correcto'));
      await t.pumpAndSettle();

      expect(escenario.documentos.guardadas, hasLength(1));
      expect(
        escenario.documentos.guardadas.single.lineas[0].montoDescuento,
        Colones.de(12300),
      );
    });

    testWidgets('volver a revisar no emite y no consume número',
        (WidgetTester t) async {
      final _Escenario escenario = _Escenario();
      await t.pumpWidget(escenario.pantalla());
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000',
          descuentoEnPorcentaje: 41);
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      await t.ensureVisible(find.text('Volver a revisar'));
      await t.tap(find.text('Volver a revisar'));
      await t.pumpAndSettle();

      expect(find.text('Revisar antes de emitir'), findsOneWidget);
      expect(escenario.documentos.guardadas, isEmpty);
      expect(escenario.secuencias.entregados, 0);

      expect(find.textContaining('₡17 700'), findsWidgets);
    });

    testWidgets('bajado a 40 %, emitir ya no pregunta',
        (WidgetTester t) async {
      final _Escenario escenario = _Escenario();
      await t.pumpWidget(escenario.pantalla());
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000',
          descuentoEnPorcentaje: 41);
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      await t.ensureVisible(find.text('Volver a revisar'));
      await t.tap(find.text('Volver a revisar'));
      await t.pumpAndSettle();

      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('descuento-1')));
      await t.pumpAndSettle();
      await _responderDescuento(t, enPorcentaje: 40);

      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(find.text('Confirme el descuento'), findsNothing);
      expect(escenario.documentos.guardadas, hasLength(1));
    });

    testWidgets('confirmar y después subir el descuento vuelve a preguntar',
        (WidgetTester t) async {
      final _Escenario escenario = _Escenario();
      await t.pumpWidget(escenario.pantalla());
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000',
          descuentoEnPorcentaje: 41);
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      await t.ensureVisible(find.text('Volver a revisar'));
      await t.tap(find.text('Volver a revisar'));
      await t.pumpAndSettle();

      await t.tap(find.text('Volver a editar'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('descuento-1')));
      await t.pumpAndSettle();
      await _responderDescuento(t, enPorcentaje: 90);

      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(find.text('Confirme el descuento'), findsOneWidget);
      expect(find.textContaining('₡27 000'), findsOneWidget);
      expect(escenario.documentos.guardadas, isEmpty);
    });

    testWidgets('el caso de los ₡54 000 emite sin alerta', (WidgetTester t) async {
      final _Escenario escenario = _Escenario();
      await t.pumpWidget(escenario.pantalla());
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000',
          descuentoEnPorcentaje: 10);
      await _agregarLinea(t, descripcion: 'Sudadera', precio: '23000');
      await _agregarLinea(t, descripcion: 'Arreglo de ruedo', precio: '10000');
      await _revisar(t, descuentoTotalEnPorcentaje: 10);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(find.text('Confirme el descuento'), findsNothing);
      expect(escenario.documentos.guardadas.single.total, Colones.de(54000));
    });

    testWidgets('si el documento falla desde la alerta, confirmar queda apagado',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(pdfFalla: true);
      await t.pumpWidget(e.pantalla());

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000',
          descuentoEnPorcentaje: 41);
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();
      await t.tap(find.text('Sí, es correcto'));
      await t.pumpAndSettle();

      expect(e.documentos.guardadas, hasLength(1));
      expect(find.textContaining('NO la emita de nuevo'), findsOneWidget);

      final FilledButton confirmar = t.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Sí, es correcto'),
      );
      expect(
        confirmar.onPressed,
        isNull,
        reason: 'Con la factura ya registrada, confirmar no puede seguir habilitado: '
            'tocarlo no hace nada y no lo dice.',
      );

      await t.tap(find.text('Sí, es correcto'), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(e.documentos.guardadas, hasLength(1));
      expect(e.secuencias.entregados, 1);
    });

    testWidgets('la alerta entra en la franja angosta sin empujar la acción',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(_Escenario().pantalla());
      await t.pumpAndSettle();

      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000',
          descuentoEnPorcentaje: 41);
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      final double alto = t.getSize(find.byType(MaterialApp)).height;
      expect(t.getCenter(find.text('Sí, es correcto')).dy, greaterThan(alto * 0.75));
    });
  });

  group('cotizar', () {
    Future<void> llegarALaVistaPrevia(WidgetTester t) async {
      await _agregarLinea(
        t,
        descripcion: 'Tenis',
        precio: '30000',
        modo: DocumentoAEmitir.cotizacion,
      );
      await _revisar(t);
    }

    testWidgets('ningún texto del camino habla de la factura ni de la venta',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      void nadaCruzado() {
        expect(find.textContaining('factura'), findsNothing);
        expect(find.textContaining('venta'), findsNothing);
        expect(find.textContaining('vendió'), findsNothing);
      }

      expect(find.text('Todavía no hay líneas en esta cotización'), findsOneWidget);
      expect(find.text('Qué se cotiza'), findsOneWidget);
      nadaCruzado();

      await _agregarLinea(t,
          descripcion: 'Tenis', precio: '30000', modo: DocumentoAEmitir.cotizacion);
      await t.tap(find.text('Revisar y emitir'));
      await t.pumpAndSettle();

      expect(find.text('¿Esta cotización lleva envío a domicilio?'), findsOneWidget);
      expect(find.textContaining('Total de la cotización: '), findsOneWidget);
      nadaCruzado();
      await _responderEnvio(t);

      expect(find.text('¿Le hace descuento al total de la cotización?'), findsOneWidget);
      expect(find.textContaining('Subtotal de la cotización: '), findsOneWidget);
      nadaCruzado();
    });

    testWidgets('la vista previa lleva al vencimiento y no al cobro',
        (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      await llegarALaVistaPrevia(t);

      expect(find.text('Continuar al vencimiento'), findsOneWidget);
      expect(find.text('Continuar al cobro'), findsNothing);

      await t.tap(find.text('Continuar al vencimiento'));
      await t.pumpAndSettle();

      expect(find.text('¿Hasta cuándo vale?'), findsOneWidget);

      expect(find.text('Cómo le pagan'), findsNothing);
    });

    testWidgets('propone tres días, ya escritos en el campo', (WidgetTester t) async {
      await t.pumpWidget(_Escenario().pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      await llegarALaVistaPrevia(t);
      await t.tap(find.text('Continuar al vencimiento'));
      await t.pumpAndSettle();

      final TextField campo = t.widget<TextField>(find.byKey(const Key('vencimiento')));
      expect(campo.controller!.text, contains('27/08/2026'));
    });

    testWidgets('se puede cambiar la fecha y la hora', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      await llegarALaVistaPrevia(t);
      await t.tap(find.text('Continuar al vencimiento'));
      await t.pumpAndSettle();

      await t.enterText(find.byKey(const Key('vencimiento')), '20/09/2026 17:00');
      await t.tap(find.text('Entregar la cotización'));
      await t.pumpAndSettle();

      final Cotizacion guardada = e.documentos.guardadas.single as Cotizacion;
      expect(guardada.venceEl.cuando, DateTime(2026, 9, 20, 17).toUtc());
    });

    testWidgets('una fecha que ya pasó se rechaza y se explica', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      await llegarALaVistaPrevia(t);
      await t.tap(find.text('Continuar al vencimiento'));
      await t.pumpAndSettle();

      await t.enterText(find.byKey(const Key('vencimiento')), '01/01/2020 10:00');
      await t.tap(find.text('Entregar la cotización'));
      await t.pumpAndSettle();

      expect(find.textContaining('ya pasó'), findsOneWidget);
      expect(find.text('¿Hasta cuándo vale?'), findsOneWidget);
      expect(e.documentos.guardadas, isEmpty);

      expect(e.secuencias.entregados, 0);
    });

    testWidgets('una fecha que no existe se rechaza en vez de correrse',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      await llegarALaVistaPrevia(t);
      await t.tap(find.text('Continuar al vencimiento'));
      await t.pumpAndSettle();

      await t.enterText(find.byKey(const Key('vencimiento')), '31/02/2027 10:00');
      await t.tap(find.text('Entregar la cotización'));
      await t.pumpAndSettle();

      expect(e.documentos.guardadas, isEmpty);
      expect(find.text('¿Hasta cuándo vale?'), findsOneWidget);
    });

    testWidgets('una hora que no existe también se rechaza', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      await llegarALaVistaPrevia(t);
      await t.tap(find.text('Continuar al vencimiento'));
      await t.pumpAndSettle();

      await t.enterText(find.byKey(const Key('vencimiento')), '27/08/2026 25:00');
      await t.tap(find.text('Entregar la cotización'));
      await t.pumpAndSettle();

      expect(e.documentos.guardadas, isEmpty);
    });

    testWidgets('un texto que no es una fecha también se explica', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      await llegarALaVistaPrevia(t);
      await t.tap(find.text('Continuar al vencimiento'));
      await t.pumpAndSettle();

      await t.enterText(find.byKey(const Key('vencimiento')), 'mañana');
      await t.tap(find.text('Entregar la cotización'));
      await t.pumpAndSettle();

      expect(find.textContaining('06/09/2026'), findsWidgets);
      expect(e.documentos.guardadas, isEmpty);
    });

    testWidgets('el resultado dice cotización y no factura', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      await llegarALaVistaPrevia(t);
      await t.tap(find.text('Continuar al vencimiento'));
      await t.pumpAndSettle();
      await t.tap(find.text('Entregar la cotización'));
      await t.pumpAndSettle();

      expect(find.textContaining('Cotización C-8000 entregada'), findsOneWidget);
      expect(find.textContaining('emitida'), findsNothing);
    });

    testWidgets('admite producto, servicio, envío y descuentos',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      await _agregarLinea(
        t,
        descripcion: 'Tenis',
        precio: '30000',
        descuentoEnPorcentaje: 10,
        modo: DocumentoAEmitir.cotizacion,
      );
      await _agregarLinea(
        t,
        descripcion: 'Arreglo de ruedo',
        precio: '10000',
        modo: DocumentoAEmitir.cotizacion,
      );
      await _revisar(t, envio: 3000, descuentoTotalEnPorcentaje: 10);
      await t.tap(find.text('Continuar al vencimiento'));
      await t.pumpAndSettle();
      await t.tap(find.text('Entregar la cotización'));
      await t.pumpAndSettle();

      final Cotizacion guardada = e.documentos.guardadas.single as Cotizacion;

      expect(guardada.lineas, hasLength(3));
      expect(guardada.lineas[0].montoDescuento, Colones.de(3000));

      expect(guardada.subtotal, Colones.de(40000));
      expect(guardada.total, Colones.de(36000));
    });

    testWidgets('se comparte con el número de la cotización como nombre',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      await llegarALaVistaPrevia(t);
      await t.tap(find.text('Continuar al vencimiento'));
      await t.pumpAndSettle();
      await t.tap(find.text('Entregar la cotización'));
      await t.pumpAndSettle();

      await t.tap(find.text('Compartir el documento'));
      await t.pumpAndSettle();

      expect(e.compartidor.compartidos, <String>['C-8000.pdf']);
    });

    testWidgets('un descuento excesivo muestra la alerta también al cotizar',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      await _agregarLinea(
        t,
        descripcion: 'Tenis',
        precio: '30000',
        descuentoEnPorcentaje: 41,
        modo: DocumentoAEmitir.cotizacion,
      );
      await _revisar(t);
      await t.tap(find.text('Continuar al vencimiento'));
      await t.pumpAndSettle();
      await t.tap(find.text('Entregar la cotización'));
      await t.pumpAndSettle();

      expect(find.text('Confirme el descuento'), findsOneWidget);
      expect(e.documentos.guardadas, isEmpty);
    });

    testWidgets('el vencimiento entra en la franja angosta sin empujar la acción',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(_Escenario().pantalla(modo: DocumentoAEmitir.cotizacion));
      await t.pumpAndSettle();

      await llegarALaVistaPrevia(t);
      await t.tap(find.text('Continuar al vencimiento'));
      await t.pumpAndSettle();

      final double alto = t.getSize(find.byType(MaterialApp)).height;
      expect(
        t.getCenter(find.text('Entregar la cotización')).dy,
        greaterThan(alto * 0.75),
        reason: 'La acción principal va abajo, al alcance del pulgar.',
      );
    });
  });

  group('convertir una cotización aterriza acá', () {
    Cotizacion cotizacion({Descuento descuento = const SinDescuento()}) => Cotizacion(
          id: 'c-1',
          numero: const NumeroDeDocumento(
            serie: SerieDeNumeracion.cotizaciones,
            valor: 8000,
          ),
          fechaHora: _ahora,
          clienteId: null,
          usuarioId: 'id-rafael',
          dispositivoId: 'uuid-computadora',
          lineas: <LineaDocumento>[
            LineaProducto(
              id: 'lc-1',
              orden: 1,
              descripcion: 'Tenis rojos',
              cantidad: 1,
              precioUnitario: Colones.de(30000),
              descuento: descuento,
            ),
          ],
          descuentoTotal: const SinDescuento(),
          venceEl: Vencimiento.leido(_ahora.add(const Duration(days: 3))),
          estado: EstadoDeCotizacion.vigente,
        );

    ConversionPreparada preparada({Descuento descuento = const SinDescuento()}) {
      int n = 0;
      final BorradorDeFactura borrador =
          cotizacion(descuento: descuento).convertirEnFactura(nuevoId: () => 'ln-${++n}');
      return ConversionPreparada(
        cliente: null,
        cotizacion: cotizacion(descuento: descuento),
        borrador: borrador,
        confirmacionHeredada: ConfirmacionDeDescuentos(borrador.descuentosExcesivos),
      );
    }

    testWidgets('con un pago anotado, «atrás» avisa antes de perderlo',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla(conversion: preparada()));
      await t.pumpAndSettle();
      await _cobrar(t);

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
    });

    testWidgets('abre en la vista previa, con las líneas puestas', (WidgetTester t) async {
      final _Escenario e = _Escenario();

      await t.pumpWidget(e.pantalla(conversion: preparada()));
      await t.pumpAndSettle();

      expect(find.textContaining('Tenis rojos'), findsWidgets);
      expect(find.text('Continuar al cobro'), findsOneWidget);
    });

    testWidgets('la factura emitida queda enlazada a su cotización',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();

      await t.pumpWidget(e.pantalla(conversion: preparada()));
      await t.pumpAndSettle();
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect((e.documentos.guardadas.single as Factura).cotizacionOrigenId, 'c-1');
      expect(e.documentos.marcadas, <String>['c-1']);
    });

    group('si otra ventana la convirtió primero', () {
      const String motivo = 'La cotización C-8000 ya se convirtió en venta';

      Future<_Escenario> rechazada(WidgetTester t) async {
        final _Escenario e = _Escenario();
        e.documentos.yaConvertida = const CotizacionYaConvertida(motivo);
        await t.pumpWidget(e.pantalla(conversion: preparada()));
        await t.pumpAndSettle();
        await _cobrar(t);
        await t.tap(find.text('Emitir factura'));
        await t.pumpAndSettle();
        return e;
      }

      testWidgets('dice por qué, y no invita a reintentar', (WidgetTester t) async {
        await rechazada(t);

        expect(find.textContaining(motivo), findsOneWidget);
        expect(find.textContaining('no se registró'), findsOneWidget);
        expect(find.textContaining('Intente de nuevo'), findsNothing);
      });

      testWidgets('emitir queda apagado, también al volver a revisar, y se sigue diciendo por qué',
          (WidgetTester t) async {
        final _Escenario e = await rechazada(t);

        expect(t.widget<FilledButton>(find.byKey(const Key('emitir-cobrado'))).onPressed, isNull);

        await t.ensureVisible(find.text('Volver a revisar'));
        await t.tap(find.text('Volver a revisar'));
        await t.pumpAndSettle();
        expect(
          t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Continuar al cobro')).onPressed,
          isNull,
        );
        expect(find.textContaining(motivo), findsOneWidget, reason: 'Un botón apagado sin decir por '
            'qué es la lección.');
        expect(e.secuencias.entregados, 1);
      });
    });

    testWidgets('un descuento excesivo heredado no vuelve a preguntar', (WidgetTester t) async {
      final _Escenario e = _Escenario();

      await t.pumpWidget(e.pantalla(conversion: preparada(descuento: DescuentoPorcentaje(60))));
      await t.pumpAndSettle();
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();

      expect(find.textContaining('40 %'), findsNothing);
      expect(e.documentos.guardadas, hasLength(1));
    });

    testWidgets('no vuelve a preguntar por los descuentos', (WidgetTester t) async {
      final _Escenario e = _Escenario();

      await t.pumpWidget(e.pantalla(conversion: preparada(descuento: DescuentoPorcentaje(60))));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('confirmar-descuento')), findsNothing);
      expect(find.text('Revisar y emitir'), findsNothing);
    });
  });

  group('las sugerencias de artículos', () {
    ArticuloEscrito articulo(
      String descripcion, {
      int precio = 30000,
      int dia = 1,
      ClaseDeArticulo clase = ClaseDeArticulo.producto,
    }) =>
        ArticuloEscrito(
          clase: clase,
          descripcion: descripcion,
          precioUnitario: Colones.de(precio),
          vendidoEn: DateTime.utc(2026, 8, dia),
          documentoId: 'f-$dia',
          orden: 1,
        );

    final Finder descripcion = find.widgetWithText(TextField, 'Qué se vendió');
    final Finder primera = find.byKey(const Key('sugerencia-0'));
    final Finder segunda = find.byKey(const Key('sugerencia-1'));

    String campo(WidgetTester t, String etiqueta) =>
        t.widget<TextField>(find.widgetWithText(TextField, etiqueta)).controller!.text;

    Future<void> escribir(WidgetTester t, String etiqueta, String texto) async {
      await t.enterText(find.widgetWithText(TextField, etiqueta), texto);
      await t.pumpAndSettle();
    }

    Future<void> elegir(WidgetTester t, Finder cual) async {
      await t.ensureVisible(cual);
      await t.pumpAndSettle();
      await t.tap(cual);
      await t.pumpAndSettle();
    }

    Future<_Escenario> abrir(
      WidgetTester t, {
      List<ArticuloEscrito>? vendidos,
      Sesion sesion = _rafael,
      DocumentoAEmitir modo = DocumentoAEmitir.factura,
      void Function(_Escenario e)? antes,
    }) async {
      final _Escenario e = _Escenario();
      e.articulos.ya.addAll(vendidos ?? <ArticuloEscrito>[articulo('Tenis Nike')]);
      antes?.call(e);
      await t.pumpWidget(e.pantalla(sesion: sesion, modo: modo));
      await t.pump();
      return e;
    }

    testWidgets('con tres letras salen, con su precio, y si nada coincide no hay nada',
        (WidgetTester t) async {
      await abrir(t);

      await escribir(t, 'Qué se vendió', 'ni');
      expect(primera, findsNothing);

      await escribir(t, 'Qué se vendió', 'nik');
      expect(find.descendant(of: primera, matching: find.text('Tenis Nike')), findsOneWidget);
      expect(
        find.descendant(
            of: primera, matching: find.text('Precio: ${Colones.de(30000).presentado}')),
        findsOneWidget,
      );

      await escribir(t, 'Qué se vendió', 'adidas');
      expect(primera, findsNothing);
    });

    testWidgets('elegir pone descripción y precio, pasa a la cantidad y no toca lo demás',
        (WidgetTester t) async {
      await abrir(t);
      await escribir(t, 'Cantidad', '3');
      await escribir(t, 'Precio unitario', '999');
      for (final String cual in <String>['Talla', 'Color', 'Marca', 'Detalle']) {
        await escribir(t, '$cual (opcional)', 'mi $cual');
      }
      await escribir(t, 'Qué se vendió', 'ten');
      expect(campo(t, 'Precio unitario'), '999', reason: 'Sin elegir no cambia nada.');

      await elegir(t, primera);

      expect(campo(t, 'Qué se vendió'), 'Tenis Nike');
      expect(campo(t, 'Precio unitario'), '30000');
      expect(campo(t, 'Cantidad'), '3');
      for (final String cual in <String>['Talla', 'Color', 'Marca', 'Detalle']) {
        expect(campo(t, '$cual (opcional)'), 'mi $cual');
      }
      expect(
        t.widget<TextField>(find.widgetWithText(TextField, 'Cantidad')).focusNode!.hasFocus,
        isTrue,
      );
      expect(primera, findsNothing);
    });

    testWidgets('una de servicio lo dice y cambia la clase de la línea', (WidgetTester t) async {
      await abrir(t, vendidos: <ArticuloEscrito>[
        articulo('Ruedo de falda', precio: 2000, dia: 2, clase: ClaseDeArticulo.servicio),
        articulo('Ruedo de falda', precio: 500),
      ]);

      await escribir(t, 'Qué se vendió', 'ruedo');
      expect(find.descendant(of: primera, matching: find.textContaining('Servicio')),
          findsOneWidget);
      expect(find.descendant(of: segunda, matching: find.textContaining('Servicio')),
          findsNothing);

      await elegir(t, primera);

      expect(find.text('Talla (opcional)'), findsNothing);
      expect(campo(t, 'Precio unitario'), '2000');
    });

    testWidgets('después de elegir se puede cambiar todo, y escribir vuelve a sugerir',
        (WidgetTester t) async {
      final _Escenario e = await abrir(t);
      await escribir(t, 'Qué se vendió', 'ten');
      await elegir(t, primera);

      await escribir(t, 'Qué se vendió', 'Tenis Nik');
      expect(primera, findsOneWidget);
      await escribir(t, 'Precio unitario', '25000');
      await elegir(t, find.text('Agregar a la factura'));
      await _responderDescuento(t);

      expect(find.textContaining('Tenis Nik'), findsOneWidget);
      expect(find.textContaining(Colones.de(25000).presentado), findsWidgets);
      expect(e.articulos.ya.single.precioUnitario, Colones.de(30000));
      expect(primera, findsNothing, reason: 'Al agregar se limpia el campo y la lista se va.');
    });

    testWidgets('se lee una sola vez al abrir, no con cada tecla', (WidgetTester t) async {
      final _Escenario e = await abrir(t);

      for (final String texto in <String>['t', 'te', 'ten', 'teni', 'tenis']) {
        await escribir(t, 'Qué se vendió', texto);
      }

      expect(e.articulos.lecturas, 1);
    });

    testWidgets('la siguiente factura ya trae lo recién vendido', (WidgetTester t) async {
      final _Escenario e = await abrir(t, vendidos: <ArticuloEscrito>[]);
      await escribir(t, 'Qué se vendió', 'gor');
      expect(primera, findsNothing);

      e.articulos.ya.add(articulo('Gorra'));
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(e.pantalla());
      await t.pump();
      await escribir(t, 'Qué se vendió', 'gor');

      expect(primera, findsOneWidget);
    });

    testWidgets('la colaboradora también las ve, y al cotizar', (WidgetTester t) async {
      await abrir(
        t,
        sesion: const Sesion(idUsuario: 'id-gab', nombre: 'gabriela', rol: Rol.colaboradora),
        modo: DocumentoAEmitir.cotizacion,
      );

      await escribir(t, 'Qué se cotiza', 'ten');
      await elegir(t, primera);

      expect(campo(t, 'Precio unitario'), '30000');
    });

    testWidgets('a soporte no se le ofrece nada ni se lee', (WidgetTester t) async {
      final _Escenario e = await abrir(
        t,
        sesion: const Sesion(idUsuario: 'id-sop', nombre: 'soporte', rol: Rol.soporte),
      );

      await escribir(t, 'Qué se vendió', 'ten');

      expect(primera, findsNothing);
      expect(e.articulos.lecturas, 0);
      expect(find.text('Reintentar'), findsNothing);
    });

    testWidgets('abrir no espera la lectura, y al llegar se ve lo ya escrito',
        (WidgetTester t) async {
      final Completer<void> espera = Completer<void>();
      await abrir(t, antes: (_Escenario e) => e.articulos.espera = espera);

      await escribir(t, 'Qué se vendió', 'ten');
      expect(primera, findsNothing);
      expect(find.text('Reintentar'), findsNothing);

      espera.complete();
      await t.pumpAndSettle();

      expect(primera, findsOneWidget);
    });

    for (final bool falla in <bool>[false, true]) {
      testWidgets('cerrar con la lectura en camino no toca la pantalla${falla ? ' que falla' : ''}',
          (WidgetTester t) async {
        final Completer<void> espera = Completer<void>();
        final List<String> rastro = <String>[];
        final void Function(String?, {int? wrapWidth}) antes = debugPrint;
        debugPrint = (String? m, {int? wrapWidth}) => rastro.add(m!);
        try {
          await abrir(t, antes: (_Escenario e) {
            e.articulos.espera = espera;
            e.articulos.falla = falla;
          });

          await t.pumpWidget(const SizedBox());
          espera.complete();
          await t.pumpAndSettle();
        } finally {
          debugPrint = antes;
        }

        expect(t.takeException(), isNull);

        expect(rastro.where((String m) => m.contains('FlutterError')), isEmpty);
        expect(rastro, hasLength(falla ? 1 : 0));
      });
    }

    testWidgets('si la lectura falla se avisa, se puede vender y reintentar',
        (WidgetTester t) async {
      final _Escenario e = await abrir(t, antes: (_Escenario e) => e.articulos.falla = true);
      await t.pumpAndSettle();

      expect(find.textContaining('Sugerencias sin cargar'), findsOneWidget);
      await _agregarLinea(t, descripcion: 'Tenis', precio: '20000');
      expect(find.textContaining('Tenis'), findsOneWidget);

      e.articulos.falla = false;
      await elegir(t, find.text('Reintentar'));
      await escribir(t, 'Qué se vendió', 'ten');

      expect(find.textContaining('Sugerencias sin cargar'), findsNothing);
      expect(primera, findsOneWidget);
    });

    testWidgets('el fallo deja rastro del tipo de error y nada más', (WidgetTester t) async {
      final List<String> rastro = <String>[];
      final void Function(String?, {int? wrapWidth}) antes = debugPrint;
      debugPrint = (String? m, {int? wrapWidth}) => rastro.add(m!);
      try {
        await abrir(t, antes: (_Escenario e) => e.articulos.falla = true);
        await t.pumpAndSettle();
      } finally {
        debugPrint = antes;
      }

      expect(rastro.single, contains('StateError'));
      expect(rastro.single, isNot(contains('la base no respondió')));
    });

    testWidgets('con el aviso de fallo, «siguiente» sigue yendo a la cantidad',
        (WidgetTester t) async {
      await abrir(t, antes: (_Escenario e) => e.articulos.falla = true);
      await t.pumpAndSettle();
      await t.showKeyboard(descripcion);

      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();

      final EditableText cantidad = t.widget<EditableText>(find.descendant(
        of: find.widgetWithText(TextField, 'Cantidad'),
        matching: find.byType(EditableText),
      ));
      expect(cantidad.focusNode.hasFocus, isTrue);
    });

    testWidgets('el aviso de fallo cabe en 320x568 con la letra al doble', (WidgetTester t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);

      await abrir(t, antes: (_Escenario e) => e.articulos.falla = true);
      await t.pumpAndSettle();

      expect(t.getSize(find.byType(SugerenciasDeArticulo)).height, lessThanOrEqualTo(180));
      expect(t.takeException(), isNull);
    });

    testWidgets('al seguir escribiendo, el renglón vuelve a la primera', (WidgetTester t) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await abrir(t, vendidos: <ArticuloEscrito>[
        for (int i = 1; i <= 5; i++) articulo('Bolso grande de cuero $i', dia: i),
      ]);
      await escribir(t, 'Qué se vendió', 'bolso');
      final double alPrincipio = t.getTopLeft(primera).dx;
      await t.drag(primera, const Offset(-500, 0));
      await t.pumpAndSettle();
      expect(t.getTopLeft(primera).dx, lessThan(alPrincipio));

      await escribir(t, 'Qué se vendió', 'bolso g');

      expect(t.getTopLeft(primera).dx, alPrincipio);
    });

    testWidgets('lo demás de la pantalla no vuelve a buscar', (WidgetTester t) async {
      await abrir(t);
      await escribir(t, 'Qué se vendió', 'ten');
      List<ArticuloEscrito> mostradas() =>
          t.widget<SugerenciasDeArticulo>(find.byType(SugerenciasDeArticulo)).articulos;
      final List<ArticuloEscrito> antes = mostradas();

      await elegir(t, find.text('Servicio'));

      expect(mostradas(), same(antes));
    });

    testWidgets('dos que solo difieren al final se distinguen', (WidgetTester t) async {
      await abrir(t, vendidos: <ArticuloEscrito>[
        articulo('Camiseta algodón azul M', dia: 2),
        articulo('Camiseta algodón azul L'),
      ]);
      await escribir(t, 'Qué se vendió', 'camiseta');

      final RenderParagraph texto = t.renderObject<RenderParagraph>(
          find.descendant(of: primera, matching: find.text('Camiseta algodón azul M')));

      expect(texto.didExceedMaxLines, isFalse);
    });

    testWidgets('abrir no espera a que se arme el buscador de 15 000',
        (WidgetTester t) async {
      final Completer<void> armado = Completer<void>();
      final _Escenario e = await abrir(
        t,
        vendidos: <ArticuloEscrito>[
          for (int i = 0; i < 15000; i++) articulo('Artículo número $i'),
        ],
        antes: (_Escenario e) => e.aparte.espera = armado,
      );
      expect(e.aparte.trabajos, 1);

      await _agregarLinea(t, descripcion: 'Gorra', precio: '5000');
      expect(find.textContaining('Gorra'), findsOneWidget);
      await escribir(t, 'Qué se vendió', 'número 14999');
      expect(primera, findsNothing);

      armado.complete();
      await t.pumpAndSettle();

      expect(primera, findsOneWidget);
    });

    testWidgets('al elegir, la cantidad queda seleccionada para teclear encima',
        (WidgetTester t) async {
      await abrir(t);
      await escribir(t, 'Qué se vendió', 'ten');

      await elegir(t, primera);

      expect(
        t.widget<TextField>(find.widgetWithText(TextField, 'Cantidad')).controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 1),
      );
    });

    testWidgets('el «siguiente» del teclado sigue yendo a la cantidad', (WidgetTester t) async {
      await abrir(t);
      await t.showKeyboard(descripcion);
      await escribir(t, 'Qué se vendió', 'ten');

      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();

      final EditableText cantidad = t.widget<EditableText>(find.descendant(
        of: find.widgetWithText(TextField, 'Cantidad'),
        matching: find.byType(EditableText),
      ));
      expect(cantidad.focusNode.hasFocus, isTrue);
    });

    for (final (String nombre, Size tamano, bool enFila) caso in <(String, Size, bool)>[
      ('en el teléfono van en un renglón que se desliza', const Size(360, 800), true),
      ('en pantalla ancha van una al lado de la otra', const Size(1400, 900), false),
    ]) {
      testWidgets(caso.$1, (WidgetTester t) async {
        t.view.physicalSize = caso.$2;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await abrir(t, vendidos: <ArticuloEscrito>[
          for (int i = 1; i <= 5; i++) articulo('Bolso grande de cuero $i', dia: i),
        ]);

        await escribir(t, 'Qué se vendió', 'bolso');

        expect(t.takeException(), isNull);
        final double primeraFila = t.getTopLeft(primera).dy;
        expect(t.getTopLeft(segunda).dy, primeraFila);
        final Finder deslizador = find.ancestor(
          of: primera,
          matching: find.byWidgetPredicate((Widget w) =>
              w is SingleChildScrollView && w.scrollDirection == Axis.horizontal),
        );
        expect(deslizador, caso.$3 ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('en 320x568, con la letra al doble y el teclado, se llega al precio y al botón',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      t.view.viewInsets = const FakeViewPadding(bottom: 250);
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await abrir(t, vendidos: <ArticuloEscrito>[
        for (int i = 1; i <= 5; i++)
          articulo('Pantalón de mezclilla corte recto número $i',
              precio: 999999999, dia: i, clase: ClaseDeArticulo.servicio),
      ]);

      await escribir(t, 'Qué se vendió', 'mezclilla');
      expect(t.takeException(), isNull);
      for (final Finder donde in <Finder>[
        primera,
        find.widgetWithText(TextField, 'Precio unitario'),
        find.text('Agregar a la factura'),
      ]) {
        await t.ensureVisible(donde);
        await t.pumpAndSettle();
        expect(donde.hitTestable(), findsOneWidget);
      }
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('en un teléfono angosto, el rechazo al emitir se ve sin desplazarse',
      (WidgetTester t) async {
    final Completer<void> compuerta = Completer<void>();
    final _Escenario e = _Escenario(compuerta: compuerta);
    await t.pumpWidget(e.pantalla());
    await _agregarLinea(t, descripcion: 'Tenis', precio: '20000');
    await _revisar(t);
    await _cobrar(t);
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('emitir-cobrado')));
    compuerta.completeError(StateError('la base no respondió'));
    await t.pumpAndSettle();

    final Finder rechazo = find.textContaining('No se pudo emitir');
    expect(rechazo.hitTestable(), findsOneWidget);
    final Finder marco = find.ancestor(of: rechazo, matching: find.byType(Scrollable));
    if (marco.evaluate().isNotEmpty) {
      expect(t.getRect(rechazo).bottom, lessThanOrEqualTo(t.getRect(marco.first).bottom));
    }
  });

  group('un toque doble abre una sola vez', () {
    testWidgets('registrar un cliente desde el cobro', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla());
      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await t.tap(find.text('Continuar al cobro'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(const Key('registrar-cliente')));
      await t.pumpAndSettle();
      final VoidCallback tocar = t.widget<ButtonStyleButton>(find.byKey(const Key('registrar-cliente'))).onPressed!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(find.byType(FormularioDeCliente, skipOffstage: false), findsOneWidget);
    });
    testWidgets('compartir lo emitido abre una vez', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla());
      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000');
      await _revisar(t);
      await _cobrar(t);
      await t.tap(find.text('Emitir factura'));
      await t.pumpAndSettle();
      final VoidCallback tocar = t.widget<ButtonStyleButton>(find.ancestor(
          of: find.text('Compartir el documento'), matching: find.bySubtype<ButtonStyleButton>())).onPressed!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(e.compartidor.compartidos, hasLength(1));
    });
  });

  group('guardar el PDF', () {
    Future<_Escenario> emitida(WidgetTester t,
        {DocumentoAEmitir modo = DocumentoAEmitir.factura}) async {
      final _Escenario e = _Escenario();
      await t.pumpWidget(e.pantalla(modo: modo));
      await _agregarLinea(t, descripcion: 'Tenis', precio: '30000', modo: modo);
      await _revisar(t);
      if (modo == DocumentoAEmitir.factura) {
        await _cobrar(t);
        await t.tap(find.text('Emitir factura'));
      } else {
        await t.tap(find.text('Continuar al vencimiento'));
        await t.pumpAndSettle();
        await t.tap(find.text('Entregar la cotización'));
      }
      await t.pumpAndSettle();
      return e;
    }

    Future<void> guardar(WidgetTester t) async {
      expect(find.text('Guardar el PDF'), findsOneWidget);
      await t.ensureVisible(find.text('Guardar el PDF'));
      await t.tap(find.text('Guardar el PDF'));
      await t.pumpAndSettle();
    }

    ButtonStyleButton boton(WidgetTester t, String texto) => t.widget<ButtonStyleButton>(
        find.ancestor(of: find.text(texto), matching: find.bySubtype<ButtonStyleButton>()));

    testWidgets('guarda el papel emitido con su número, y lo dice',
        (WidgetTester t) async {
      final _Escenario e = await emitida(t);
      await guardar(t);

      expect(e.guardador.nombre, 'F-8000.pdf');
      expect(e.guardador.bytes, <int>[37, 80, 68, 70]);
      expect(find.text('El PDF quedó guardado.'), findsOneWidget);
    });

    testWidgets('la cotización entregada también se guarda', (WidgetTester t) async {
      final _Escenario e = await emitida(t, modo: DocumentoAEmitir.cotizacion);
      await guardar(t);

      expect(e.guardador.nombre, 'C-8000.pdf');
      expect(find.text('El PDF quedó guardado.'), findsOneWidget);
    });

    testWidgets('cancelar no dice nada y deja volver a intentarlo', (WidgetTester t) async {
      final _Escenario e = await emitida(t);
      e.guardador.resultado = ResultadoDeGuardado.cancelado;
      await guardar(t);

      expect(e.guardador.nombre, 'F-8000.pdf');
      expect(find.byType(SnackBar), findsNothing);
      expect(boton(t, 'Guardar el PDF').onPressed, isNotNull);
    });

    testWidgets('si no se pudo escribir, la factura sigue guardada', (WidgetTester t) async {
      final _Escenario e = await emitida(t);
      e.guardador.fallo = StateError('sin espacio');
      await guardar(t);

      expect(
        find.text('No se pudo guardar el PDF. La factura sigue guardada en la aplicación; el '
            'archivo puede haber quedado incompleto. Si estaba abierto, ciérrelo e intente '
            'de nuevo.'),
        findsOneWidget,
      );
      expect(boton(t, 'Guardar el PDF').onPressed, isNotNull);
    });

    testWidgets('guardar borra el aviso de un fallo anterior', (WidgetTester t) async {
      final _Escenario e = await emitida(t);
      e.compartidor.falla = true;
      await t.tap(find.text('Compartir el documento'));
      await t.pumpAndSettle();
      expect(find.text('No se pudo compartir el documento.'), findsOneWidget);
      await guardar(t);

      expect(find.text('No se pudo compartir el documento.'), findsNothing);
      expect(find.text('El PDF quedó guardado.'), findsOneWidget);
    });

    testWidgets('el fallo deja rastro con su tipo, y nada más', (WidgetTester t) async {
      final _Escenario e = await emitida(t);
      e.guardador.fallo = StateError('C:/Usuarios/alguien/F-8000.pdf');
      final List<String?> rastros = <String?>[];
      final DebugPrintCallback antes = debugPrint;
      debugPrint = (String? linea, {int? wrapWidth}) => rastros.add(linea);
      try {
        await guardar(t);
      } finally {
        debugPrint = antes;
      }

      expect(rastros, <String>['No se pudo guardar el PDF: StateError']);
    });

    testWidgets('en la computadora, si el visor no abre, no habla de compartir',
        (WidgetTester t) async {
      final _Escenario e = await emitida(t);
      e.compartidor.falla = true;
      await t.tap(find.text('Ver el documento'));
      await t.pumpAndSettle();

      expect(find.text('No se pudo abrir el documento.'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('en una cotización el aviso la nombra', (WidgetTester t) async {
      final _Escenario e = await emitida(t, modo: DocumentoAEmitir.cotizacion);
      e.guardador.fallo = StateError('sin espacio');
      await guardar(t);

      expect(find.textContaining('La cotización sigue guardada'), findsOneWidget);
    });

    testWidgets('dos toques abren un solo diálogo, y mientras tanto no se sale',
        (WidgetTester t) async {
      final _Escenario e = await emitida(t);
      final Completer<void> dialogo = Completer<void>();
      e.guardador.antesDeGuardar = () => dialogo.future;
      expect(find.text('Guardar el PDF'), findsOneWidget);
      final VoidCallback tocar = boton(t, 'Guardar el PDF').onPressed!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(e.guardador.pasos, <String>['guardar']);
      expect(boton(t, 'Guardar el PDF').onPressed, isNull);
      expect(boton(t, 'Compartir el documento').onPressed, isNull);
      expect(boton(t, 'Terminar').onPressed, isNull);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Se está guardando: espere a que termine.'), findsOneWidget);

      dialogo.complete();
      await t.pumpAndSettle();
      expect(boton(t, 'Terminar').onPressed, isNotNull);
    });

    testWidgets('en la computadora el otro botón dice «Ver el documento»',
        (WidgetTester t) async {
      await emitida(t);

      expect(find.text('Ver el documento'), findsOneWidget);
      expect(find.text('Compartir el documento'), findsNothing);
      expect(find.text('Guardar el PDF'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('con la letra al doble y 320 px, los dos botones se tocan',
        (WidgetTester t) async {
      await letrasDeVerdad(t);
      final _Escenario e = await emitida(t);
      ventanaChica(t);
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
      await guardar(t);
      expect(e.guardador.nombre, 'F-8000.pdf');

      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Compartir el documento'));
      await t.tap(find.text('Compartir el documento'));
      await t.pumpAndSettle();
      expect(e.compartidor.compartidos, <String>['F-8000.pdf']);
      expect(t.takeException(), isNull);
    });
  });
}

/// El doble de las cuentas por cobrar.
class _CuentasEnMemoria implements RepositorioCuentasPorCobrar {
  @override
  Future<List<Abono>> abonosDe(String documentoId) async =>
      const <Abono>[];

  @override
  Future<List<CuentaDeLaDeuda>> deudaDe(String clienteId) =>
      throw UnimplementedError('este doble no detalla la deuda de un cliente');

  @override
  Future<List<DeudaDeCliente>> quienesDeben() =>
      throw UnimplementedError('este doble no lista deudores');

  @override
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId) =>
      throw UnimplementedError('este doble no busca cuentas por factura');

  @override
  Future<void> registrarAbono(Abono abono, CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no registra abonos');
  final List<CuentaPorCobrar> abiertas = <CuentaPorCobrar>[];

  /// Lo que cada cliente ya debía antes de esta corrida, por identificador.
  final Map<String, Colones> deudaSembrada = <String, Colones>{};

  /// Hace fallar la consulta del saldo, para el camino que el informe de cobertura destapó.
  bool fallaAlConsultar = false;

  @override
  Future<void> anular(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('emitir no anula cuentas');

  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async {
    abiertas.add(cuenta);
  }

  @override
  Future<Colones> saldoDe(String clienteId) async {
    if (fallaAlConsultar) {
      throw StateError('la base no respondió');
    }
    return abiertas.where((CuentaPorCobrar c) => c.clienteId == clienteId).fold<Colones>(
          deudaSembrada[clienteId] ?? Colones.cero,
          (Colones suma, CuentaPorCobrar c) => suma + c.saldo,
        );
  }
}

/// El padrón de clientes que la pantalla busca.
class _Clientes implements RepositorioClientes {
  final List<Cliente> padron = <Cliente>[];
  int busquedas = 0;

  @override
  Future<List<Cliente>> buscar(String texto) async {
    busquedas++;
    final String buscado = texto.trim().toLowerCase();
    if (buscado.isEmpty) {
      return const <Cliente>[];
    }
    return padron
        .where((Cliente c) =>
            c.nombre.toLowerCase().contains(buscado) ||
            c.codigo.valor.toString().contains(buscado))
        .toList();
  }

  @override
  Future<Cliente?> porId(String id) async =>
      padron.where((Cliente c) => c.id == id).firstOrNull;

  @override
  Future<void> guardar(Cliente cliente, UnidadDeTrabajo uow) async => padron.add(cliente);

  @override
  Future<void> actualizarDatos(Cliente cliente,
          {required Cliente leido, required UnidadDeTrabajo uow}) async =>
      throw UnimplementedError('este doble no edita clientes');
}
