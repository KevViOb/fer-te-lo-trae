import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/xlsx/hoja_de_ventas_xlsx.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/venta_exportada.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

const List<String> _encabezados = <String>[
  'Número',
  'Fecha y hora',
  'Día contable',
  'Código de cliente',
  'Cliente',
  'Estado',
  'Descuento',
  'Envío',
  'Total',
  'Total que cuenta',
  'Efectivo',
  'SINPE',
  'Transferencia',
  'Pagado',
  'Saldo',
  'Vendió',
  'Motivo de anulación',
];

VentaExportada _venta({
  int numero = 1,
  String? cliente = 'Ana Ficticia',
  String? codigo = '0007',
  String? vendio = 'Gabriela',
  EstadoDeFactura estado = EstadoDeFactura.pagada,
  String? motivo,
  DateTime? momento,
  String dia = '2026-09-06',
}) =>
    VentaExportada(
      numero: NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: numero),
      fechaHora: momento ?? DateTime(2026, 9, 6, 10, 30),
      diaContable: DiaContable.deTexto(dia),
      codigoDeCliente: codigo,
      cliente: cliente,
      estado: estado,
      descuento: Colones.de(500),
      envio: Colones.de(2000),
      total: Colones.de(45000),
      efectivo: Colones.de(10000),
      sinpe: Colones.de(20000),
      transferencia: Colones.de(5000),
      saldo: Colones.de(10000),
      vendio: vendio,
      motivoDeAnulacion: motivo,
    );

/// Cada aislado tiene su copia.
bool _enElAisladoDeLaPrueba = false;

/// Las ventas, que no se dejan leer desde el aislado de la prueba.
class _SoloDesdeOtroAislado extends ListBase<VentaExportada> {
  _SoloDesdeOtroAislado(this._ventas);

  final List<VentaExportada> _ventas;

  @override
  int get length => _ventas.length;

  @override
  set length(int nuevo) => throw UnsupportedError('No se modifica');

  @override
  VentaExportada operator [](int indice) => _enElAisladoDeLaPrueba
      ? throw StateError('La hoja se armó en el aislado de la pantalla')
      : _ventas[indice];

  @override
  void operator []=(int indice, VentaExportada venta) => throw UnsupportedError('No se modifica');
}

/// Una celda tal como quedó escrita.
typedef _Celda = ({String? tipo, int estilo, String valor});

class _Libro {
  _Libro(Uint8List bytes) {
    expect(bytes, isNotEmpty, reason: 'No hay archivo.');
    for (final ArchiveFile f in ZipDecoder().decodeBytes(bytes)) {
      partes[f.name] = utf8.decode(f.content);
    }
  }

  final Map<String, String> partes = <String, String>{};

  String get hoja => partes['xl/worksheets/sheet1.xml']!;

  Map<String, _Celda> get celdas => <String, _Celda>{
        for (final RegExpMatch c in RegExp(r'<c r="([A-Z]+\d+)"([^>]*?)(?:/>|>(.*?)</c>)',
                dotAll: true)
            .allMatches(hoja))
          c.group(1)!: (
            tipo: RegExp(r' t="([^"]+)"').firstMatch(c.group(2)!)?.group(1),
            estilo: int.parse(RegExp(r' s="(\d+)"').firstMatch(c.group(2)!)?.group(1) ?? '0'),
            valor: _texto(RegExp(r'<(?:v|t)(?: [^>]*)?>(.*?)</(?:v|t)>', dotAll: true)
                    .firstMatch(c.group(3) ?? '')
                    ?.group(1) ??
                ''),
          ),
      };

  /// El código de formato del estilo [estilo], como lo resuelve Excel.
  String formatoDe(int estilo) {
    final String estilos = partes['xl/styles.xml']!;
    final String lista = RegExp(r'<cellXfs[^>]*>(.*?)</cellXfs>', dotAll: true)
        .firstMatch(estilos)!
        .group(1)!;
    final String id = RegExp(r'numFmtId="(\d+)"')
        .allMatches(lista)
        .toList()[estilo]
        .group(1)!;
    return _texto(RegExp('<numFmt numFmtId="$id" formatCode="([^"]*)"')
            .firstMatch(estilos)
            ?.group(1) ??
        '');
  }

