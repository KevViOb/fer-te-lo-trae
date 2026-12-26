import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/adaptadores/entrada/tarjeta_de_fila.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_cotizaciones.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_cotizaciones.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/convertir_cotizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/compartidor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/dobles_de_respaldos.dart' show GuardadorFalso;
import 'aplicacion_armada.dart' show letrasDeVerdad, ventanaChica;
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';

/// El jueves 13 de agosto de 2026 a las 15:00, en hora local.
final DateTime _ahora = DateTime(2026, 8, 13, 15);

const Sesion _rafael =
    Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _soporte =
    Sesion(idUsuario: 'id-soporte', nombre: 'soporte', rol: Rol.soporte);

ResumenDeCotizacion _fila({
  int numero = 8000,
  String? cliente,
  DateTime? vence,
  int total = 30000,
}) =>
    ResumenDeCotizacion(
      id: 'c-$numero',
      numero: NumeroDeDocumento(
        serie: SerieDeNumeracion.cotizaciones,
        valor: numero,
      ),
      fechaHora: _ahora,
      cliente: cliente,
      venceEl: Vencimiento.leido(vence ?? _ahora.add(const Duration(days: 3))),
      total: Colones.de(total),
    );

Cotizacion _cotizacionVencida() => _copia(
      _cotizacion(),
      venceEl: Vencimiento.leido(_ahora.subtract(const Duration(days: 1))),
    );

Cotizacion _cotizacionConvertida() =>
    _copia(_cotizacion(), estado: EstadoDeCotizacion.convertida);

Cotizacion _copia(
  Cotizacion c, {
  Vencimiento? venceEl,
  EstadoDeCotizacion? estado,
  String? clienteId,
}) =>
    Cotizacion(
      id: c.id,
      numero: c.numero,
      fechaHora: c.fechaHora,
      clienteId: clienteId ?? c.clienteId,
      usuarioId: c.usuarioId,
      dispositivoId: c.dispositivoId,
      lineas: c.lineas,
      descuentoTotal: c.descuentoTotal,
      venceEl: venceEl ?? c.venceEl,
      estado: estado ?? c.estado,
    );

Factura _facturaDeOrigen([int numero = 8123]) => Factura(
      id: 'f-$numero',
      numero: NumeroDeDocumento(
        serie: SerieDeNumeracion.facturas,
        valor: numero,
      ),
      fechaHora: _ahora,
      diaContable: DiaContable.delCalendario(_ahora),
      clienteId: null,
      usuarioId: 'id-rafael',
      dispositivoId: 'd-1',
      lineas: <LineaDocumento>[
        LineaProducto(
          id: 'lf-1',
          orden: 1,
          descripcion: 'Tenis rojos',
          cantidad: 1,
          precioUnitario: Colones.de(30000),
          descuento: const SinDescuento(),
        ),
      ],
      descuentoTotal: const SinDescuento(),
      estado: EstadoDeFactura.pagada,
      pagos: const <Pago>[],
      cotizacionOrigenId: 'c-8000',
    );

Cotizacion _cotizacion() => Cotizacion(
      id: 'c-8000',
      numero: const NumeroDeDocumento(
        serie: SerieDeNumeracion.cotizaciones,
        valor: 8000,
      ),
      fechaHora: _ahora,
      clienteId: null,
      usuarioId: 'id-rafael',
      dispositivoId: 'd-1',
      lineas: <LineaDocumento>[
        LineaProducto(
          id: 'l-1',
          orden: 1,
          descripcion: 'Tenis rojos',
          cantidad: 1,
          precioUnitario: Colones.de(30000),
          descuento: const SinDescuento(),
        ),
      ],
      descuentoTotal: const SinDescuento(),
      venceEl: Vencimiento.leido(_ahora.add(const Duration(days: 3))),
      estado: EstadoDeCotizacion.vigente,
    );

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
  _Documentos(this.filas, {this.falla = false});

  final List<ResumenDeCotizacion> filas;
  final bool falla;

  Periodo? pedido;
  Cotizacion? detalle = _cotizacion();
  bool fallaElDetalle = false;

  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) async {
    pedido = periodo;
    if (falla) {
      throw StateError('la base no respondió');
    }
    return filas;
  }

  /// Cuántas veces se leyó la cotización.
  int lecturas = 0;

  /// Si la fila desaparece justo antes de convertir.
  bool desapareceAlConvertir = false;

  @override
  Future<Cotizacion?> cotizacionPorId(String id) async {
    lecturas++;
    if (fallaElDetalle) {
      throw StateError('la base no respondió');
    }
    if (desapareceAlConvertir && lecturas > 1) {
      return null;
    }
    return detalle;
  }

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) =>
      throw UnimplementedError('este doble no lista facturas');

  @override
  Future<Factura?> porId(String id) =>
      throw UnimplementedError('este doble no lee facturas');

  @override
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no guarda');

  /// La factura que ya la generó, si alguien la convirtió.
  List<Factura> facturasDeOrigen = <Factura>[];

  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) async => facturasDeOrigen;

  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) =>
      throw UnimplementedError('este doble no cuenta conversiones');

  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca cotizaciones convertidas');
}

