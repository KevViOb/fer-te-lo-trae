import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../../nucleo/aplicacion/puertos/salida/hoja_de_ventas.dart';
import '../../../nucleo/dominio/caja/venta_exportada.dart';
import '../../../nucleo/dominio/documento/estado_de_factura.dart';
import '../../../nucleo/dominio/valor/colones.dart';

/// El libro de Excel de las ventas, escrito a mano sobre un ZIP.
class HojaDeVentasXlsx implements HojaDeVentas {
  const HojaDeVentasXlsx();

  @override
  Future<Uint8List> armar(List<VentaExportada> ventas) => Isolate.run(() => _libro(ventas));
}

/// Los estilos, en el orden en que `_estilos` los declara.
const int _tituloDeTexto = 1;
const int _colones = 2;
const int _fechaYHora = 3;
const int _fecha = 4;
const int _textoPlano = 5;
const int _tituloDeNumero = 6;

/// Lo más que admite una celda, en unidades UTF-16; con más, Excel no abre el libro.
const int _largoDeCelda = 32767;

typedef _Columna = ({
  String encabezado,
  int ancho,
  int titulo,
  String? Function(String celda, VentaExportada venta) escribir,
});

final List<_Columna> _columnas = <_Columna>[
  _texto('Número', 10, (VentaExportada v) => v.numero.presentado),
  (
    encabezado: 'Fecha y hora',
    ancho: 17,
    titulo: _tituloDeNumero,
    escribir: (String celda, VentaExportada v) =>
        _numero(celda, _fechaYHora, _diasDeExcel(v.fechaHora.toLocal())),
  ),
  (
    encabezado: 'Día contable',
    ancho: 13,
    titulo: _tituloDeNumero,
    escribir: (String celda, VentaExportada v) => _numero(
          celda,
          _fecha,
          _diasDeExcel(DateTime(v.diaContable.anio, v.diaContable.mes, v.diaContable.dia)).toInt(),
        ),
  ),
  _texto('Código de cliente', 18, (VentaExportada v) => v.codigoDeCliente),
  _texto('Cliente', 30, (VentaExportada v) => v.cliente),
  _texto('Estado', 10, (VentaExportada v) => _nombreDe(v.estado)),
  _monto('Descuento', (VentaExportada v) => v.descuento),
  _monto('Envío', (VentaExportada v) => v.envio),
  _monto('Total', (VentaExportada v) => v.total),
  _monto('Total que cuenta', (VentaExportada v) => v.totalQueCuenta),
  _monto('Efectivo', (VentaExportada v) => v.efectivo),
  _monto('SINPE', (VentaExportada v) => v.sinpe),
  _monto('Transferencia', (VentaExportada v) => v.transferencia),
  _monto('Pagado', (VentaExportada v) => v.pagado),
  _monto('Saldo', (VentaExportada v) => v.saldo),
  _texto('Vendió', 16, (VentaExportada v) => v.vendio),
  _texto('Motivo de anulación', 40, (VentaExportada v) => v.motivoDeAnulacion),
];

_Columna _texto(String encabezado, int ancho, String? Function(VentaExportada v) dato) => (
      encabezado: encabezado,
      ancho: ancho,
      titulo: _tituloDeTexto,
      escribir: (String celda, VentaExportada v) {
        final String? texto = dato(v);
        return texto == null ? null : _celdaDeTexto(celda, texto);
      },
    );

_Columna _monto(String encabezado, Colones? Function(VentaExportada v) dato) => (
      encabezado: encabezado,
      ancho: 17,
      titulo: _tituloDeNumero,
      escribir: (String celda, VentaExportada v) {
        final Colones? monto = dato(v);
        return monto == null ? null : _numero(celda, _colones, monto.monto);
      },
    );

String _nombreDe(EstadoDeFactura estado) => switch (estado) {
      EstadoDeFactura.emitida => 'Emitida',
      EstadoDeFactura.pagada => 'Pagada',
      EstadoDeFactura.fiada => 'Fiada',
      EstadoDeFactura.anulada => 'Anulada',
    };

/// Excel cuenta los días desde el 30 de diciembre de 1899, sin zona horaria.
double _diasDeExcel(DateTime momento) =>
    DateTime.utc(momento.year, momento.month, momento.day, momento.hour, momento.minute,
            momento.second)
        .difference(DateTime.utc(1899, 12, 30))
        .inSeconds /
    Duration.secondsPerDay;

String _numero(String celda, int estilo, num valor) =>
    '<c r="$celda" s="$estilo"><v>$valor</v></c>';

/// Con formato Texto.
String _celdaDeTexto(String celda, String texto, {int estilo = _textoPlano}) =>
    '<c r="$celda" s="$estilo" t="inlineStr">'
    '<is><t xml:space="preserve">${_xml(texto)}</t></is></c>';

/// El texto listo para el XML.
String _xml(String texto) {
  final StringBuffer limpio = StringBuffer();
  for (final int c in texto.runes) {
    if (c == 0x09 || c == 0x0A || c == 0x0D) {
      limpio.write(' ');
    } else if (c >= 0x20 && (c < 0xD800 || c > 0xDFFF) && c != 0xFFFE && c != 0xFFFF) {
      limpio.writeCharCode(c);
    }
  }

  return _recortado(limpio.toString())
      .replaceAll(RegExp(r'_(?=x[0-9A-Fa-f]{4}_)'), '_x005F_')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
}

