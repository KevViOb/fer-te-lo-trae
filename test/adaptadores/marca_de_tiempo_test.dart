import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';

DiaContable _dia(int anio, int mes, int dia) =>
    DiaContable.delCalendario(DateTime(anio, mes, dia));

void main() {
  group('el rango local de un día', () {
    test('empieza en la medianoche local de ese día', () {
      final (int desde, _) = MarcaDeTiempo.rangoLocalDe(
        _dia(2026, 9, 3),
        _dia(2026, 9, 3),
      );

      expect(desde, DateTime(2026, 9, 3).toUtc().millisecondsSinceEpoch);
    });

    test('termina en la medianoche del día siguiente, sin incluirla', () {
      final (_, int hasta) = MarcaDeTiempo.rangoLocalDe(
        _dia(2026, 9, 3),
        _dia(2026, 9, 3),
      );

      expect(hasta, DateTime(2026, 9, 4).toUtc().millisecondsSinceEpoch);
    });

    test('un día dura exactamente veinticuatro horas', () {
      final (int desde, int hasta) = MarcaDeTiempo.rangoLocalDe(
        _dia(2026, 9, 3),
        _dia(2026, 9, 3),
      );

      expect(hasta - desde, const Duration(days: 1).inMilliseconds);
    });
  });

  group('el rango local de varios días', () {
    test('una semana va del lunes al lunes siguiente, sin incluirlo', () {
      final (int desde, int hasta) = MarcaDeTiempo.rangoLocalDe(
        _dia(2026, 8, 31),
        _dia(2026, 9, 6),
      );

      expect(desde, DateTime(2026, 8, 31).toUtc().millisecondsSinceEpoch);
      expect(hasta, DateTime(2026, 9, 7).toUtc().millisecondsSinceEpoch);
      expect(hasta - desde, const Duration(days: 7).inMilliseconds);
    });

    test('cruzar el fin de mes no descuadra la cuenta', () {
      final (int desde, int hasta) = MarcaDeTiempo.rangoLocalDe(
        _dia(2026, 9, 29),
        _dia(2026, 10, 2),
      );

      expect(desde, DateTime(2026, 9, 29).toUtc().millisecondsSinceEpoch);
      expect(hasta, DateTime(2026, 10, 3).toUtc().millisecondsSinceEpoch);
    });

    test('un año entero cierra en el primero de enero siguiente', () {
      final (_, int hasta) = MarcaDeTiempo.rangoLocalDe(
        _dia(2026, 1, 1),
        _dia(2026, 12, 31),
      );

      expect(hasta, DateTime(2027).toUtc().millisecondsSinceEpoch);
    });
  });

  group('los bordes, vistos como los ve la consulta', () {
    test('la medianoche del día entra, y el último milisegundo también', () {
      final (int desde, int hasta) = MarcaDeTiempo.rangoLocalDe(
        _dia(2026, 9, 3),
        _dia(2026, 9, 3),
      );

      final int medianoche =
          MarcaDeTiempo.aEnteroObligatorio(DateTime(2026, 9, 3));
      final int ultimoInstante =
          MarcaDeTiempo.aEnteroObligatorio(DateTime(2026, 9, 3, 23, 59, 59, 999));

      expect(medianoche >= desde && medianoche < hasta, isTrue);
      expect(ultimoInstante >= desde && ultimoInstante < hasta, isTrue);
    });

    test('la medianoche del día siguiente queda afuera', () {
      final (_, int hasta) = MarcaDeTiempo.rangoLocalDe(
        _dia(2026, 9, 3),
        _dia(2026, 9, 3),
      );

      final int siguiente = MarcaDeTiempo.aEnteroObligatorio(DateTime(2026, 9, 4));

      expect(siguiente < hasta, isFalse);
    });

    test('un instante del día anterior queda afuera', () {
      final (int desde, _) = MarcaDeTiempo.rangoLocalDe(
        _dia(2026, 9, 3),
        _dia(2026, 9, 3),
      );

      final int anterior =
          MarcaDeTiempo.aEnteroObligatorio(DateTime(2026, 9, 2, 23, 59, 59, 999));

      expect(anterior >= desde, isFalse);
    });
  });
}
