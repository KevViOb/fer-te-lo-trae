import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import '../../../nucleo/dominio/caja/dia_contable.dart';
import '../../../nucleo/dominio/documento/abonos_impresos.dart';
import '../../../nucleo/dominio/documento/cliente_impreso.dart';
import '../../../nucleo/dominio/documento/desglose_impreso.dart';
import '../../../nucleo/dominio/documento/documento.dart';
import '../../../nucleo/dominio/documento/cotizacion.dart';
import '../../../nucleo/dominio/documento/estado_de_factura.dart';
import '../../../nucleo/dominio/documento/factura.dart';

/// Los datos del negocio que van en el encabezado y el pie.
class DatosDelNegocio {
  const DatosDelNegocio({
    this.nombre = 'Fer Te Lo Trae',
    this.correo = 'contacto@ejemplo.test',
    this.telefono = '0000-0000',
    this.redes = const <String>['Facebook', 'TikTok', 'Instagram'],
  });

  final String nombre;
  final String correo;
  final String telefono;
  final List<String> redes;
}

/// El documento imprimible, sobre `pdf 3.13.0`.
class GeneradorPdfImpreso implements GeneradorPDF {
  GeneradorPdfImpreso({DatosDelNegocio negocio = const DatosDelNegocio()})
      : _negocio = negocio;

  final DatosDelNegocio _negocio;

  static const String _rutaRegular = 'assets/tipografias/NotoSans-Regular.ttf';
  static const String _rutaNegrita = 'assets/tipografias/NotoSans-Bold.ttf';
  static const String _rutaLogotipo = 'assets/logotipo/fertelotrae.png';

  /// La paleta del documento impreso.
  static const PdfColor _bandaOscura = PdfColor.fromInt(0xFF000000);
  static const PdfColor _acento = PdfColor.fromInt(0xFF36E4CB);
  static const PdfColor _gris = PdfColor.fromInt(0xFF6B6B6B);

  pw.Font? _regular;
  pw.Font? _negrita;
  pw.MemoryImage? _logotipo;