/// Hasta [_largoDeCelda] unidades, sin partir un par sustituto.
String _recortado(String texto) {
  if (texto.length <= _largoDeCelda) {
    return texto;
  }
  final bool partiria = (texto.codeUnitAt(_largoDeCelda - 1) & 0xFC00) == 0xD800;
  return texto.substring(0, partiria ? _largoDeCelda - 1 : _largoDeCelda);
}

/// La letra de la columna.
String _letra(int indice) => String.fromCharCode('A'.codeUnitAt(0) + indice);

Uint8List _libro(List<VentaExportada> ventas) {
  final Archive zip = Archive();
  void parte(String nombre, String xml) => zip.addFile(ArchiveFile.string(
        nombre,
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>$xml',
      ));

  final String rango = 'A1:${_letra(_columnas.length - 1)}${ventas.length + 1}';

  parte('[Content_Types].xml', _tiposDeContenido);
  parte('_rels/.rels', _relaciones);
  parte('xl/workbook.xml', _libroDeTrabajo(ventas.length + 1));
  parte('xl/_rels/workbook.xml.rels', _relacionesDelLibro);
  parte('xl/styles.xml', _estilos);
  parte('xl/worksheets/sheet1.xml', _hoja(ventas, rango));

  return ZipEncoder().encodeBytes(zip);
}

String _hoja(List<VentaExportada> ventas, String rango) {
  final StringBuffer xml = StringBuffer(
    '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<dimension ref="$rango"/>'
    '<sheetViews><sheetView workbookViewId="0">'
    '<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'
    '</sheetView></sheetViews>'
    '<sheetFormatPr defaultRowHeight="15"/>'
    '<cols>',
  );
  for (int i = 0; i < _columnas.length; i++) {
    xml.write('<col min="${i + 1}" max="${i + 1}" width="${_columnas[i].ancho}" customWidth="1"/>');
  }
  xml.write('</cols><sheetData><row r="1">');
  for (int i = 0; i < _columnas.length; i++) {
    final _Columna columna = _columnas[i];
    xml.write(_celdaDeTexto('${_letra(i)}1', columna.encabezado, estilo: columna.titulo));
  }
  xml.write('</row>');
  for (int fila = 0; fila < ventas.length; fila++) {
    final int numero = fila + 2;
    xml.write('<row r="$numero">');
    for (int i = 0; i < _columnas.length; i++) {
      xml.write(_columnas[i].escribir('${_letra(i)}$numero', ventas[fila]) ?? '');
    }
    xml.write('</row>');
  }
  xml.write('</sheetData><autoFilter ref="$rango"/></worksheet>');
  return xml.toString();
}

/// El nombre definido es el que Excel escribe junto a un filtro.
String _libroDeTrabajo(int filas) =>
    '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
    '<sheets><sheet name="Ventas" sheetId="1" r:id="rId1"/></sheets>'
    '<definedNames><definedName name="_xlnm._FilterDatabase" localSheetId="0" hidden="1">'
    'Ventas!\$A\$1:\$${_letra(_columnas.length - 1)}\$$filas'
    '</definedName></definedNames>'
    '</workbook>';

const String _tiposDeContenido =
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" '
    'ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '<Override PartName="/xl/workbook.xml" '
    'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
    '<Override PartName="/xl/worksheets/sheet1.xml" '
    'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
    '<Override PartName="/xl/styles.xml" '
    'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
    '</Types>';

const String _relaciones =
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" '
    'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
    'Target="xl/workbook.xml"/>'
    '</Relationships>';

const String _relacionesDelLibro =
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    '<Relationship Id="rId1" '
    'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" '
    'Target="worksheets/sheet1.xml"/>'
    '<Relationship Id="rId2" '
    'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" '
    'Target="styles.xml"/>'
    '</Relationships>';

const String _estilos =
    '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
    '<numFmts count="3">'
    '<numFmt numFmtId="164" formatCode="&quot;₡&quot;#,##0"/>'
    '<numFmt numFmtId="165" formatCode="dd/mm/yyyy hh:mm"/>'
    '<numFmt numFmtId="166" formatCode="dd/mm/yyyy"/>'
    '</numFmts>'
    '<fonts count="2">'
    '<font><sz val="11"/><name val="Calibri"/></font>'
    '<font><b/><sz val="11"/><name val="Calibri"/></font>'
    '</fonts>'
    '<fills count="2">'
    '<fill><patternFill patternType="none"/></fill>'
    '<fill><patternFill patternType="gray125"/></fill>'
    '</fills>'
    '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
    '<cellXfs count="7">'
    '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1" '
    'applyAlignment="1"><alignment horizontal="left" indent="1"/></xf>'
    '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'
    '<xf numFmtId="166" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>'

    '<xf numFmtId="49" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" '
    'applyAlignment="1"><alignment horizontal="left" indent="1"/></xf>'

    '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1" '
    'applyAlignment="1"><alignment horizontal="right"/></xf>'
    '</cellXfs>'
    '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
    '</styleSheet>';
