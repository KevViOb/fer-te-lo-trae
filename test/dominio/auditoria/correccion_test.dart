import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/auditoria/correccion.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_envio.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/pago/cambios_del_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

LineaProducto _producto({
  String id = 'l-1',
  String descripcion = 'Tenis',
  int cantidad = 2,
  int precio = 10000,
  Descuento descuento = const SinDescuento(),
  String? talla = '38',
  String? color,
  String? marca,
  String? detalle,
}) =>
    LineaProducto(
      id: id,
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

PagoEfectivo _efectivo({String id = 'p-1', int monto = 12000, int entregado = 15000, int hora = 9}) =>
    PagoEfectivo(
      id: id,
      monto: Colones.de(monto),
      fechaHora: DateTime.utc(2026, 9, 6, hora),
      efectivoEntregado: Colones.de(entregado),
    );

String _valores({
  List<LineaDocumento>? lineas,
  Descuento descuentoTotal = const SinDescuento(),
  int total = 20000,
  List<Pago>? pagos,
  int deuda = 8000,
  String? cliente = '0007',
}) =>
    valoresDeFactura(
      lineas: lineas ?? <LineaDocumento>[_producto()],
      descuentoTotal: descuentoTotal,
      total: Colones.de(total),
      pagos: pagos ?? <Pago>[_efectivo()],
      deuda: Colones.de(deuda),
      codigoDeCliente: cliente,
    );

void main() {
  group('MotivoDeCorreccion', () {
    test('recorta las puntas y no el medio', () {
      expect(MotivoDeCorreccion('  Cobré  de más ').texto, 'Cobré  de más');
    });

    test('vacío o en blanco no se construye', () {
      for (final String blanco in <String>['', '   ', '\t\n ']) {
        expect(() => MotivoDeCorreccion(blanco), throwsA(isA<MotivoDeCorreccionVacio>()));
      }
    });
  });

  group('ConfirmacionDeCorreccion', () {
    final List<CambioDeCobro> cobro = <CambioDeCobro>[
      (forma: 'Efectivo', monto: Colones.de(5000), sube: false),
    ];
    final ConfirmacionDeCorreccion confirmacion = ConfirmacionDeCorreccion(
      totalAnterior: Colones.de(20000),
      totalNuevo: Colones.de(15000),
      cobro: cobro,
      cliente: null,
    );

    test('el cliente se compara por identificador', () {
      final ConfirmacionDeCorreccion aBeto = ConfirmacionDeCorreccion(
        totalAnterior: Colones.de(20000),
        totalNuevo: Colones.de(20000),
        cobro: const <CambioDeCobro>[],
        cliente: cambioDeCliente('c-1', 'c-2'),
      );
      bool cubre(String? antes, String? despues) => aBeto.cubre(
            anterior: Colones.de(20000),
            nuevo: Colones.de(20000),
            cobro: const <CambioDeCobro>[],
            cliente: cambioDeCliente(antes, despues),
          );

      expect(cubre('c-1', 'c-2'), isTrue);
      expect(cubre('c-1', 'c-3'), isFalse, reason: 'Va a otro que el aceptado.');
      expect(cubre('c-3', 'c-2'), isFalse, reason: 'Venía de otro que el aceptado.');
      expect(cubre('c-1', null), isFalse);
      expect(cubre('c-1', 'c-1'), isFalse, reason: 'Al final no cambia de cliente.');
    });

    test('quedarse sin cliente o dejar de estarlo es un cambio', () {
      expect(cambioDeCliente('c-1', null), (antes: 'c-1', despues: null));
      expect(cambioDeCliente(null, 'c-2'), (antes: null, despues: 'c-2'));
      expect(cambioDeCliente('c-1', 'c-1'), isNull);
      expect(cambioDeCliente(null, null), isNull);
    });

    test('cubre lo que se mostró', () {
      expect(
        confirmacion.cubre(
          anterior: Colones.de(20000),
          nuevo: Colones.de(15000),
          cobro: <CambioDeCobro>[(forma: 'Efectivo', monto: Colones.de(5000), sube: false)],
          cliente: null,
        ),
        isTrue,
      );
    });

    test('si cambia cualquiera de los dos totales, deja de cubrir', () {
      expect(
        confirmacion.cubre(
          anterior: Colones.de(20001),
          nuevo: Colones.de(15000),
          cobro: cobro,
          cliente: null,
        ),
        isFalse,
        reason: 'La factura cambió mientras el aviso estaba en pantalla.',
      );
      expect(
        confirmacion.cubre(
          anterior: Colones.de(20000),
          nuevo: Colones.de(15001),
          cobro: cobro,
          cliente: null,
        ),
        isFalse,
        reason: 'Se siguió editando después de aceptar.',
      );
    });

    test('si cambia el cobro con los mismos totales, también', () {
      for (final List<CambioDeCobro> otro in <List<CambioDeCobro>>[
        <CambioDeCobro>[],
        <CambioDeCobro>[...cobro, (forma: 'Fiado', monto: Colones.de(1), sube: true)],
        <CambioDeCobro>[(forma: 'SINPE Móvil', monto: Colones.de(5000), sube: false)],
        <CambioDeCobro>[(forma: 'Efectivo', monto: Colones.de(5001), sube: false)],
        <CambioDeCobro>[(forma: 'Efectivo', monto: Colones.de(5000), sube: true)],
      ]) {
        expect(
          confirmacion.cubre(
            anterior: Colones.de(20000),
            nuevo: Colones.de(15000),
            cobro: otro,
            cliente: null,
          ),
          isFalse,
          reason: '$otro',
        );
      }
    });
  });

  group('valoresDeFactura', () {
    test('dicen líneas, descuentos, total, pagos, deuda y el código del cliente', () {
      final Object? leido = jsonDecode(_valores(
        lineas: <LineaDocumento>[
          _producto(descuento: DescuentoPorcentaje(10), color: 'Negro', detalle: 'De cuero'),
          LineaEnvio(
            id: 'l-2',
            orden: 2,
            monto: Colones.de(2000),
            descuento: const SinDescuento(),
          ),
        ],
        descuentoTotal: DescuentoMonto(500),
        total: 19500,
        pagos: <Pago>[
          _efectivo(monto: 5000, entregado: 10000),
          PagoElectronico(
            id: 'p-2',
            monto: Colones.de(6500),
            fechaHora: DateTime.utc(2026, 9, 6),
            canal: CanalElectronico.sinpe,
            referencia: '998877',
          ),
        ],
        deuda: 8000,
      ));

      expect(leido, <String, Object?>{
        'cliente': '0007',
        'lineas': <Object?>[
          <String, Object?>{
            'tipo': 'PRODUCTO',
            'descripcion': 'Tenis',
            'talla': '38',
            'color': 'Negro',
            'detalle': 'De cuero',
            'cantidad': 2,
            'precio': 10000,
            'descuento': <String, Object?>{'tipo': 'PORCENTAJE', 'valor': 10, 'monto': 2000},
            'subtotal': 18000,
          },
          <String, Object?>{
            'tipo': 'ENVIO',
            'descripcion': 'Envío a domicilio',
            'cantidad': 1,
            'precio': 2000,
            'subtotal': 2000,
          },
        ],
        'descuento': <String, Object?>{'tipo': 'MONTO', 'valor': 500, 'monto': 500},
        'total': 19500,
        'pagos': <Object?>[
          <String, Object?>{'forma': 'EFECTIVO', 'monto': 5000, 'entregado': 10000},
          <String, Object?>{'forma': 'SINPE', 'monto': 6500, 'referencia': '998877'},
        ],
        'deuda': 8000,
      });
    });

    test('sin cliente lo dicen, en vez de callarlo', () {
      final Map<String, Object?> leido =
          jsonDecode(_valores(cliente: null)) as Map<String, Object?>;

      expect(leido.containsKey('cliente'), isTrue);
      expect(leido['cliente'], isNull);
    });

    test('identificadores y horas distintos no son un cambio', () {
      expect(
        _valores(
          lineas: <LineaDocumento>[_producto(id: 'otra')],
          pagos: <Pago>[_efectivo(id: 'otro', hora: 18)],
        ),
        _valores(),
      );
    });

    test('cualquier cosa que el papel diga distinto sí lo es', () {
      final Map<String, String> cambios = <String, String>{
        'la descripción': _valores(lineas: <LineaDocumento>[_producto(descripcion: 'Bolso')]),
        'la cantidad': _valores(lineas: <LineaDocumento>[_producto(cantidad: 3)]),
        'el precio': _valores(lineas: <LineaDocumento>[_producto(precio: 9000)]),
        'la talla': _valores(lineas: <LineaDocumento>[_producto(talla: '39')]),
        'el color': _valores(lineas: <LineaDocumento>[_producto(color: 'Rojo')]),
        'la marca': _valores(lineas: <LineaDocumento>[_producto(marca: 'Nike')]),
        'el detalle': _valores(lineas: <LineaDocumento>[_producto(detalle: 'Rayado')]),
        'el descuento de línea':
            _valores(lineas: <LineaDocumento>[_producto(descuento: DescuentoMonto(1))]),
        'el descuento del total': _valores(descuentoTotal: DescuentoMonto(1)),
        'el monto del pago': _valores(pagos: <Pago>[_efectivo(monto: 12001)]),
        'lo entregado': _valores(pagos: <Pago>[_efectivo(entregado: 20000)]),
        'la forma de pago': _valores(pagos: <Pago>[
          PagoElectronico(
            id: 'p-1',
            monto: Colones.de(12000),
            fechaHora: DateTime.utc(2026, 9, 6, 9),
            canal: CanalElectronico.transferencia,
          ),
        ]),
        'la deuda': _valores(deuda: 7999),
        'el cliente': _valores(cliente: '0008'),
        'quitar el cliente': _valores(cliente: null),
      };

      cambios.forEach((String que, String valores) {
        expect(valores, isNot(_valores()), reason: 'No se notó el cambio de $que');
      });
    });
  });
}