  static String _texto(String xml) => xml
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&amp;', '&');
}

Future<_Libro> _libroCon(List<VentaExportada> ventas) async =>
    _Libro(await const HojaDeVentasXlsx().armar(ventas));

/// Los formatos de celda, en el orden en que las celdas los nombran.
List<String> _estilosDeCelda(_Libro libro) {
  final String lista = RegExp(r'<cellXfs[^>]*>(.*?)</cellXfs>')
      .firstMatch(libro.partes['xl/styles.xml']!)!
      .group(1)!;
  return <String>[
    for (final RegExpMatch m in RegExp(r'<xf [^>]*?(?:/>|>.*?</xf>)').allMatches(lista))
      m.group(0)!,
  ];
}

/// La columna de [encabezado].
String _columna(String encabezado) =>
    String.fromCharCode('A'.codeUnitAt(0) + _encabezados.indexOf(encabezado));

void main() {
  _enElAisladoDeLaPrueba = true;

  test('la hoja se arma en otro aislado', () async {
    final _Libro libro = await _libroCon(_SoloDesdeOtroAislado(<VentaExportada>[_venta()]));

    expect(libro.celdas['A2']?.valor, 'F-0001');
  });

  test('el filtro queda además como nombre definido, con todo el rango', () async {
    final _Libro libro = await _libroCon(<VentaExportada>[_venta(), _venta(numero: 2)]);

    expect(
      libro.partes['xl/workbook.xml'],
      contains('<definedName name="_xlnm._FilterDatabase" localSheetId="0" hidden="1">'
          r'Ventas!$A$1:$Q$3</definedName>'),
    );
  });

  test('los títulos de montos y fechas van a la derecha, como sus valores', () async {
    final _Libro libro = await _libroCon(<VentaExportada>[_venta()]);
    final List<String> estilos = _estilosDeCelda(libro);
    const Set<String> numericas = <String>{
      'Fecha y hora',
      'Día contable',
      'Descuento',
      'Envío',
      'Total',
      'Total que cuenta',
      'Efectivo',
      'SINPE',
      'Transferencia',
      'Pagado',
      'Saldo',
    };

    for (final String encabezado in _encabezados) {
      final String xf = estilos[libro.celdas['${_columna(encabezado)}1']!.estilo];
      expect(xf, contains('fontId="1"'), reason: encabezado);
      expect(
        xf,
        contains(numericas.contains(encabezado)
            ? '<alignment horizontal="right"/>'
            : '<alignment horizontal="left" indent="1"/>'),
        reason: encabezado,
      );
    }
  });

  test('las celdas de texto llevan sangría, para no pegarse a la columna de al lado', () async {
    final _Libro libro = await _libroCon(<VentaExportada>[_venta()]);
    final List<String> estilos = _estilosDeCelda(libro);

    for (final String celda in <String>['A2', 'D2', 'E2', 'F2', 'P2']) {
      expect(estilos[libro.celdas[celda]!.estilo],
          contains('<alignment horizontal="left" indent="1"/>'),
          reason: celda);
    }
  });

  test('trae las partes que un libro de Excel necesita', () async {
    final _Libro libro = await _libroCon(<VentaExportada>[_venta()]);

    expect(
      libro.partes.keys,
      containsAll(<String>[
        '[Content_Types].xml',
        '_rels/.rels',
        'xl/workbook.xml',
        'xl/_rels/workbook.xml.rels',
        'xl/styles.xml',
        'xl/worksheets/sheet1.xml',
      ]),
    );
  });

  test('sin ventas salen los encabezados, fijos y con filtro, y ninguna fila', () async {
    final _Libro libro = await _libroCon(const <VentaExportada>[]);

    expect(
      libro.celdas.values.map((_Celda c) => c.valor).toList(),
      _encabezados,
    );
    expect(RegExp('<row ').allMatches(libro.hoja), hasLength(1));
    expect(libro.hoja, contains('state="frozen"'));
    expect(libro.hoja, contains('<autoFilter ref="A1:Q1"/>'));
  });

  test('una fila por venta, en orden, y el filtro las abarca', () async {
    final _Libro libro = await _libroCon(<VentaExportada>[_venta(), _venta(numero: 2)]);

    expect(libro.celdas['A2']?.valor, 'F-0001');
    expect(libro.celdas['A3']?.valor, 'F-0002');
    expect(RegExp('<row ').allMatches(libro.hoja), hasLength(3));
    expect(libro.hoja, contains('<autoFilter ref="A1:Q3"/>'));
  });

  test('cada columna lleva su dato', () async {
    final _Libro libro = await _libroCon(<VentaExportada>[_venta()]);
    String? en(String encabezado) => libro.celdas['${_columna(encabezado)}2']?.valor;

    expect(en('Código de cliente'), '0007');
    expect(en('Cliente'), 'Ana Ficticia');
    expect(en('Estado'), 'Pagada');
    expect(en('Descuento'), '500');
    expect(en('Envío'), '2000');
    expect(en('Total'), '45000');
    expect(en('Total que cuenta'), '45000');
    expect(en('Efectivo'), '10000');
    expect(en('SINPE'), '20000');
    expect(en('Transferencia'), '5000');
    expect(en('Pagado'), '35000');
    expect(en('Saldo'), '10000');
    expect(en('Vendió'), 'Gabriela');
    expect(en('Motivo de anulación'), isNull);
  });

  test('los montos son números con formato de colones', () async {
    final _Libro libro = await _libroCon(<VentaExportada>[_venta()]);

    for (final String encabezado in _encabezados.sublist(6, 15)) {
      final _Celda? celda = libro.celdas['${_columna(encabezado)}2'];
      expect(celda, isNotNull, reason: encabezado);
      expect(celda!.tipo, isNull, reason: '$encabezado es un número, no un texto');
      expect(libro.formatoDe(celda.estilo), contains('₡'), reason: encabezado);
    }
  });

  test('las fechas son fechas, en hora local', () async {
    final _Libro libro = await _libroCon(<VentaExportada>[
      _venta(momento: DateTime(2026, 9, 6, 10, 30).toUtc()),
    ]);
    final _Celda? fechaHora = libro.celdas['B2'];
    final _Celda? dia = libro.celdas['C2'];

    expect(fechaHora?.tipo, isNull);
    expect(double.parse(fechaHora?.valor ?? '0'), closeTo(46271.4375, 0.00001));
    expect(libro.formatoDe(fechaHora!.estilo), 'dd/mm/yyyy hh:mm');
    expect(dia?.tipo, isNull);
    expect(dia?.valor, '46271');
    expect(libro.formatoDe(dia!.estilo), 'dd/mm/yyyy');
  });

  test('la anulada sale marcada, con su motivo, cero en lo que cuenta y sin cobros ni saldo',
      () async {
    final _Libro libro = await _libroCon(<VentaExportada>[
      _venta(estado: EstadoDeFactura.anulada, motivo: 'Se cobró dos veces'),
    ]);

    expect(libro.celdas['F2']?.valor, 'Anulada');
    expect(libro.celdas['I2']?.valor, '45000');
    expect(libro.celdas['J2']?.valor, '0');
    for (final String encabezado in <String>[
      'Efectivo',
      'SINPE',
      'Transferencia',
      'Pagado',
      'Saldo',
    ]) {
      expect(libro.celdas.containsKey('${_columna(encabezado)}2'), isFalse, reason: encabezado);
    }
    expect(libro.celdas['Q2']?.valor, 'Se cobró dos veces');
  });

  test('cada estado tiene su nombre', () async {
    final _Libro libro = await _libroCon(<VentaExportada>[
      for (final EstadoDeFactura estado in EstadoDeFactura.values) _venta(estado: estado),
    ]);

    expect(<String?>[for (int i = 2; i <= 5; i++) libro.celdas['F$i']?.valor],
        <String>['Emitida', 'Pagada', 'Fiada', 'Anulada']);
  });

  test('sin cliente la fila sale, con esas celdas en blanco', () async {
    final _Libro libro = await _libroCon(<VentaExportada>[_venta(cliente: null, codigo: null)]);

    expect(libro.celdas['A2']?.valor, 'F-0001');
    expect(libro.celdas.containsKey('D2'), isFalse);
    expect(libro.celdas.containsKey('E2'), isFalse);
  });

  for (final String nombre in <String>[
    'José Ñandú «el de los zapatos»',
    'Ana "La Negra" \'y\' Luis',
    'Zapatos & Carteras <Sur>',
    '=HYPERLINK("http://ejemplo.test","ver")',
    '+50688880000',
    '-2+3',
    '@SUM(A1:A9)',

    'Lote_x0041_final',
  ]) {
    test('«$nombre» llega igual, como texto y nunca como fórmula', () async {
      final _Libro libro = await _libroCon(<VentaExportada>[
        _venta(cliente: nombre, vendio: nombre, estado: EstadoDeFactura.anulada, motivo: nombre),
      ]);

      for (final String celda in <String>['E2', 'P2', 'Q2']) {
        expect(libro.celdas[celda]?.tipo, 'inlineStr', reason: celda);

        expect(libro.celdas[celda]?.valor.replaceAll('_x005F_', '_'), nombre, reason: celda);
      }
      expect(libro.hoja, isNot(contains('<f>')));
      expect(libro.hoja, isNot(contains(RegExp(r'(?<!_x005F)_x0041_'))));
    });
  }

  for (final (String caso, String texto, String esperado) in <(String, String, String)>[
    ('justo en el límite', 'a' * 32767, 'a' * 32767),
    ('uno más', '${'a' * 32767}b', 'a' * 32767),
    ('un emoji a caballo del límite', '${'a' * 32766}😀b', 'a' * 32766),

    ('con un & escapado', '&${'a' * 32765}zb', '&${'a' * 32765}z'),
    ('con un < escapado', '<${'a' * 32765}zb', '<${'a' * 32765}z'),
  ]) {
    test('un texto largo se recorta: $caso', () async {
      final _Libro libro = await _libroCon(<VentaExportada>[_venta(cliente: texto)]);

      final String valor = libro.celdas['E2']!.valor;
      expect(valor.length, esperado.length);
      expect(valor == esperado, isTrue);
    });
  }

  test('los textos tienen formato Texto, para que al reescribirlos no sean fórmula',
      () async {
    final _Libro libro = await _libroCon(<VentaExportada>[
      _venta(estado: EstadoDeFactura.anulada, motivo: '=1+1', cliente: '=1+1'),
    ]);
    final String lista = RegExp(r'<cellXfs count="(\d+)">(.*?)</cellXfs>')
        .firstMatch(libro.partes['xl/styles.xml']!)!
        .group(2)!;
    final List<String> formatos = <String>[
      for (final RegExpMatch m in RegExp(r'numFmtId="(\d+)"').allMatches(lista)) m.group(1)!,
    ];

    expect(libro.partes['xl/styles.xml'], contains('<cellXfs count="${formatos.length}">'));
    for (final String encabezado in <String>[
      'Número',
      'Código de cliente',
      'Cliente',
      'Estado',
      'Vendió',
      'Motivo de anulación',
    ]) {
      final _Celda celda = libro.celdas['${_columna(encabezado)}2']!;
      expect(formatos[celda.estilo], '49', reason: encabezado);
    }

    expect(formatos[libro.celdas['A1']!.estilo], '0');
    expect(formatos[libro.celdas['I2']!.estilo], '164');
  });

  test('los caracteres de control no llegan al XML', () async {
    final _Libro libro = await _libroCon(<VentaExportada>[
      _venta(cliente: 'Ana\u0000 \u0007Fic\tti\ncia\uFFFF'),
    ]);

    expect(libro.celdas['E2']?.valor, 'Ana Fic ti cia');
    expect(libro.hoja, isNot(contains(RegExp('[\u0000-\u001F\uFFFE\uFFFF]'))));
  });
}
