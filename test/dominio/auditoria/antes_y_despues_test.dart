import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/auditoria/correccion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/diferencias.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/lector_de_valores.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_envio.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final DateTime _hora = DateTime.utc(2026, 12, 1);

LineaProducto _producto({
  String descripcion = 'Tenis',
  int cantidad = 1,
  int precio = 10000,
  Descuento descuento = const SinDescuento(),
  String? talla,
  String? color,
  String? marca,
  String? detalle,
}) =>
    LineaProducto(
      id: 'l',
      orden: 1,
      descripcion: descripcion,
      cantidad: cantidad,
      precioUnitario: Colones.de(precio),
      descuento: descuento,
      talla: talla,
      color: color,
      marca: marca,
      detalle: detalle,
    );

LineaServicio _servicio({Descuento descuento = const SinDescuento()}) => LineaServicio(
      id: 'l',
      orden: 1,
      descripcion: 'Arreglo de ruedo',
      cantidad: 3,
      precioUnitario: Colones.de(2000),
      descuento: descuento,
    );

LineaEnvio _envio({int monto = 1500, Descuento descuento = const SinDescuento()}) =>
    LineaEnvio(id: 'l', orden: 1, monto: Colones.de(monto), descuento: descuento);

PagoEfectivo _efectivo(int monto, {int? entregado}) => PagoEfectivo(
      id: 'p',
      monto: Colones.de(monto),
      fechaHora: _hora,
      efectivoEntregado: Colones.de(entregado ?? monto),
    );

PagoElectronico _electronico(
  int monto, {
  CanalElectronico canal = CanalElectronico.sinpe,
  String? referencia,
}) =>
    PagoElectronico(
      id: 'p',
      monto: Colones.de(monto),
      fechaHora: _hora,
      canal: canal,
      referencia: referencia,
    );

String _valores({
  List<LineaDocumento>? lineas,
  Descuento descuento = const SinDescuento(),
  int total = 10000,
  List<Pago>? pagos,
  int deuda = 0,
  String? cliente = 'C-0007',
}) =>
    valoresDeFactura(
      lineas: lineas ?? <LineaDocumento>[_producto()],
      descuentoTotal: descuento,
      total: Colones.de(total),
      pagos: pagos ?? <Pago>[_efectivo(10000)],
      deuda: Colones.de(deuda),
      codigoDeCliente: cliente,
    );

DescuentoAsentado _rebaja(Descuento descuento, int monto) =>
    (descuento: descuento, monto: Colones.de(monto));

/// Lo que cambió, en una frase por cosa.
List<String> _dicho(List<Diferencia>? diferencias) => <String>[
      for (final Diferencia una in diferencias!)
        switch (una) {
          CambioElCliente(:final String? antes, :final String? despues) => 'cliente $antes → $despues',
          LineaAgregada(:final LineaAsentada linea) => 'agregada ${_linea(linea)}',
          LineaQuitada(:final LineaAsentada linea) => 'quitada ${_linea(linea)}',
          LineaCambiada(:final LineaAsentada antes, :final LineaAsentada despues) =>
            'cambiada ${_linea(antes)} → ${_linea(despues)}',
          CambioElOrdenDeLasLineas() => 'otro orden',
          CambioElDescuento(:final DescuentoAsentado? antes, :final DescuentoAsentado? despues) =>
            'descuento ${antes?.monto} → ${despues?.monto}',
          CambioElTotal(:final Colones antes, :final Colones despues) => 'total $antes → $despues',
          CambiaronLosPagos(
            :final List<PagoAsentado> antes,
            :final List<PagoAsentado> despues
          ) =>
            'pagos ${antes.map(_pago).join('+')} → ${despues.map(_pago).join('+')}',
          CambioLaDeuda(:final Colones antes, :final Colones despues) => 'deuda $antes → $despues',
        },
    ];

String _linea(LineaAsentada linea) =>
    <Object?>[linea.descripcion, ?linea.talla, linea.precio.monto].join(' ');

String _pago(PagoAsentado pago) => '${pago.forma.name} ${pago.monto.monto}';