/// Los clientes de este equipo, para que el papel resuelva el suyo.
class _Clientes implements RepositorioClientes {
  _Clientes([Iterable<Cliente> conocidos = const <Cliente>[]])
      : _porId = <String, Cliente>{
          for (final Cliente cliente in conocidos) cliente.id: cliente,
        };

  final Map<String, Cliente> _porId;

  @override
  Future<Cliente?> porId(String id) async => _porId[id];

  @override
  Future<void> guardar(Cliente cliente, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no da de alta clientes');

  @override
  Future<void> actualizarDatos(Cliente cliente,
          {required Cliente leido, required UnidadDeTrabajo uow}) =>
      throw UnimplementedError('este doble no edita clientes');

  @override
  Future<List<Cliente>> buscar(String texto) =>
      throw UnimplementedError('este doble no busca clientes');
}

class _PdfFalso implements GeneradorPDF {
  _PdfFalso({this.falla = false});

  final bool falla;
  int veces = 0;

  @override
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) async {
    veces++;
    if (falla) {
      throw StateError('la tipografía no cargó');
    }
    return Uint8List.fromList(<int>[37, 80, 68, 70]);
  }
}

class _CompartidorFalso implements CompartidorDeArchivo {
  String? nombre;
  bool falla = false;

  @override
  Future<bool> compartirPdf(Uint8List bytes, String nombreArchivo) async {
    if (falla) {
      throw StateError('no hay con qué abrirlo');
    }
    nombre = nombreArchivo;
    return true;
  }
}

class _CompartidorLento implements CompartidorDeArchivo {
  final Completer<bool> termina = Completer<bool>();

  @override
  Future<bool> compartirPdf(Uint8List bytes, String nombreArchivo) => termina.future;
}

Widget _pantalla({
  Sesion sesion = _rafael,
  required _Documentos documentos,
  GeneradorPDF? pdf,
  CompartidorDeArchivo? compartidor,
  GuardadorFalso? guardador,
  DateTime? ahora,
  void Function(ConversionPreparada)? alConvertir,
}) =>
    MaterialApp(
      home: PantallaDeCotizaciones(
        sesion: sesion,
        controlDeAcceso: ControlDeAcceso(
          repositorioUsuarios: RepositorioUsuariosEnMemoria(),
          segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
          bitacora: BitacoraEnMemoria(),
          reloj: RelojFijo(ahora ?? _ahora),
          identificadores: GeneradorEnSecuencia(),
          autenticacion: Autenticacion(DerivadorFalso()),
        ),
        consultar: ConsultarCotizaciones(
          repositorio: documentos,
          pdf: pdf ?? _PdfFalso(),
          clientes: _Clientes(),
          compartidor: compartidor ?? _CompartidorFalso(),
          guardador: guardador ?? GuardadorFalso(<String>[]),
        ),
        convertir: ConvertirCotizacion(
          documentos: documentos,
          clientes: _Clientes(),
          reloj: RelojFijo(ahora ?? _ahora),
          identificadores: GeneradorEnSecuencia(),
        ),
        alConvertir: (ConversionPreparada preparada) async =>
            alConvertir?.call(preparada),
        reloj: RelojFijo(ahora ?? _ahora),
      ),
    );

