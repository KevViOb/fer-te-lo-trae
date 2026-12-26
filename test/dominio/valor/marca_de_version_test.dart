import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/valor/marca_de_version.dart';

void main() {
  final DateTime anterior = DateTime.utc(2026, 12, 23, 16);
  const Duration uno = Duration(milliseconds: 1);

  test('con el reloj en hora, es la hora', () {
    final DateTime ahora = anterior.add(const Duration(minutes: 5));

    expect(marcaSiguiente(ahora: ahora, anterior: anterior), ahora);
    expect(marcaSiguiente(ahora: anterior.add(uno), anterior: anterior), anterior.add(uno));
  });

  test('con el reloj atrasado o en el mismo instante, queda justo después de la anterior', () {
    for (final Duration atraso in <Duration>[
      Duration.zero,
      const Duration(milliseconds: 1),
      const Duration(days: 40),
    ]) {
      expect(
        marcaSiguiente(ahora: anterior.subtract(atraso), anterior: anterior),
        anterior.add(uno),
        reason: 'Con un atraso de $atraso',
      );
    }
  });

  test('menos de un milisegundo después no alcanza: guardadas serían iguales', () {
    final DateTime marca = marcaSiguiente(
      ahora: anterior.add(const Duration(microseconds: 400)),
      anterior: anterior,
    );

    expect(marca.millisecondsSinceEpoch, greaterThan(anterior.millisecondsSinceEpoch));
  });
}