void main() {
  group('ida y vuelta con lo que se escribe', () {
    FacturaAsentada leida(String texto) {
      final FacturaAsentada? factura = leerValoresDeFactura(texto);
      expect(factura, isNotNull, reason: 'No se leyó $texto');
      return factura!;
    }

    test('cada clase de línea, con todo lo que puede llevar y con nada', () {
      final FacturaAsentada factura = leida(_valores(lineas: <LineaDocumento>[
        _producto(
          cantidad: 2,
          descuento: DescuentoPorcentaje(10),
          talla: '38',
          color: 'Negro',
          marca: 'Pompeya',
          detalle: 'De cuero',
        ),
        _producto(descripcion: 'Bolso'),
        _servicio(descuento: DescuentoMonto(500)),
        _envio(),
      ]));

      expect(factura.lineas, <LineaAsentada>[
        (
          tipo: 'PRODUCTO',
          descripcion: 'Tenis',
          talla: '38',
          color: 'Negro',
          marca: 'Pompeya',
          detalle: 'De cuero',
          cantidad: 2,
          precio: Colones.de(10000),
          descuento: _rebaja(DescuentoPorcentaje(10), 2000),
          subtotal: Colones.de(18000),
        ),
        (
          tipo: 'PRODUCTO',
          descripcion: 'Bolso',
          talla: null,
          color: null,
          marca: null,
          detalle: null,
          cantidad: 1,
          precio: Colones.de(10000),
          descuento: null,
          subtotal: Colones.de(10000),
        ),
        (
          tipo: 'SERVICIO',
          descripcion: 'Arreglo de ruedo',
          talla: null,
          color: null,
          marca: null,
          detalle: null,
          cantidad: 3,
          precio: Colones.de(2000),
          descuento: _rebaja(DescuentoMonto(500), 500),
          subtotal: Colones.de(5500),
        ),
        (
          tipo: 'ENVIO',
          descripcion: _envio().descripcion,
          talla: null,
          color: null,
          marca: null,
          detalle: null,
          cantidad: 1,
          precio: Colones.de(1500),
          descuento: null,
          subtotal: Colones.de(1500),
        ),
      ]);
    });

    test('cada forma de pago, con referencia y sin ella', () {
      final FacturaAsentada factura = leida(_valores(pagos: <Pago>[
        _efectivo(5000, entregado: 10000),
        _electronico(2000, referencia: '998877'),
        _electronico(3000, canal: CanalElectronico.transferencia),
      ]));

      expect(factura.pagos, <PagoAsentado>[
        (
          forma: FormaDePago.efectivo,
          monto: Colones.de(5000),
          entregado: Colones.de(10000),
          referencia: null,
        ),
        (
          forma: FormaDePago.sinpe,
          monto: Colones.de(2000),
          entregado: null,
          referencia: '998877',
        ),
        (
          forma: FormaDePago.transferencia,
          monto: Colones.de(3000),
          entregado: null,
          referencia: null,
        ),
      ]);
    });

    test('cliente, descuento, total y deuda, y también cuando no hay ninguno', () {
      final FacturaAsentada con = leida(
        _valores(descuento: DescuentoPorcentaje(25), total: 7500, deuda: 3000),
      );
      expect(con.codigoDeCliente, 'C-0007');
      expect(con.descuento, _rebaja(DescuentoPorcentaje(25), 2500));
      expect(con.total, Colones.de(7500));
      expect(con.deuda, Colones.de(3000));

      final FacturaAsentada sin = leida(_valores(cliente: null, pagos: <Pago>[]));
      expect(sin.codigoDeCliente, isNull);
      expect(sin.descuento, isNull);
      expect(sin.pagos, isEmpty);
      expect(sin.deuda, Colones.cero);
    });

    test('lo que se escribe son estos datos: si aparece otro, el lector también lo tiene que leer', () {
      final String fuente =
          File('lib/nucleo/dominio/auditoria/correccion.dart').readAsStringSync();
      final String desdeAhi = fuente.substring(fuente.indexOf('String valoresDeFactura({'));

      expect(
        RegExp(r"'(\w+)':").allMatches(desdeAhi).map((RegExpMatch m) => m.group(1)).toSet(),
        <String>{
          'cliente', 'lineas', 'total', 'pagos', 'deuda',
          'tipo', 'descripcion', 'talla', 'color', 'marca', 'detalle', 'cantidad', 'precio', 'subtotal',
          'descuento', 'valor', 'monto',
          'forma', 'entregado', 'referencia',
        },
        reason: 'Cambió lo que `valoresDeFactura` escribe. Hay que sumarlo a `lector_de_valores.dart` y a '
            '`diferencias.dart`, y seguir leyendo lo que ya está guardado sin él.',
      );
    });
  });

  group('lo que no se puede leer no lanza', () {
    Map<String, dynamic> bueno() => jsonDecode(_valores(
          lineas: <LineaDocumento>[_producto(descuento: DescuentoPorcentaje(10), talla: '38')],
          descuento: DescuentoMonto(100),
          pagos: <Pago>[_efectivo(9900), _electronico(100, referencia: '1')],
        )) as Map<String, dynamic>;

    void esIlegible(String? texto, {String? porque}) {
      expect(leerValoresDeFactura(texto), isNull, reason: porque ?? '$texto');
      expect(diferenciasEntre(texto, _valores()), isNull, reason: porque ?? '$texto');
      expect(diferenciasEntre(_valores(), texto), isNull, reason: porque ?? '$texto');
    }

    test('vacío, roto, o de otra forma', () {
      expect(leerValoresDeFactura(jsonEncode(bueno())), isNotNull);
      for (final String? texto in <String?>[
        null,
        '',
        ' ',
        'antes',
        '{',
        'null',
        '7',
        '[]',
        '{}',
        '"x"',
        _valores().substring(0, 100),
        '${_valores()}x',
      ]) {
        esIlegible(texto);
      }
    });

    test('cada dato ausente, de otro tipo, en negativo o de más', () {
      int probados = 0;
      void recorrer(String ruta, Map<String, dynamic> Function(Map<String, dynamic>) donde) {
        void roto(String porque, void Function(Map<String, dynamic>) romper) {
          final Map<String, dynamic> todo = bueno();
          romper(donde(todo));
          esIlegible(jsonEncode(todo), porque: '$ruta$porque');
          probados++;
        }

        for (final String clave in donde(bueno()).keys) {
          for (final Object otro in <Object>[true, -1, 1.5, <Object>['x'], <String, Object>{'x': 1}]) {
            roto('$clave = $otro', (Map<String, dynamic> m) => m[clave] = otro);
          }

          if (!<String>['talla', 'descuento', 'entregado', 'referencia'].contains(clave)) {
            roto('sin $clave', (Map<String, dynamic> m) => m.remove(clave));
          }
        }
        roto('deMas', (Map<String, dynamic> m) => m['deMas'] = null);
      }

      Map<String, dynamic> dentro(Object? lista, int i) =>
          (lista! as List<dynamic>)[i] as Map<String, dynamic>;
      recorrer('', (Map<String, dynamic> m) => m);
      recorrer('descuento.', (Map<String, dynamic> m) => m['descuento'] as Map<String, dynamic>);
      recorrer('linea.', (Map<String, dynamic> m) => dentro(m['lineas'], 0));
      recorrer(
        'linea.descuento.',
        (Map<String, dynamic> m) =>
            dentro(m['lineas'], 0)['descuento'] as Map<String, dynamic>,
      );
      recorrer('pago.', (Map<String, dynamic> m) => dentro(m['pagos'], 0));
      recorrer('pago electrónico.', (Map<String, dynamic> m) => dentro(m['pagos'], 1));
      expect(probados, greaterThan(150));
    });

    test('una forma de pago o un descuento que no existen', () {
      esIlegible(_valores().replaceAll('EFECTIVO', 'CHEQUE'));
      esIlegible(_valores(descuento: DescuentoMonto(5)).replaceAll('MONTO', 'OTRO'));
      esIlegible(_valores(descuento: DescuentoPorcentaje(90)).replaceAll(':90', ':900'));
    });

    test('enorme', () {
      final Stopwatch reloj = Stopwatch()..start();
      esIlegible('x' * 5000000, porque: 'cinco millones de equis');
      esIlegible('[' * 3000000, porque: 'tres millones de corchetes');
      final List<LineaDocumento> lineas = List<LineaDocumento>.filled(20000, _producto());
      expect(
        _dicho(diferenciasEntre(
          _valores(lineas: lineas),
          _valores(lineas: <LineaDocumento>[_envio(), ...lineas]),
        )),
        <String>['agregada ${_envio().descripcion} 1500'],
      );
      expect(reloj.elapsed, lessThan(const Duration(seconds: 10)));
    });
  });

  group('solo sale lo que cambió', () {
    List<String> entre(String antes, String despues) => _dicho(diferenciasEntre(antes, despues));

    test('lo mismo no dice nada', () {
      expect(entre(_valores(), _valores()), isEmpty);
    });

    test('el cliente: otro, ninguno, o uno donde no había', () {
      expect(entre(_valores(), _valores(cliente: 'C-0008')), <String>['cliente C-0007 → C-0008']);
      expect(entre(_valores(), _valores(cliente: null)), <String>['cliente C-0007 → null']);
      expect(entre(_valores(cliente: null), _valores()), <String>['cliente null → C-0007']);
    });

    test('el total y la deuda', () {
      expect(entre(_valores(), _valores(total: 9000)), <String>['total ₡10 000 → ₡9 000']);
      expect(entre(_valores(), _valores(deuda: 2000)), <String>['deuda ₡0 → ₡2 000']);
    });

    test('el descuento: puesto, quitado, o de otra clase con el mismo monto', () {
      final String fijo = _valores(descuento: DescuentoMonto(1000));
      expect(entre(_valores(), fijo), <String>['descuento null → ₡1 000']);
      expect(entre(fijo, _valores()), <String>['descuento ₡1 000 → null']);
      expect(entre(fijo, _valores(descuento: DescuentoPorcentaje(10))),
          <String>['descuento ₡1 000 → ₡1 000']);
    });

    test('el mismo total cobrado de otra forma, o con otra referencia', () {
      expect(
        entre(_valores(), _valores(pagos: <Pago>[_electronico(4000), _efectivo(6000)])),
        <String>['pagos efectivo 10000 → sinpe 4000+efectivo 6000'],
      );
      expect(
        entre(_valores(pagos: <Pago>[_electronico(10000, referencia: '1')]),
            _valores(pagos: <Pago>[_electronico(10000, referencia: '2')])),
        <String>['pagos sinpe 10000 → sinpe 10000'],
      );
      expect(
        entre(_valores(), _valores(pagos: <Pago>[_efectivo(10000, entregado: 20000)])),
        <String>['pagos efectivo 10000 → efectivo 10000'],
      );
    });

    test('una línea agregada, una quitada y una cambiada', () {
      final LineaProducto bolso = _producto(descripcion: 'Bolso', precio: 5000);
      expect(
        entre(
          _valores(lineas: <LineaDocumento>[_producto(), bolso]),
          _valores(lineas: <LineaDocumento>[_envio(), _producto(precio: 12000)]),
        ),
        <String>[
          'cambiada Tenis 10000 → Tenis 12000',
          'quitada Bolso 5000',
          'agregada ${_envio().descripcion} 1500',
        ],
      );
    });

    test('cada dato de una línea cuenta', () {
      for (final LineaProducto otra in <LineaProducto>[
        _producto(cantidad: 2),
        _producto(precio: 1),
        _producto(descuento: DescuentoMonto(1)),
        _producto(talla: 'M'),
        _producto(color: 'Rojo'),
        _producto(marca: 'Otra'),
        _producto(detalle: 'Usado'),
      ]) {
        final List<Diferencia> diferencias = diferenciasEntre(
          _valores(),
          _valores(lineas: <LineaDocumento>[otra]),
        )!;
        expect(diferencias.single, isA<LineaCambiada>(), reason: '$otra');
      }
    });

    test('con el mismo nombre se empareja la misma talla, y no la primera que aparezca', () {
      LineaProducto camisa(String talla, int precio) =>
          _producto(descripcion: 'Camisa', talla: talla, precio: precio);

      expect(
        entre(
          _valores(lineas: <LineaDocumento>[camisa('M', 1000), camisa('L', 1000)]),
          _valores(lineas: <LineaDocumento>[camisa('L', 1000), camisa('M', 1200)]),
        ),
        <String>['cambiada Camisa M 1000 → Camisa M 1200'],
      );

      expect(
        entre(
          _valores(lineas: <LineaDocumento>[camisa('M', 1000), camisa('L', 1000)]),
          _valores(lineas: <LineaDocumento>[camisa('L', 1300), camisa('M', 1200)]),
        ),
        <String>['cambiada Camisa M 1000 → Camisa M 1200', 'cambiada Camisa L 1000 → Camisa L 1300'],
      );
    });

    test('dos líneas iguales y se quita una', () {
      expect(
        entre(
          _valores(lineas: <LineaDocumento>[_producto(), _producto()]),
          _valores(lineas: <LineaDocumento>[_producto()]),
        ),
        <String>['quitada Tenis 10000'],
      );
    });

    test('las mismas líneas en otro orden', () {
      expect(
        entre(
          _valores(lineas: <LineaDocumento>[_producto(), _envio()]),
          _valores(lineas: <LineaDocumento>[_envio(), _producto()]),
        ),
        <String>['otro orden'],
      );
    });

    test('si los valores son distintos siempre dice algo, y si son iguales nunca', () {
      final Random azar = Random(30);
      T una<T>(List<T> de) => de[azar.nextInt(de.length)];
      String alAzar() => _valores(
            cliente: una(<String?>['C-0007', null]),
            lineas: List<LineaDocumento>.generate(
              1 + azar.nextInt(2),
              (_) => una(<LineaDocumento>[_producto(), _producto(talla: 'M'), _servicio(), _envio()]),
            ),
            descuento: una(<Descuento>[const SinDescuento(), DescuentoMonto(100)]),
            total: una(<int>[1000, 2000]),
            pagos: una(<List<Pago>>[
              <Pago>[],
              <Pago>[_efectivo(1000)],
              <Pago>[_electronico(1000), _efectivo(1000)],
              <Pago>[_efectivo(1000), _electronico(1000)],
            ]),
            deuda: una(<int>[0, 500]),
          );
      int iguales = 0;
      for (int i = 0; i < 20000; i++) {
        final String antes = alAzar();
        final String despues = alAzar();
        iguales += antes == despues ? 1 : 0;
        expect(diferenciasEntre(antes, despues)!.isEmpty, antes == despues,
            reason: '$antes\n$despues');
      }
      expect(iguales, greaterThan(10));
    });
  });
}
