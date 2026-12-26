import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/versiones_previas.dart';

void main() {
  final DateTime una = DateTime.utc(2026, 9, 6, 15, 30, 0, 1);
  final DateTime otra = DateTime.utc(2026, 12, 23, 16);

  test('ninguna se guarda como nulo, y nulo se lee como ninguna', () {
    expect(VersionesPrevias.escribir(<DateTime>{}), isNull);
    expect(VersionesPrevias.leer(null), isEmpty);
  });

  test('se guardan en milisegundos, ordenadas y sin repetir, lleguen como lleguen', () {
    final String esperado = '[${una.millisecondsSinceEpoch},${otra.millisecondsSinceEpoch}]';

    expect(VersionesPrevias.escribir(<DateTime>[otra, una, otra]), esperado);
    expect(VersionesPrevias.escribir(<DateTime>[una, otra.toLocal(), otra]), esperado);
  });

  test('lo que se lee es lo que se guardó, con ==', () {
    expect(
      VersionesPrevias.leer(VersionesPrevias.escribir(<DateTime>[otra, una.toLocal()])),
      <DateTime>{una, otra},
    );
  });
}
