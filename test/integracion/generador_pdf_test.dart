import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/adaptadores/salida/pdf/generador_pdf_impreso.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';

import 'lector_de_pdf.dart';

final DateTime _ahora = DateTime.utc(2026, 8, 24, 15, 30);

/// El cliente tal como el núcleo se lo entrega al papel.
ClienteImpreso _impreso(String nombre, {int codigo = 7}) => ClienteImpreso.de(
      Cliente(
        id: 'id-que-el-papel-no-imprime',
        codigo: CodigoCliente(codigo),
        nombre: nombre,
        creadoEn: _ahora,
      ),
    );

const String _espanolCompleto = 'á é í ó ú Á É Í Ó Ú ñ Ñ ü Ü ¿ ¡ « » ° ₡';

/// Una anulación de la factura de [_factura], con el [motivo] que se pida.
Anulacion _anulacion(String motivo) => Anulacion(
      id: 'an-1',
      facturaId: 'f-1',
      usuarioId: 'u-1',
      motivo: MotivoDeAnulacion(motivo),
      fechaHora: _ahora,
      montoPorDevolver: null,
    );

Factura _factura({
  String? clienteId,
  int precioDelTenis = 30000,
  bool conDescuentoDeLinea = false,
  bool conDescuentoDelTotal = false,
  EstadoDeFactura estado = EstadoDeFactura.emitida,
  Anulacion? anulacion,
  DateTime? corregidaEn,
  List<LineaDocumento>? lineas,
  List<Pago> pagos = const <Pago>[],
}) =>
    Factura(
      id: 'f-1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8000),
      fechaHora: _ahora,
      diaContable: DiaContable.deEmision(_ahora),
      clienteId: clienteId,
      usuarioId: 'u-1',
      dispositivoId: 'd-1',
      lineas: lineas ?? <LineaDocumento>[
        LineaProducto(
          id: 'l-1',
          orden: 1,
          descripcion: 'Tenis',
          cantidad: 1,
          precioUnitario: Colones.de(precioDelTenis),
          descuento:
              conDescuentoDeLinea ? DescuentoPorcentaje(10) : const SinDescuento(),
          talla: '42',
          color: 'café',
          marca: 'adidas',
        ),
        LineaServicio(
          id: 'l-2',
          orden: 2,
          descripcion: 'Arreglo de ruedo',
          cantidad: 1,
          precioUnitario: Colones.de(10000),
          descuento: const SinDescuento(),
        ),
      ],
      descuentoTotal:
          conDescuentoDelTotal ? DescuentoPorcentaje(10) : const SinDescuento(),
      estado: estado,
      pagos: pagos,
      anulacion: anulacion,
      corregidaEn: corregidaEn,
    );

Cotizacion _cotizacion({DateTime? vence, List<LineaDocumento>? lineas}) => Cotizacion(
      id: 'c-1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: 8000),
      fechaHora: _ahora,
      clienteId: null,
      usuarioId: 'uuid-rafael',
      dispositivoId: 'uuid-computadora',
      lineas: lineas ?? <LineaDocumento>[
        LineaProducto(
          id: 'l-1',
          orden: 1,
          descripcion: 'Tenis',
          cantidad: 1,
          precioUnitario: Colones.de(30000),
          descuento: const SinDescuento(),
        ),
      ],
      descuentoTotal: const SinDescuento(),
      venceEl: Vencimiento.el(vence ?? DateTime.utc(2026, 8, 27, 15, 30), desde: _ahora),
      estado: EstadoDeCotizacion.vigente,
    );

/// [cuantas] líneas de ₡1 000, con su número en la descripción.
List<LineaDocumento> _lineas(int cuantas, {String descripcion = 'Artículo'}) => <LineaDocumento>[
      for (int i = 1; i <= cuantas; i++)
        LineaProducto(
          id: 'l-$i',
          orden: i,
          descripcion: '$descripcion $i.',
          cantidad: 1,
          precioUnitario: Colones.de(1000),
          descuento: const SinDescuento(),
        ),
    ];

Pago _sinpe(int monto, {int dias = 0}) => PagoElectronico(
      id: 'p-$monto-$dias',
      monto: Colones.de(monto),
      fechaHora: _ahora.add(Duration(days: dias)),
      canal: CanalElectronico.sinpe,
    );