void main() {
  group('el listado', () {
    testWidgets('la primera consulta sale sola, con hoy', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()]);

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      expect(documentos.pedido?.desde.texto, '2026-08-13');
      expect(find.text('C-8000'), findsOneWidget);
      expect(find.byType(TarjetaDeFila), findsOneWidget);
    });

    testWidgets('la fila muestra el número, el cliente y el total', (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(
          documentos: _Documentos(<ResumenDeCotizacion>[
            _fila(cliente: 'Ana Pérez', total: 54000),
          ]),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('C-8000'), findsOneWidget);
      expect(find.textContaining('Ana Pérez'), findsOneWidget);
      expect(find.text('₡54 000'), findsOneWidget);
    });

    testWidgets('sin cliente lo dice, en vez de dejar el renglón a medias',
        (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(documentos: _Documentos(<ResumenDeCotizacion>[_fila()])),
      );
      await t.pumpAndSettle();

      expect(find.textContaining('Sin cliente'), findsOneWidget);
    });

    testWidgets('la fila no habla de día contable', (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(documentos: _Documentos(<ResumenDeCotizacion>[_fila()])),
      );
      await t.pumpAndSettle();

      expect(find.textContaining('día contable'), findsNothing);
    });
  });

  group('las vencidas se ven marcadas', () {
    testWidgets('una cotización vencida lo dice', (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(
          documentos: _Documentos(<ResumenDeCotizacion>[
            _fila(vence: DateTime(2026, 8, 10, 15)),
          ]),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('Vencida'), findsOneWidget);
      expect(find.textContaining('Venció el'), findsOneWidget);
    });

    testWidgets('una vigente no lleva la marca y dice hasta cuándo vale',
        (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(
          documentos: _Documentos(<ResumenDeCotizacion>[
            _fila(vence: DateTime(2026, 8, 16, 15)),
          ]),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('Vencida'), findsNothing);
      expect(find.textContaining('Vale hasta el'), findsOneWidget);
    });

    testWidgets('en el instante exacto del vencimiento todavía vale', (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(
          documentos: _Documentos(<ResumenDeCotizacion>[_fila(vence: _ahora)]),
          ahora: _ahora,
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('Vencida'), findsNothing);
    });

    testWidgets('un milisegundo después, ya venció', (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(
          documentos: _Documentos(<ResumenDeCotizacion>[
            _fila(vence: _ahora.subtract(const Duration(milliseconds: 1))),
          ]),
          ahora: _ahora,
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('Vencida'), findsOneWidget);
    });
  });

  group('el período vacío y los fallos', () {
    testWidgets('el mensaje nombra el período consultado', (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(documentos: _Documentos(<ResumenDeCotizacion>[])),
      );
      await t.pumpAndSettle();

      expect(find.textContaining('No se entregaron cotizaciones'), findsOneWidget);
      expect(find.textContaining('13/08/2026'), findsOneWidget);
    });

    testWidgets('si la consulta falla, se explica en vez de quedar en blanco',
        (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(documentos: _Documentos(<ResumenDeCotizacion>[], falla: true)),
      );
      await t.pumpAndSettle();

      expect(find.textContaining('No se pudieron consultar'), findsOneWidget);
    });

    testWidgets('a soporte se le explica por qué no ve nada', (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(
          sesion: _soporte,
          documentos: _Documentos(<ResumenDeCotizacion>[_fila()]),
        ),
      );
      await t.pumpAndSettle();

      expect(find.text('C-8000'), findsNothing);
      expect(find.byType(Center), findsWidgets);
    });
  });

  group('el detalle', () {
    testWidgets('tocar una fila abre la cotización con sus líneas', (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(documentos: _Documentos(<ResumenDeCotizacion>[_fila()])),
      );
      await t.pumpAndSettle();

      await t.tap(find.text('C-8000'));
      await t.pumpAndSettle();

      expect(find.textContaining('Tenis rojos'), findsOneWidget);
      expect(find.textContaining('Entregada el'), findsOneWidget);
    });

    testWidgets('los montos se leen y el total es el más grande', (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(documentos: _Documentos(<ResumenDeCotizacion>[_fila()])),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('C-8000'));
      await t.pumpAndSettle();

      double letra(Finder f) => t
          .widget<RichText>(find.descendant(of: f, matching: find.byType(RichText)))
          .text
          .style!
          .fontSize!;
      final double linea = letra(find
          .descendant(of: find.byType(ListTile), matching: find.textContaining('₡'))
          .first);
      expect(linea, greaterThanOrEqualTo(16));
      expect(letra(find.textContaining('Total ₡')), greaterThan(linea + 4));
    });

    testWidgets('si el detalle falla, se explica', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()])
        ..fallaElDetalle = true;

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('C-8000'));
      await t.pumpAndSettle();

      expect(find.textContaining('No se pudo abrir la cotización'), findsOneWidget);
    });

    testWidgets('el error del detalle no borra el listado', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()])
        ..fallaElDetalle = true;

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('C-8000'));
      await t.pumpAndSettle();

      expect(find.textContaining('No se pudo abrir la cotización'), findsOneWidget);
      expect(find.text('C-8000'), findsOneWidget);
    });

    testWidgets('si ya no está, lo dice en vez de abrir una pantalla vacía',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()])
        ..detalle = null;

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.text('C-8000'));
      await t.pumpAndSettle();

      expect(find.textContaining('ya no está disponible'), findsOneWidget);
    });

    testWidgets('compartir produce el papel de lo guardado y usa el número',
        (WidgetTester t) async {
      final _PdfFalso pdf = _PdfFalso();
      final _CompartidorFalso compartidor = _CompartidorFalso();

      await t.pumpWidget(
        _pantalla(
          documentos: _Documentos(<ResumenDeCotizacion>[_fila()]),
          pdf: pdf,
          compartidor: compartidor,
        ),
      );
      await t.pumpAndSettle();

      await t.tap(find.text('C-8000'));
      await t.pumpAndSettle();
      await t.tap(find.text('Compartir el documento'));
      await t.pumpAndSettle();

      expect(pdf.veces, 1);
      expect(compartidor.nombre, 'C-8000.pdf');
    });

    testWidgets('si el papel falla, no se dice que la cotización no exista',
        (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(
          documentos: _Documentos(<ResumenDeCotizacion>[_fila()]),
          pdf: _PdfFalso(falla: true),
        ),
      );
      await t.pumpAndSettle();

      await t.tap(find.text('C-8000'));
      await t.pumpAndSettle();
      await t.tap(find.text('Compartir el documento'));
      await t.pumpAndSettle();

      expect(find.textContaining('No se pudo producir el documento'), findsOneWidget);
      expect(find.textContaining('no existe'), findsNothing);
    });
  });

  testWidgets('mientras se comparte, el botón de inicio no saca la cotización',
      (WidgetTester t) async {
    final _CompartidorLento compartidor = _CompartidorLento();
    await t.pumpWidget(_pantalla(
        documentos: _Documentos(<ResumenDeCotizacion>[_fila()]), compartidor: compartidor));
    await t.pumpAndSettle();
    await t.tap(find.text('C-8000'));
    await t.pumpAndSettle();
    await t.tap(find.text('Compartir el documento'));
    await t.pump();

    await t.tap(find.byTooltip('Ir al inicio'));
    await t.pump(const Duration(seconds: 1));

    expect(find.text('Espere a que termine lo que está haciendo.'), findsOneWidget);
    expect(find.textContaining('Entregada el'), findsOneWidget);
    compartidor.termina.complete(true);
    await t.pumpAndSettle();
  });

  group('el filtro', () {
    testWidgets('en franja angosta el botón del filtro va abajo', (WidgetTester t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await t.pumpWidget(
        _pantalla(documentos: _Documentos(<ResumenDeCotizacion>[_fila()])),
      );
      await t.pumpAndSettle();

      final double alto = t.getSize(find.byType(MaterialApp)).height;
      expect(
        t.getCenter(find.widgetWithText(FloatingActionButton, 'Filtro')).dy,
        greaterThan(alto * 0.75),
        reason: 'Es la acción principal de esta pantalla y va al alcance del pulgar.',
      );
    });

    testWidgets('se despliega desde el botón y no ocupa la pantalla',
        (WidgetTester t) async {
      await t.pumpWidget(
        _pantalla(documentos: _Documentos(<ResumenDeCotizacion>[_fila()])),
      );
      await t.pumpAndSettle();

      expect(find.text('Buscar'), findsNothing);

      await t.tap(find.widgetWithText(TextButton, 'Filtro'));
      await t.pumpAndSettle();

      expect(find.text('Buscar'), findsOneWidget);
      expect(find.text('Semana'), findsOneWidget);
    });

    testWidgets('cambiar la granularidad y buscar pide el período nuevo',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()]);

      await t.pumpWidget(_pantalla(documentos: documentos));
      await t.pumpAndSettle();

      await t.tap(find.widgetWithText(TextButton, 'Filtro'));
      await t.pumpAndSettle();
      await t.tap(find.text('Mes'));
      await t.pumpAndSettle();
      await t.tap(find.text('Buscar'));
      await t.pumpAndSettle();

      expect(documentos.pedido?.granularidad, Granularidad.mes);
      expect(documentos.pedido?.desde.texto, '2026-08-01');
      expect(documentos.pedido?.hasta.texto, '2026-08-31');
    });
  });

  group('convertirla en venta', () {
    /// Lo que la pantalla le entrega al menú cuando la conversión queda lista.
    ConversionPreparada? entregada;

    setUp(() => entregada = null);

    Future<void> abrirDetalle(WidgetTester t, _Documentos documentos) async {
      await t.pumpWidget(
        _pantalla(
          documentos: documentos,
          alConvertir: (ConversionPreparada p) => entregada = p,
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('C-8000'));
      await t.pumpAndSettle();
    }

    testWidgets('R2 · una cotización vigente ofrece convertirse, y entrega la venta armada',
        (WidgetTester t) async {
      await abrirDetalle(t, _Documentos(<ResumenDeCotizacion>[_fila()]));

      await t.tap(find.text('Convertir en venta'));
      await t.pumpAndSettle();

      expect(entregada, isNotNull);
      expect(entregada!.borrador.lineas.single.descripcion, 'Tenis rojos');
      expect(entregada!.borrador.total, Colones.de(30000));
      expect(entregada!.cotizacion.id, 'c-8000');
    });

    testWidgets('R3 · una vencida advierte y no convierte todavía', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()])
        ..detalle = _cotizacionVencida();

      await abrirDetalle(t, documentos);
      await t.tap(find.text('Convertir en venta'));
      await t.pumpAndSettle();

      expect(find.textContaining('venció'), findsWidgets);
      expect(entregada, isNull, reason: 'la A2 dice advertir y esperar, no convertir');
    });

    testWidgets('R4 · confirmada, la vencida se convierte igual', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()])
        ..detalle = _cotizacionVencida();

      await abrirDetalle(t, documentos);
      await t.tap(find.text('Convertir en venta'));
      await t.pumpAndSettle();
      await t.tap(find.text('Convertir de todos modos'));
      await t.pumpAndSettle();

      expect(entregada, isNotNull);
      expect(entregada!.borrador.lineas, hasLength(1));
    });

    testWidgets('R3 · se puede cancelar la advertencia y no pasa nada', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()])
        ..detalle = _cotizacionVencida();

      await abrirDetalle(t, documentos);
      await t.tap(find.text('Convertir en venta'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancelar'));
      await t.pumpAndSettle();

      expect(entregada, isNull);
      expect(find.text('Convertir en venta'), findsOneWidget);
    });

    testWidgets('una ya convertida lo dice, con el número de su factura', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()])
        ..detalle = _cotizacionConvertida()
        ..facturasDeOrigen = <Factura>[_facturaDeOrigen()];

      await abrirDetalle(t, documentos);

      expect(find.textContaining('F-8123'), findsOneWidget);
    });

    testWidgets('convertida en los dos equipos, muestra las dos facturas',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()])
        ..detalle = _cotizacionConvertida()
        ..facturasDeOrigen = <Factura>[_facturaDeOrigen(), _facturaDeOrigen(12)];

      await abrirDetalle(t, documentos);

      expect(find.text('Facturas F-8123 y F-0012'), findsOneWidget);
    });

    testWidgets('y no ofrece convertirla de nuevo', (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()])
        ..detalle = _cotizacionConvertida()
        ..facturasDeOrigen = <Factura>[_facturaDeOrigen()];

      await abrirDetalle(t, documentos);

      expect(find.text('Convertir en venta'), findsNothing);
      expect(entregada, isNull);
    });

    testWidgets('al volver de convertir, el detalle deja de mentir',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()]);

      await t.pumpWidget(
        _pantalla(
          documentos: documentos,

          alConvertir: (ConversionPreparada p) {
            documentos.detalle = _cotizacionConvertida();
            documentos.facturasDeOrigen = <Factura>[_facturaDeOrigen()];
          },
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('C-8000'));
      await t.pumpAndSettle();

      await t.tap(find.text('Convertir en venta'));
      await t.pumpAndSettle();

      expect(find.text('Convertir en venta'), findsNothing);
      expect(find.textContaining('F-8123'), findsOneWidget);
    });

    testWidgets('en franja angosta, convertir queda en la mitad de abajo',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);

      await abrirDetalle(t, _Documentos(<ResumenDeCotizacion>[_fila()]));

      expect(
        t.getCenter(find.text('Convertir en venta')).dy,
        greaterThan(t.getCenter(find.text('Compartir el documento')).dy),
        reason: 'Convertir es lo que cierra la venta; compartir es volver a mandar un papel que '
            'ya se mandó. Lo de abajo es lo que la mano alcanza sin recolocar el teléfono.',
      );
    });

    testWidgets('si la cotización desapareció, se explica y el detalle se queda',
        (WidgetTester t) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()])
        ..desapareceAlConvertir = true;

      await abrirDetalle(t, documentos);
      await t.tap(find.text('Convertir en venta'));
      await t.pumpAndSettle();

      expect(find.textContaining('ya no está disponible'), findsOneWidget);
      expect(find.textContaining('Tenis rojos'), findsOneWidget);
      expect(entregada, isNull);
    });
  });

  group('un toque doble abre una sola vez', () {
    testWidgets('la fila de la cotización', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(documentos: _Documentos(<ResumenDeCotizacion>[_fila()])));
      await t.pumpAndSettle();
      final VoidCallback tocar = t
          .widget<InkWell>(find.ancestor(of: find.text('C-8000'), matching: find.byType(InkWell)).first)
          .onTap!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(find.text('Compartir el documento', skipOffstage: false), findsOneWidget);
    });
    testWidgets('compartir produce el documento una vez', (WidgetTester t) async {
      final _PdfFalso pdf = _PdfFalso();
      await t.pumpWidget(
          _pantalla(documentos: _Documentos(<ResumenDeCotizacion>[_fila()]), pdf: pdf));
      await t.pumpAndSettle();
      await t.tap(find.text('C-8000'));
      await t.pumpAndSettle();
      final VoidCallback tocar = t.widget<ButtonStyleButton>(find.ancestor(
          of: find.text('Compartir el documento'), matching: find.bySubtype<ButtonStyleButton>())).onPressed!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(pdf.veces, 1);
    });

    testWidgets('convertir una vencida advierte una vez', (WidgetTester t) async {
      await t.pumpWidget(_pantalla(
          documentos: _Documentos(<ResumenDeCotizacion>[_fila()])..detalle = _cotizacionVencida()));
      await t.pumpAndSettle();
      await t.tap(find.text('C-8000'));
      await t.pumpAndSettle();
      final VoidCallback tocar = t.widget<ButtonStyleButton>(find.ancestor(
          of: find.text('Convertir en venta'), matching: find.bySubtype<ButtonStyleButton>())).onPressed!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(find.byType(AlertDialog, skipOffstage: false), findsOneWidget);
    });
  });

  group('guardar el PDF desde el detalle', () {
    Future<void> abrir(WidgetTester t,
        {required GuardadorFalso guardador,
        _PdfFalso? pdf,
        Cotizacion? cotizacion,
        CompartidorDeArchivo? compartidor}) async {
      final _Documentos documentos = _Documentos(<ResumenDeCotizacion>[_fila()]);
      if (cotizacion != null) {
        documentos.detalle = cotizacion;
      }
      await t.pumpWidget(_pantalla(
          documentos: documentos, pdf: pdf, guardador: guardador, compartidor: compartidor));
      await t.pumpAndSettle();
      await t.tap(find.text('C-8000'));
      await t.pumpAndSettle();
      expect(find.text('Guardar el PDF', skipOffstage: false), findsOneWidget);
    }

    Future<void> guardar(WidgetTester t) async {
      await t.ensureVisible(find.text('Guardar el PDF'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar el PDF'));
      await t.pumpAndSettle();
    }

    ButtonStyleButton boton(WidgetTester t, String texto) => t.widget<ButtonStyleButton>(
        find.ancestor(of: find.text(texto), matching: find.bySubtype<ButtonStyleButton>()));

    testWidgets('produce el papel de hoy, lo guarda y lo dice',
        (WidgetTester t) async {
      final _PdfFalso pdf = _PdfFalso();
      final GuardadorFalso guardador = GuardadorFalso(<String>[]);
      await abrir(t, guardador: guardador, pdf: pdf);
      await guardar(t);

      expect(pdf.veces, 1);
      expect(guardador.nombre, 'C-8000.pdf');
      expect(guardador.bytes, <int>[37, 80, 68, 70]);
      expect(find.text('El PDF quedó guardado.'), findsOneWidget);
    });

    testWidgets('cancelar no dice nada', (WidgetTester t) async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[])
        ..resultado = ResultadoDeGuardado.cancelado;
      await abrir(t, guardador: guardador);
      await guardar(t);

      expect(guardador.nombre, 'C-8000.pdf');
      expect(find.byType(SnackBar), findsNothing);
      expect(find.textContaining('No se pudo'), findsNothing);
    });

    testWidgets('si no se pudo escribir, la cotización sigue guardada',
        (WidgetTester t) async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[])..fallo = StateError('en uso');
      await abrir(t, guardador: guardador);
      await guardar(t);

      expect(find.textContaining('No se pudo guardar el PDF. La cotización sigue guardada'),
          findsOneWidget);
    });

    testWidgets('sin el cliente en este equipo, el aviso de la decisión y no se guarda',
        (WidgetTester t) async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[]);
      await abrir(t,
          guardador: guardador,
          cotizacion: _copia(_cotizacion(), clienteId: 'c-que-no-esta'));
      await guardar(t);

      expect(find.textContaining('el cliente de esta cotización no está en este equipo'),
          findsOneWidget);
      expect(guardador.pasos, isEmpty);
    });

    testWidgets('si el papel falla, se dice y no se abre el diálogo', (WidgetTester t) async {
      final GuardadorFalso guardador = GuardadorFalso(<String>[]);
      await abrir(t, guardador: guardador, pdf: _PdfFalso(falla: true));
      await guardar(t);

      expect(find.textContaining('No se pudo producir el documento'), findsOneWidget);
      expect(guardador.pasos, isEmpty);
    });

    testWidgets('dos toques abren un solo diálogo, y mientras tanto no se sale',
        (WidgetTester t) async {
      final Completer<void> dialogo = Completer<void>();
      final GuardadorFalso guardador = GuardadorFalso(<String>[])
        ..antesDeGuardar = () => dialogo.future;
      await abrir(t, guardador: guardador);
      final VoidCallback tocar = boton(t, 'Guardar el PDF').onPressed!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(guardador.pasos, <String>['guardar']);
      expect(boton(t, 'Guardar el PDF').onPressed, isNull);
      expect(boton(t, 'Compartir el documento').onPressed, isNull);
      expect(boton(t, 'Convertir en venta').onPressed, isNull);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Guardar el PDF'), findsOneWidget);
      await t.tap(find.byTooltip('Ir al inicio'));
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Espere a que termine lo que está haciendo.'), findsOneWidget);

      dialogo.complete();
      await t.pumpAndSettle();
      expect(boton(t, 'Convertir en venta').onPressed, isNotNull);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Guardar el PDF'), findsNothing);
    });

    testWidgets('en la computadora dice «Ver el documento»', (WidgetTester t) async {
      await abrir(t, guardador: GuardadorFalso(<String>[]));

      expect(find.text('Ver el documento'), findsOneWidget);
      expect(find.text('Compartir el documento'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('en la computadora, si el visor no abre, no habla de compartir',
        (WidgetTester t) async {
      await abrir(t, guardador: GuardadorFalso(<String>[]), compartidor: _CompartidorFalso()..falla = true);
      await t.tap(find.text('Ver el documento'));
      await t.pumpAndSettle();

      expect(find.text('No se pudo abrir el documento.'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('con la letra al doble y 320 px, los dos botones se tocan',
        (WidgetTester t) async {
      await letrasDeVerdad(t);
      final GuardadorFalso guardador = GuardadorFalso(<String>[]);
      await abrir(t, guardador: guardador);
      ventanaChica(t);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text('Guardar el PDF'), 200,
          scrollable: find.byType(Scrollable).last);
      await guardar(t);

      expect(guardador.nombre, 'C-8000.pdf');
      await t.ensureVisible(find.text('Compartir el documento'));
      await t.pumpAndSettle();
      expect(find.text('Compartir el documento').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
