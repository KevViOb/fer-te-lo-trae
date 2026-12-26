/// El rango de días que un filtro consulta.
library;

import 'dia_contable.dart';

enum Granularidad { dia, semana, mes, anio }

/// Un rango de días contables, cerrado en los dos extremos.
final class Periodo {
  /// Este guardia no protege de nada de lo que hoy existe, y ése es el punto.
  Periodo._(this.granularidad, this.desde, this.hasta)
      : assert(
          desde.texto.compareTo(hasta.texto) <= 0,
          'Un período no puede terminar antes de empezar',
        );

  /// El día elegido, solo.
  factory Periodo.dia(DiaContable elegido) =>
      Periodo._(Granularidad.dia, elegido, elegido);

  /// La semana que contiene al día elegido, de lunes a domingo.
  factory Periodo.semana(DiaContable elegido) {
    final DateTime dia = _fechaDe(elegido);

    final DateTime lunes = DateTime(dia.year, dia.month, dia.day - (dia.weekday - 1));
    final DateTime domingo = DateTime(lunes.year, lunes.month, lunes.day + 6);

    return Periodo._(
      Granularidad.semana,
      DiaContable.delCalendario(lunes),
      DiaContable.delCalendario(domingo),
    );
  }

  /// El mes que contiene al día elegido, del primero al último.
  factory Periodo.mes(DiaContable elegido) {
    final DateTime ultimo = DateTime(elegido.anio, elegido.mes + 1, 0);

    return Periodo._(
      Granularidad.mes,
      DiaContable.delCalendario(DateTime(elegido.anio, elegido.mes, 1)),
      DiaContable.delCalendario(ultimo),
    );
  }

  /// El año que contiene al día elegido, del 1 de enero al 31 de diciembre.
  factory Periodo.anio(DiaContable elegido) => Periodo._(
        Granularidad.anio,
        DiaContable.delCalendario(DateTime(elegido.anio, 1, 1)),
        DiaContable.delCalendario(DateTime(elegido.anio, 12, 31)),
      );

  final Granularidad granularidad;

  /// El primer día del rango, incluido.
  final DiaContable desde;

  /// El último día del rango, incluido.
  final DiaContable hasta;

  static DateTime _fechaDe(DiaContable dia) => DateTime(dia.anio, dia.mes, dia.dia);

  @override
  bool operator ==(Object other) =>
      other is Periodo &&
      other.granularidad == granularidad &&
      other.desde == desde &&
      other.hasta == hasta;

  /// Sin consumidor de producción, y se queda igual — con el motivo escrito.
  @override
  int get hashCode => Object.hash(granularidad, desde, hasta);

  /// Se queda por lo que hace cuando algo falla, que es cuando no hay nadie mirando el código.
  @override
  String toString() => '${granularidad.name}: ${desde.texto} a ${hasta.texto}';
}