/// El papel de una fiada de ₡40 000, o de [lineas], con lo pagado al vender y después.
Future<Uint8List> _fiada({
  List<Pago> alVender = const <Pago>[],
  List<Pago> despues = const <Pago>[],
  EstadoDeFactura estado = EstadoDeFactura.fiada,
  List<LineaDocumento>? lineas,
}) {
  final Factura factura = _factura(
    estado: estado,
    pagos: alVender,
    lineas: lineas,
    anulacion: estado == EstadoDeFactura.anulada ? _anulacion('Error') : null,
  );
  return GeneradorPdfImpreso().generar(
    factura,
    null,
    AbonosImpresos.de(
      factura,
      abonos: <Abono>[
        for (final Pago pago in despues)
          Abono(
            pago: pago,
            cuentaId: 'cta',
            diaContable: DiaContable.deEmision(pago.fechaHora),
            usuarioId: 'u-1',
          ),
      ],
      al: DateTime(2026, 12, 26, 9, 5),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('la tipografía cubre lo que el documento necesita', () {
    late TtfParser regular;
    late TtfParser negrita;

    setUpAll(() async {
      regular = TtfParser(await rootBundle.load('assets/tipografias/NotoSans-Regular.ttf'));
      negrita = TtfParser(await rootBundle.load('assets/tipografias/NotoSans-Bold.ttf'));
    });

    test('el símbolo del colón está en la tabla cmap de los dos pesos', () {
      const int colon = 0x20A1;

      expect(
        regular.charToGlyphIndexMap.containsKey(colon),
        isTrue,
        reason: 'Noto Sans Regular no cubre ₡. Todos los importes del PDF saldrían con un '
            'cuadro. Ninguna de las catorce fuentes base del '
            'formato PDF lo trae, y el Roboto de la caché de Flutter tampoco.',
      );
      expect(negrita.charToGlyphIndexMap.containsKey(colon), isTrue);
    });

    test('el español completo está cubierto, carácter por carácter', () {
      final List<String> faltantes = <String>[];

      for (final int punto in _espanolCompleto.runes) {
        if (punto == 0x20) {
          continue;
        }
        if (!regular.charToGlyphIndexMap.containsKey(punto)) {
          faltantes.add(String.fromCharCode(punto));
        }
      }

      expect(
        faltantes,
        isEmpty,
        reason: 'La tipografía no cubre: ${faltantes.join(' ')}. Esos caracteres saldrían '
            'como cuadros en el documento que recibe el cliente.',
      );
    });
  });

  group('el PDF que produce', () {
    late GeneradorPdfImpreso generador;

    setUp(() => generador = GeneradorPdfImpreso());

    test('es un PDF válido y con contenido', () async {
      final Uint8List bytes = await generador.generar(_factura(), null, null);

      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(
        bytes.length,
        greaterThan(20000),
        reason: 'Un PDF con la tipografía empotrada y el logotipo pesa decenas de miles de '
            'bytes. Uno mucho más chico sería uno sin fuente o sin imagen.',
      );
    });

    test('lleva la tipografía empotrada y no una fuente base', () async {
      final Uint8List bytes = await generador.generar(_factura(), null, null);
      final String crudo = String.fromCharCodes(bytes);

      expect(
        crudo,
        contains('NotoSans'),
        reason: 'La fuente tiene que ir adentro del PDF. Si el visor la sustituye por una '
            'base, el ₡ vuelve a ser un cuadro.',
      );
      expect(crudo, isNot(contains('/BaseFont /Helvetica')));
    });

    test('una factura con un importe más largo produce un documento más pesado', () async {
      final Uint8List corto = await generador.generar(_factura(), null, null);
      final Uint8List largo = await generador.generar(_factura(precioDelTenis: 1234567), null, null);

      expect(
        largo.length,
        greaterThan(corto.length),
        reason: 'Si el documento pesa igual con un importe de siete dígitos que con uno de '
            'cinco, el generador no está imprimiendo lo que se le pasa.',
      );
    });

    test('una línea con descuento agrega la columna al papel', () async {
      final Uint8List sin = await generador.generar(_factura(), null, null);
      final Uint8List con = await generador.generar(_factura(conDescuentoDeLinea: true), null, null);

      expect(
        con.length,
        greaterThan(sin.length),
        reason: 'Con una línea rebajada el cuadro gana una columna y una celda. Si pesara '
            'igual, el desglose no estaría llegando al papel.',
      );
    });

    test('el descuento del total agrega su renglón', () async {
      final Uint8List sin = await generador.generar(_factura(), null, null);
      final Uint8List con = await generador.generar(_factura(conDescuentoDelTotal: true), null, null);

      expect(con.length, greaterThan(sin.length));
    });

    test('sin descuentos el papel no cambió', () async {
      final Uint8List bytes = await generador.generar(_factura(), null, null);

      expect(
        bytes.length,

        41229,
        reason: 'El papel sin descuentos tiene que pesar lo mismo que antes de la historia: la '
            'mayoría de las ventas no lleva rebaja y su documento no tenía por qué cambiar. '
            'Si esto falla por un cambio deliberado de tipografía o de logotipo, se vuelve a '
            'medir y se actualiza la cifra con el motivo al lado.',
      );
    });

    test('una anulada pesa más que la misma factura emitida', () async {
      final Uint8List emitida = await generador.generar(_factura(), null, null);
      final Uint8List anulada = await generador.generar(
        _factura(estado: EstadoDeFactura.anulada, anulacion: _anulacion('Se registró dos veces')),
        null,
        null,
      );

      expect(
        anulada.length,
        greaterThan(emitida.length),
        reason: 'Si la anulada pesa igual que la emitida, el papel no dice que está anulada.',
      );
    });

    test('el motivo no llega al papel: dos motivos distintos pesan lo mismo', () async {
      final Uint8List corto = await generador.generar(
        _factura(estado: EstadoDeFactura.anulada, anulacion: _anulacion('Error')),
        null,
        null,
      );
      final Uint8List largo = await generador.generar(
        _factura(
          estado: EstadoDeFactura.anulada,
          anulacion: _anulacion('El cliente devolvió toda la mercadería porque no era su talla'),
        ),
        null,
        null,
      );

      expect(largo.length, corto.length, reason: 'El motivo es para Rafael, no para su cliente.');
    });

    test('el día contable se escribe como la fecha de arriba, y no como se guarda', () async {
      final Uint8List pdf = await generador.generar(_factura(), null, null);
      final DiaContable dia = DiaContable.deEmision(_ahora);
      String dos(int v) => v.toString().padLeft(2, '0');

      expect(dice(pdf, 'Día contable: ${dos(dia.dia)}/${dos(dia.mes)}/${dia.anio}'), isTrue);
      expect(dice(pdf, dia.texto), isFalse);
    });

    test('una corregida dice «Corregida el» con la fecha de la corrección',
        () async {
      final DateTime corregidaEn = DateTime(2026, 11, 3, 12);

      final Uint8List sin = await generador.generar(_factura(), null, null);
      final Uint8List corregida =
          await generador.generar(_factura(corregidaEn: corregidaEn), null, null);

      expect(dice(corregida, 'Corregida el 03/11/2026'), isTrue);

      expect(dice(sin, 'Corregida'), isFalse);
      expect(dice(sin, 'F-'), isTrue);
    });

    test('una anulada que se había corregido lleva las dos marcas', () async {
      final Anulacion anulacion = _anulacion('Error');
      final Uint8List anulada = await generador.generar(
        _factura(estado: EstadoDeFactura.anulada, anulacion: anulacion),
        null,
        null,
      );
      final Uint8List corregidaYAnulada = await generador.generar(
        _factura(estado: EstadoDeFactura.anulada, anulacion: anulacion, corregidaEn: _ahora),
        null,
        null,
      );

      expect(corregidaYAnulada.length, greaterThan(anulada.length));
    });

    test('con cliente y sin cliente dan bytes distintos', () async {
      final Uint8List sin = await generador.generar(_factura(), null, null);
      final Uint8List con = await generador.generar(
        _factura(clienteId: 'id-de-ana'),
        _impreso('Ana Pérez'),
        null,
      );

      expect(sin, isNot(equals(con)));
      expect(
        con.length,
        greaterThan(sin.length),
        reason: 'El documento con cliente lleva una línea más. Si pesara igual o menos, el '
            'bloque de cliente no se estaría dibujando.',
      );
    });

    test('el nombre llega al papel: dos nombres de distinto largo pesan distinto', () async {
      final Uint8List corto = await generador.generar(
        _factura(clienteId: 'id-del-cliente'),
        _impreso('Ana'),
        null,
      );
      final Uint8List largo = await generador.generar(
        _factura(clienteId: 'id-del-cliente'),
        _impreso('Ana María Rodríguez Solano'),
        null,
      );

      expect(
        largo.length,
        greaterThan(corto.length),
        reason: 'Con dos nombres de distinto largo, el papel del más largo tiene que pesar más. Si '
            'pesan igual, el bloque de cliente no está imprimiendo el nombre.',
      );
    });

    test('el identificador del cliente no llega al papel: dos clienteId pesan lo mismo',
        () async {
      final Uint8List corto = await generador.generar(
        _factura(clienteId: 'x'),
        _impreso('Ana Pérez'),
        null,
      );
      final Uint8List largo = await generador.generar(
        _factura(clienteId: '6f1c2a9e-3b7d-4e8f-a1c5-9d2e7b4f0a36'),
        _impreso('Ana Pérez'),
        null,
      );

      expect(
        largo.length,
        corto.length,
        reason: 'El mismo cliente con dos identificadores de distinto largo tiene que pesar igual. '
            'Si pesa distinto, el papel está imprimiendo el UUID de la decisión.',
      );
    });

    test('generar dos veces la misma factura no falla ni depende del orden', () async {
      final Uint8List primera = await generador.generar(_factura(), null, null);
      final Uint8List segunda = await generador.generar(_factura(), null, null);

      expect(primera.length, closeTo(segunda.length, 200));
    });

    test('los recursos se leen una sola vez, no en cada emisión', () async {
      expect(generador.vecesQueSeLeyeronLosRecursos, 0);

      await generador.generar(_factura(), null, null);
      expect(generador.vecesQueSeLeyeronLosRecursos, 1);

      await generador.generar(_factura(precioDelTenis: 45000), null, null);
      await generador.generar(_factura(clienteId: 'id-de-ana'), _impreso('Ana Pérez'), null);

      expect(
        generador.vecesQueSeLeyeronLosRecursos,
        1,
        reason: 'Las fuentes y el logotipo se leen una vez y se reutilizan. Si este número '
            'crece con las emisiones, cada factura estaría releyendo dos .ttf y un PNG de '
            '1024 x 1024 dentro del presupuesto de tres segundos del requisito no funcional.',
      );
    });
  });

  group('la cotización se distingue de una factura', () {
    late GeneradorPdfImpreso generador;

    setUp(() => generador = GeneradorPdfImpreso());

    test('el título del PDF dice el número con su prefijo C', () async {
      final Uint8List bytes = await generador.generar(_cotizacion(), null, null);

      expect(String.fromCharCodes(bytes), contains('C-8000'));
    });

    test('el papel de una cotización pesa lo que tiene que pesar', () async {
      final Uint8List bytes = await generador.generar(_cotizacion(), null, null);

      expect(
        bytes.length,

        41325,
        reason: 'El papel de una cotización lleva el renglón de la vigencia y NO lleva el del '
            'día contable. Si esta cifra baja, lo más probable es que la vigencia haya dejado '
            'de imprimirse. Si cambia por un cambio deliberado de tipografía, de logotipo o de '
            'la redacción del renglón, se vuelve a medir y se actualiza con el motivo al lado.',
      );
    });

    test('y pesa distinto que el de una factura con el mismo contenido', () async {
      final Uint8List deFactura = await generador.generar(_factura(), null, null);
      final Uint8List deCotizacion = await generador.generar(_cotizacion(), null, null);

      expect(
        deCotizacion.length,
        isNot(deFactura.length),
        reason: 'Si pesaran igual, el papel no distinguiría una cotización de una venta '
            'registrada, que es literalmente lo que el requisito pide.',
      );
    });
  });

  group('los abonos y el saldo', () {
    test('cada abono con su fecha, su forma y su monto, el total abonado y el saldo', () async {
      final Uint8List pdf = await _fiada(
        alVender: <Pago>[_sinpe(15000)],
        despues: <Pago>[_sinpe(2000, dias: 3)],
      );

      expect(dice(pdf, 'Total ₡40 000 Abonos anteriores'), isTrue);
      expect(dice(pdf, '24/08/2026 SINPE Móvil ₡15 000'), isTrue);
      expect(dice(pdf, 'ESTE ABONO ₡2 000'), isTrue);

      expect(dice(pdf, 'SINPE Móvil ₡2 000'), isFalse);
      expect(dice(pdf, 'Abono 2 · 27/08/2026 · SINPE Móvil Total abonado ₡17 000'), isTrue);
      expect(dice(pdf, 'SALDO PENDIENTE ₡23 000'), isTrue);
      expect(dice(pdf, 'Al 26/12/2026 09:05'), isTrue);
      expect(dice(pdf, 'Cancelada'), isFalse);
      expect(dice(pdf, 'Página'), isFalse);

      expect(flujosDe(pdf).any((String f) => f.contains(' 15 Tf')), isFalse);
      expect(flujosDe(pdf).any((String f) => f.contains(' 17 Tf')), isTrue);
    });

    test('sin nada pagado dice cero abonado y el saldo completo', () async {
      final Uint8List pdf = await _fiada();

      expect(dice(pdf, 'Total ₡40 000 Abonos a esta factura'), isTrue);
      expect(dice(pdf, 'Total abonado ₡0'), isTrue);
      expect(dice(pdf, 'ESTE ABONO'), isFalse);
      expect(dice(pdf, 'SALDO PENDIENTE ₡40 000'), isTrue);
    });

    test('el primer abono sale solo, sin una lista vacía de otros', () async {
      final Uint8List pdf = await _fiada(despues: <Pago>[_sinpe(2000, dias: 3)]);

      expect(dice(pdf, 'Total ₡40 000 ESTE ABONO ₡2 000'), isTrue);
      expect(dice(pdf, 'Abono 1 · 27/08/2026'), isTrue);
      expect(dice(pdf, 'Abonos'), isFalse);
      expect(dice(pdf, 'SALDO PENDIENTE ₡38 000'), isTrue);
    });

    test('terminada de pagar dice que no tiene saldo', () async {
      final Uint8List pdf = await _fiada(
        estado: EstadoDeFactura.pagada,
        alVender: <Pago>[_sinpe(15000)],
        despues: <Pago>[_sinpe(25000, dias: 3)],
      );

      expect(dice(pdf, 'Total abonado ₡40 000'), isTrue);
      expect(dice(pdf, 'Cancelada, sin saldo pendiente'), isTrue);
      expect(dice(pdf, 'SALDO'), isFalse);
      expect(dice(pdf, 'Pagado de más'), isFalse);
    });

    test('la anulada no dice abonos ni saldo', () async {
      final Uint8List pdf = await _fiada(
        estado: EstadoDeFactura.anulada,
        despues: <Pago>[_sinpe(15000)],
      );

      expect(dice(pdf, 'ANULADA'), isTrue);
      expect(dice(pdf, 'bono'), isFalse);
      expect(dice(pdf, 'SALDO'), isFalse);
    });

    test('pagada de más lo dice, para que la suma cierre', () async {
      final Uint8List pdf = await _fiada(
        estado: EstadoDeFactura.pagada,
        despues: <Pago>[_sinpe(40000), _sinpe(5000, dias: 1)],
      );

      expect(dice(pdf, 'Total abonado ₡45 000 Pagado de más ₡5 000'), isTrue);
      expect(dice(pdf, 'Cancelada, sin saldo pendiente'), isTrue);
    });
  });

  group('el papel usa las páginas que necesite', () {
    test('con 45 líneas salen todas, el total y el saldo, en dos páginas', () async {
      final Uint8List pdf = await _fiada(lineas: _lineas(45), alVender: <Pago>[_sinpe(5000)]);

      for (int i = 1; i <= 45; i++) {
        expect(dice(pdf, 'Artículo $i.'), isTrue, reason: 'Falta la línea $i.');
      }
      expect(dice(pdf, 'Total ₡45 000'), isTrue);
      expect(dice(pdf, 'SALDO PENDIENTE ₡40 000'), isTrue);
      expect(dice(pdf, 'Página 1 de 2'), isTrue);
      expect(dice(pdf, 'Página 2 de 2'), isTrue);
    });

    test('con 60 abonos salen todos', () async {
      final Uint8List pdf = await _fiada(
        lineas: _lineas(61),
        despues: <Pago>[for (int i = 1; i <= 60; i++) _sinpe(500 + i, dias: i)],
      );

      for (int i = 1; i < 60; i++) {
        expect(dice(pdf, 'SINPE Móvil ₡${500 + i}'), isTrue, reason: 'Falta el abono $i.');
      }
      expect(dice(pdf, 'ESTE ABONO ₡560'), isTrue);
      expect(dice(pdf, 'Abono 60 ·'), isTrue);
      expect(dice(pdf, 'Total abonado ₡31 830'), isTrue);
      expect(dice(pdf, 'SALDO PENDIENTE ₡29 170'), isTrue);
    });

    test('con cualquier cantidad de líneas salen el total y el saldo', () async {
      for (int cuantas = 15; cuantas <= 40; cuantas++) {
        final Uint8List pdf = await _fiada(lineas: _lineas(cuantas));

        expect(dice(pdf, 'Total ₡$cuantas 000'), isTrue, reason: '$cuantas');

        expect(
          hojasQueDicen(
            pdf,
            <String>['Abonos a esta factura', 'Total abonado ₡0', 'SALDO PENDIENTE ₡$cuantas 000'],
          ),
          1,
          reason: '$cuantas',
        );
      }
    });

    test('pocos abonos no se parten, y con muchos el saldo va con su total', () async {
      for (int lineas = 10; lineas <= 27; lineas++) {
        final Uint8List pdf = await _fiada(
          lineas: _lineas(lineas),
          despues: <Pago>[for (int i = 1; i <= 5; i++) _sinpe(500 + i, dias: i)],
        );
        expect(
          hojasQueDicen(
            pdf,
            <String>['Abonos anteriores', '₡501', '₡504', 'ESTE ABONO ₡505', 'SALDO PENDIENTE'],
          ),
          1,
          reason: '$lineas líneas',
        );

        final Uint8List conMuchos = await _fiada(
          lineas: _lineas(lineas),
          despues: <Pago>[for (int i = 1; i <= 15; i++) _sinpe(500 + i, dias: i)],
        );
        expect(
          hojasQueDicen(conMuchos, <String>['Abonos anteriores', '₡501', '₡505']),
          1,
          reason: '$lineas líneas',
        );
      }
      for (int abonos = 15; abonos <= 45; abonos++) {
        final Uint8List pdf = await _fiada(
          lineas: _lineas(30),
          despues: <Pago>[for (int i = 1; i <= abonos; i++) _sinpe(500 + i, dias: i)],
        );
        expect(
            hojasQueDicen(
                pdf, <String>['ESTE ABONO', 'Total abonado', 'SALDO PENDIENTE', 'Al 26/12/2026']),
            1,
            reason: '$abonos abonos');
      }
    });

    test('los títulos del cuadro se repiten en cada hoja', () async {
      final Uint8List pdf = await _fiada(
        lineas: _lineas(60),
        despues: <Pago>[for (int i = 1; i <= 40; i++) _sinpe(500 + i, dias: i)],
      );

      expect(hojasQueDicen(pdf, <String>['Detalle', 'Artículo']), 3);
      expect(hojasQueDicen(pdf, <String>['Abonos anteriores', 'SINPE']), 2);
    });

    test('una cotización larga también dice todo', () async {
      final Uint8List pdf =
          await GeneradorPdfImpreso().generar(_cotizacion(lineas: _lineas(45)), null, null);

      expect(dice(pdf, 'Artículo 45.'), isTrue);
      expect(dice(pdf, 'Total ₡45 000'), isTrue);
      expect(dice(pdf, 'Este precio se respeta hasta el'), isTrue);
      expect(dice(pdf, 'Página 2 de 2'), isTrue);
    });

    test('una descripción enorme se recorta y el papel sale', () async {
      final Uint8List pdf = await GeneradorPdfImpreso().generar(
        _factura(
          clienteId: 'x',
          lineas: _lineas(2, descripcion: List<String>.filled(3000, 'palabra').join(' ')),
        ),
        _impreso(List<String>.filled(3000, 'nombre').join(' ')),
        null,
      );

      expect(dice(pdf, 'Total ₡2 000'), isTrue);

      expect(dice(pdf, '…'), isTrue);
    }, timeout: const Timeout(Duration(seconds: 30)));

    test('ni con una palabra larguísima y sin espacios se queda pegado', () async {
      final Stopwatch reloj = Stopwatch()..start();
      final Uint8List pdf = await GeneradorPdfImpreso().generar(
        _factura(clienteId: 'x', lineas: _lineas(3, descripcion: 'x' * 200000)),
        _impreso('n' * 200000),
        null,
      );

      expect(dice(pdf, 'Total ₡3 000'), isTrue);
      expect(reloj.elapsed, lessThan(const Duration(seconds: 10)));
    }, timeout: const Timeout(Duration(minutes: 3)));
  });
}