  @override
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) async {
    await _cargarRecursos();

    final DesgloseImpreso desglose = DesgloseImpreso.de(documento);

    final pw.Document pdf = pw.Document(
      title: '${documento.etiqueta} ${documento.numero.presentado}',
      author: _negocio.nombre,
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: pw.ThemeData.withFont(base: _regular!, bold: _negrita!),
        margin: pw.EdgeInsets.zero,
        header: (pw.Context contexto) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[_encabezado(documento), pw.SizedBox(height: 20)],
        ),
        footer: (pw.Context contexto) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[pw.SizedBox(height: 12), _pie(contexto)],
        ),
        build: (pw.Context contexto) => <pw.Widget>[
          ..._bloqueDeCliente(cliente),
          _conMargen(_tablaDeLineas(desglose)),
          pw.SizedBox(height: 14),
          _conMargen(pw.Inseparable(child: _totales(desglose, conAbonos: abonos != null))),
          ..._bloqueDeAbonos(abonos),
          ..._vigencia(documento),
        ],
      ),
    );

    return Uint8List.fromList(await pdf.save());
  }

  /// Cuántos renglones ocupa un texto libre como mucho.
  static const int _renglonesPorTexto = 30;

  /// Un texto libre, cortado a lo que cabe en [_renglonesPorTexto] y con «…» si se cortó.
  static String _aLaMedida(String texto) => texto.runes.length <= _letrasPorTexto
      ? texto
      : '${String.fromCharCodes(texto.runes.take(_letrasPorTexto))}…';

  static const int _letrasPorTexto = 1200;

  static pw.Widget _conMargen(pw.Widget contenido) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 28),
        child: contenido,
      );

  /// Cuántas veces se leyeron los recursos de disco.
  int get vecesQueSeLeyeronLosRecursos => _lecturas;

  int _lecturas = 0;

  /// Carga las fuentes y el logotipo una sola vez.
  Future<void> _cargarRecursos() async {
    if (_regular != null) {
      return;
    }
    _lecturas++;
    _regular = pw.Font.ttf(await rootBundle.load(_rutaRegular));
    _negrita = pw.Font.ttf(await rootBundle.load(_rutaNegrita));
    _logotipo = pw.MemoryImage(
      (await rootBundle.load(_rutaLogotipo)).buffer.asUint8List(),
    );
  }

  /// Logotipo y nombre sobre la banda oscura, con la etiqueta y el número a la derecha.
  pw.Widget _encabezado(Documento documento) => pw.Container(
        color: _bandaOscura,
        padding: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 14),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: <pw.Widget>[
            pw.Row(
              children: <pw.Widget>[
                pw.Image(_logotipo!, height: 84, width: 84),
                pw.SizedBox(width: 14),
                pw.Text(
                  _negocio.nombre,
                  style: pw.TextStyle(
                    font: _negrita,
                    fontSize: 20,
                    color: PdfColors.white,
                  ),
                ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: <pw.Widget>[
                pw.Text(
                  documento.etiqueta,
                  style: pw.TextStyle(font: _negrita, fontSize: 13, color: _acento),
                ),
                ..._marcaDeAnulada(documento),
                pw.SizedBox(height: 3),
                pw.Text(
                  documento.numero.presentado,
                  style: pw.TextStyle(
                    font: _negrita,
                    fontSize: 17,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  _fecha(documento),
                  style: pw.TextStyle(fontSize: 9, color: PdfColors.white),
                ),
                ..._marcaDeCorregida(documento),
              ],
            ),
          ],
        ),
      );

  /// «ANULADA» bajo la etiqueta, y sin el motivo.
  List<pw.Widget> _marcaDeAnulada(Documento documento) {
    if (documento is! Factura || documento.estado != EstadoDeFactura.anulada) {
      return const <pw.Widget>[];
    }
    return <pw.Widget>[
      pw.SizedBox(height: 2),
      pw.Text(
        'ANULADA',
        style: pw.TextStyle(font: _negrita, fontSize: 13, color: PdfColors.white),
      ),
    ];
  }

  /// «Corregida el» y la fecha, bajo la fecha de emisión.
  List<pw.Widget> _marcaDeCorregida(Documento documento) {
    if (documento is! Factura) {
      return const <pw.Widget>[];
    }
    final DateTime? corregidaEn = documento.corregidaEn;
    if (corregidaEn == null) {
      return const <pw.Widget>[];
    }
    return <pw.Widget>[
      pw.SizedBox(height: 2),
      pw.Text(
        'Corregida el ${_soloFecha(corregidaEn)}',
        style: pw.TextStyle(font: _negrita, fontSize: 9, color: PdfColors.white),
      ),
    ];
  }

  /// Ausente si la factura no lleva cliente.
  List<pw.Widget> _bloqueDeCliente(ClienteImpreso? cliente) {
    if (cliente == null) {
      return const <pw.Widget>[];
    }
    return <pw.Widget>[
      _conMargen(
        pw.Text(
          'Cliente: ${_aLaMedida(cliente.nombre)}   ·   Código ${cliente.codigo}',
          maxLines: _renglonesPorTexto,
          style: pw.TextStyle(fontSize: 10, color: _gris),
        ),
      ),
      pw.SizedBox(height: 10),
    ];
  }

  /// Los anchos del cuadro, uno por cada forma que puede tomar.
  static const Map<int, pw.TableColumnWidth> _sinDescuento = <int, pw.TableColumnWidth>{
    0: pw.FlexColumnWidth(6),
    1: pw.FlexColumnWidth(1),
    2: pw.FlexColumnWidth(2),
    3: pw.FlexColumnWidth(2),
  };

  static const Map<int, pw.TableColumnWidth> _conDescuento = <int, pw.TableColumnWidth>{
    0: pw.FlexColumnWidth(6),
    1: pw.FlexColumnWidth(1),
    2: pw.FlexColumnWidth(2),
    3: pw.FlexColumnWidth(2),
    4: pw.FlexColumnWidth(2),
  };

  /// El cuadro de líneas.
  pw.Widget _tablaDeLineas(DesgloseImpreso desglose) => pw.Table(
        columnWidths: desglose.conColumnaDeDescuento ? _conDescuento : _sinDescuento,
        children: <pw.TableRow>[
          pw.TableRow(
            repeat: true,
            decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _gris, width: 0.7)),
            ),
            children: <pw.Widget>[
              _celdaTitulo('Detalle'),
              _celdaTitulo('Cant.', alDerecha: true),
              _celdaTitulo('Precio', alDerecha: true),
              if (desglose.conColumnaDeDescuento)
                _celdaTitulo('Descuento', alDerecha: true),
              _celdaTitulo('Subtotal', alDerecha: true),
            ],
          ),
          for (final RenglonImpreso renglon in desglose.renglones)
            pw.TableRow(
              children: <pw.Widget>[
                _celda(renglon.detalle),
                _celda(renglon.cantidad, alDerecha: true),
                _celda(renglon.precio, alDerecha: true),
                if (desglose.conColumnaDeDescuento)
                  _celda(renglon.descuento, alDerecha: true),
                _celda(renglon.importe, alDerecha: true),
              ],
            ),
        ],
      );

  /// Subtotal, la rebaja general si la hay, y el total a pagar.
  pw.Widget _totales(DesgloseImpreso desglose, {required bool conAbonos}) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: <pw.Widget>[
            pw.Text(
              'Subtotal   ${desglose.subtotal}',
              style: pw.TextStyle(fontSize: 10, color: _gris),
            ),
            if (desglose.descuentoDelTotal case final RenglonDeTotal rebaja) ...<pw.Widget>[
              pw.SizedBox(height: 3),
              pw.Text(
                '${rebaja.etiqueta}   ${rebaja.importe}',
                style: pw.TextStyle(fontSize: 10, color: _gris),
              ),
            ],
            pw.SizedBox(height: 5),
            pw.Text(
              'Total   ${desglose.total}',
              style: pw.TextStyle(font: _negrita, fontSize: conAbonos ? 12 : 15),
            ),
          ],
        ),
      );

  /// Cada abono, cuánto suman y lo que falta por pagar.
  List<pw.Widget> _bloqueDeAbonos(AbonosImpresos? abonos) {
    if (abonos == null) {
      return const <pw.Widget>[];
    }

    final pw.Widget tabla = abonos.otros.isEmpty && abonos.este != null
        ? pw.SizedBox()
        : _tablaDeAbonos(abonos);
    final pw.Widget loQueFalta = _loQueFalta(abonos);
    return <pw.Widget>[
      pw.SizedBox(height: 16),

      if (abonos.otros.length <= _abonosJuntos)
        _conMargen(
          pw.Inseparable(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: <pw.Widget>[tabla, loQueFalta],
            ),
          ),
        )
      else ...<pw.Widget>[
        pw.NewPage(freeSpace: 200),
        _conMargen(tabla),
        _conMargen(pw.Inseparable(child: loQueFalta)),
      ],
    ];
  }

  static const int _abonosJuntos = 10;

  pw.Widget _tablaDeAbonos(AbonosImpresos abonos) => pw.Table(
        columnWidths: const <int, pw.TableColumnWidth>{
          0: pw.FlexColumnWidth(4),
          1: pw.FlexColumnWidth(4),
          2: pw.FlexColumnWidth(3),
        },
        children: <pw.TableRow>[
          pw.TableRow(
            repeat: true,
            decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _gris, width: 0.7)),
            ),
            children: <pw.Widget>[
              _celdaTitulo(abonos.tituloDeOtros),
              pw.SizedBox(),
              pw.SizedBox(),
            ],
          ),
          for (final AbonoImpreso abono in abonos.otros)
            pw.TableRow(
              children: <pw.Widget>[
                _celda(_soloFecha(abono.fechaHora)),
                _celda(abono.forma),
                _celda(abono.monto, alDerecha: true),
              ],
            ),
        ],
      );

  pw.Widget _loQueFalta(AbonosImpresos abonos) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: <pw.Widget>[
          if (abonos.este case (:final int numero, :final AbonoImpreso abono)) ...<pw.Widget>[
            pw.SizedBox(height: 8),
            _enLosExtremos('ESTE ABONO', abono.monto,
                estilo: pw.TextStyle(font: _negrita, fontSize: 14)),
            pw.Text(
              'Abono $numero  ·  ${_soloFecha(abono.fechaHora)}  ·  ${abono.forma}',
              style: const pw.TextStyle(fontSize: 10, color: _gris),
            ),
            pw.SizedBox(height: 4),
          ],
          pw.SizedBox(height: 4),
          _enLosExtremos('Total abonado', abonos.totalAbonado,
              estilo: const pw.TextStyle(fontSize: 10)),
          if (abonos.pagadoDeMas case final String deMas) ...<pw.Widget>[
            pw.SizedBox(height: 3),
            _enLosExtremos('Pagado de más', deMas, estilo: const pw.TextStyle(fontSize: 10)),
          ],
          pw.SizedBox(height: 8),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: pw.BoxDecoration(border: pw.Border.all(width: 1.2)),
            child: switch (abonos.saldo) {
              null => pw.Text(
                  'Cancelada, sin saldo pendiente',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(font: _negrita, fontSize: 15),
                ),
              final String saldo => _enLosExtremos('SALDO PENDIENTE', saldo,
                  estilo: pw.TextStyle(font: _negrita, fontSize: 17)),
            },
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Al ${_fechaYHora(abonos.al)}',
            textAlign: pw.TextAlign.right,
            style: const pw.TextStyle(fontSize: 9, color: _gris),
          ),
        ],
      );

  static pw.Widget _enLosExtremos(String texto, String monto, {required pw.TextStyle estilo}) =>
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[pw.Text(texto, style: estilo), pw.Text(monto, style: estilo)],
      );

  /// Hasta cuándo vale el precio.
  List<pw.Widget> _vigencia(Documento documento) {
    if (documento is! Cotizacion) {
      return const <pw.Widget>[];
    }
    return <pw.Widget>[
      pw.SizedBox(height: 16),
      _conMargen(
        pw.Inseparable(
          child: pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: _gris, width: 0.5)),
            child: pw.Text(
              'Este precio se respeta hasta el ${_fechaYHora(documento.venceEl.cuando)}.',
              style: pw.TextStyle(font: _negrita, fontSize: 10),
            ),
          ),
        ),
      ),
    ];
  }

  /// Redes, nombre, correo y teléfono.
  pw.Widget _pie(pw.Context contexto) => pw.Container(
        color: _bandaOscura,
        padding: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 14),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: <pw.Widget>[
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: <pw.Widget>[
                for (final String red in _negocio.redes) ...<pw.Widget>[
                  pw.Text(
                    red,
                    style: pw.TextStyle(font: _negrita, fontSize: 9, color: _acento),
                  ),
                  if (red != _negocio.redes.last)
                    pw.Text(
                      '   ·   ',
                      style: const pw.TextStyle(fontSize: 9, color: _gris),
                    ),
                ],
              ],
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              _negocio.nombre,
              style: pw.TextStyle(font: _negrita, fontSize: 10, color: PdfColors.white),
            ),
            pw.SizedBox(height: 3),
            pw.Text(
              '${_negocio.correo}   ·   ${_negocio.telefono}'
              '${contexto.pagesCount > 1 ? '   ·   Página ${contexto.pageNumber} de ${contexto.pagesCount}' : ''}',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.white),
            ),
          ],
        ),
      );

  pw.Widget _celdaTitulo(String texto, {bool alDerecha = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 5),
        child: pw.Text(
          texto,
          textAlign: alDerecha ? pw.TextAlign.right : pw.TextAlign.left,
          style: pw.TextStyle(font: _negrita, fontSize: 9, color: _gris),
        ),
      );

  pw.Widget _celda(String texto, {bool alDerecha = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Text(
          _aLaMedida(texto),
          maxLines: _renglonesPorTexto,
          textAlign: alDerecha ? pw.TextAlign.right : pw.TextAlign.left,
          style: const pw.TextStyle(fontSize: 10),
        ),
      );

  /// La fecha y hora de emisión, en hora local.
  String _fecha(Documento documento) {
    if (documento is Factura) {
      final DiaContable dia = documento.diaContable;
      return '${_fechaYHora(documento.fechaHora)}\n'
          'Día contable: ${_diaDeCalendario(dia.dia, dia.mes, dia.anio)}';
    }

    return _fechaYHora(documento.fechaHora);
  }

  /// `DD/MM/AAAA HH:MM`, en hora local.
  static String _fechaYHora(DateTime instante) {
    final DateTime local = instante.toLocal();
    return '${_soloFecha(instante)}  ${_dosDigitos(local.hour)}:${_dosDigitos(local.minute)}';
  }

  /// `DD/MM/AAAA`, en hora local.
  static String _soloFecha(DateTime instante) {
    final DateTime local = instante.toLocal();
    return _diaDeCalendario(local.day, local.month, local.year);
  }

  static String _diaDeCalendario(int dia, int mes, int anio) =>
      '${_dosDigitos(dia)}/${_dosDigitos(mes)}/$anio';

  static String _dosDigitos(int valor) => valor.toString().padLeft(2, '0');
}
