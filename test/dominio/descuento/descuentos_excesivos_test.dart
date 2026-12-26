import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento_excesivo.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

List<LineaDocumento> _lineas({
  Descuento tenis = const SinDescuento(),
  Descuento sudadera = const SinDescuento(),
  Descuento servicio = const SinDescuento(),
}) =>
    <LineaDocumento>[
      LineaServicio(
        id: 'l-1',
        orden: 1,
        descripcion: 'Tenis',
        cantidad: 1,
        precioUnitario: Colones.de(30000),
        descuento: tenis,
      ),
      LineaServicio(
        id: 'l-2',
        orden: 2,
        descripcion: 'Sudadera',
        cantidad: 1,
        precioUnitario: Colones.de(23000),
        descuento: sudadera,
      ),
      LineaServicio(
        id: 'l-3',
        orden: 3,
        descripcion: 'Arreglo de ruedo',
        cantidad: 1,
        precioUnitario: Colones.de(10000),
        descuento: servicio,
      ),
    ];

void main() {
  group('lo que no dispara', () {
    test('el caso de los ₡54 000 no tiene ningún exceso', () {
      final List<DescuentoExcesivo> excesos = descuentosExcesivosDe(
        lineas: _lineas(tenis: DescuentoPorcentaje(10)),
        descuentoTotal: DescuentoPorcentaje(10),
      );

      expect(excesos, isEmpty);
    });

    test('un documento sin ningún descuento tampoco', () {
      expect(
        descuentosExcesivosDe(
          lineas: _lineas(),
          descuentoTotal: const SinDescuento(),
        ),
        isEmpty,
      );
    });

    test('exactamente 40 % en los dos niveles no dispara', () {
      expect(
        descuentosExcesivosDe(
          lineas: _lineas(tenis: DescuentoPorcentaje(40)),
          descuentoTotal: DescuentoPorcentaje(40),
        ),
        isEmpty,
      );
    });
  });

  group('una línea que se pasa', () {
    test('el 41 % sobre los tenis aparece, y solo él', () {
      final List<DescuentoExcesivo> excesos = descuentosExcesivosDe(
        lineas: _lineas(tenis: DescuentoPorcentaje(41)),
        descuentoTotal: const SinDescuento(),
      );

      expect(excesos, hasLength(1));
      expect(excesos.single.ordenDeLinea, 1);
    });

    test('trae descripción, base y monto', () {
      final DescuentoExcesivo exceso = descuentosExcesivosDe(
        lineas: _lineas(tenis: DescuentoPorcentaje(41)),
        descuentoTotal: const SinDescuento(),
      ).single;

      expect(exceso.sobre, 'Tenis');
      expect(exceso.base, Colones.de(30000));
      expect(exceso.monto, Colones.de(12300));
    });
  });

  group('el descuento del total, sin ninguna línea rebajada', () {
    test('un 60 % sobre el total dispara', () {
      final List<DescuentoExcesivo> excesos = descuentosExcesivosDe(
        lineas: _lineas(),
        descuentoTotal: DescuentoPorcentaje(60),
      );

      expect(excesos, hasLength(1));
      expect(excesos.single.ordenDeLinea, isNull);
    });

    test('se nombra como el total y su base es el subtotal', () {
      final DescuentoExcesivo exceso = descuentosExcesivosDe(
        lineas: _lineas(),
        descuentoTotal: DescuentoPorcentaje(60),
      ).single;

      expect(exceso.sobre, DescuentoExcesivo.elTotal);
      expect(exceso.base, Colones.de(63000));
      expect(exceso.monto, Colones.de(37800));
    });

    test('su base es el subtotal ya neto de línea, no el bruto', () {
      final DescuentoExcesivo exceso = descuentosExcesivosDe(
        lineas: _lineas(tenis: DescuentoPorcentaje(10)),
        descuentoTotal: DescuentoPorcentaje(60),
      ).single;

      expect(exceso.base, Colones.de(60000));
      expect(exceso.monto, Colones.de(36000));
    });
  });

  test('una línea al 50 % y el total al 60 % dan dos elementos', () {
    final List<DescuentoExcesivo> excesos = descuentosExcesivosDe(
      lineas: _lineas(tenis: DescuentoPorcentaje(50)),
      descuentoTotal: DescuentoPorcentaje(60),
    );

    expect(excesos, hasLength(2));
    expect(
      excesos.where((DescuentoExcesivo e) => e.ordenDeLinea == null),
      hasLength(1),
    );
    expect(excesos.first.sobre, 'Tenis');
    expect(excesos.last.sobre, DescuentoExcesivo.elTotal);
  });

  test('varias líneas excesivas aparecen todas, en el orden del documento', () {
    final List<DescuentoExcesivo> excesos = descuentosExcesivosDe(
      lineas: _lineas(
        tenis: DescuentoPorcentaje(41),
        servicio: DescuentoPorcentaje(90),
      ),
      descuentoTotal: const SinDescuento(),
    );

    expect(
      excesos.map((DescuentoExcesivo e) => e.ordenDeLinea).toList(),
      <int>[1, 3],
    );
  });

  group('el total en cero, que es el caso borde de la historia', () {
    test('un 100 % sobre el total dispara', () {
      final List<DescuentoExcesivo> excesos = descuentosExcesivosDe(
        lineas: _lineas(),
        descuentoTotal: DescuentoPorcentaje(100),
      );

      expect(excesos.single.ordenDeLinea, isNull);
      expect(excesos.single.monto, Colones.de(63000));
    });

    test('un descuento en colones mayor que el subtotal también, con el monto topado', () {
      final DescuentoExcesivo exceso = descuentosExcesivosDe(
        lineas: _lineas(),
        descuentoTotal: DescuentoMonto(80000),
      ).single;

      expect(exceso.monto, Colones.de(63000));
      expect(exceso.base, Colones.de(63000));
    });
  });

  group('la igualdad, que es lo que sostiene el caso borde', () {
    DescuentoExcesivo unExceso({int? orden = 1, int monto = 0}) => DescuentoExcesivo(
          ordenDeLinea: orden,
          sobre: 'Tenis',
          base: Colones.de(30000),
          monto: Colones.de(monto),
        );

    test('dos excesos con los mismos datos son iguales', () {
      expect(identical(unExceso(), unExceso()), isFalse);
      expect(unExceso(), unExceso());
    });

    test('cambiar el monto los hace distintos', () {
      expect(unExceso(monto: 1), isNot(unExceso()));
    });

    test('y cambiar la línea también', () {
      expect(unExceso(orden: 2), isNot(unExceso()));
      expect(unExceso(orden: null), isNot(unExceso()));
    });

    test('el hashCode acompaña al ==', () {
      expect(unExceso().hashCode, unExceso().hashCode);
    });

    test('se lee solo', () {
      expect(
        DescuentoExcesivo(
          ordenDeLinea: null,
          sobre: DescuentoExcesivo.elTotal,
          base: Colones.de(63000),
          monto: Colones.de(37800),
        ).toString(),
        'el total de la venta: ₡37 800 sobre ₡63 000',
      );
    });
  });

  test('una línea de ₡0 con descuento no aparece', () {
    final List<DescuentoExcesivo> excesos = descuentosExcesivosDe(
      lineas: <LineaDocumento>[
        LineaServicio(
          id: 'l-1',
          orden: 1,
          descripcion: 'Llavero de regalo',
          cantidad: 1,
          precioUnitario: Colones.cero,
          descuento: DescuentoMonto(5000),
        ),
      ],
      descuentoTotal: const SinDescuento(),
    );

    expect(excesos, isEmpty);
  });
}
