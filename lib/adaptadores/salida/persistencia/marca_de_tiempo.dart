import '../../../nucleo/dominio/caja/dia_contable.dart';

/// El único lugar del proyecto donde una fecha cruza la frontera de la persistencia.
class MarcaDeTiempo {
  const MarcaDeTiempo._();

  /// De un momento a lo que se guarda en la columna.
  static int? aEntero(DateTime? momento) => momento?.toUtc().millisecondsSinceEpoch;

  /// De lo que trae la columna a un momento, siempre en UTC.
  static DateTime? aFecha(Object? valor) {
    if (valor == null) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(valor as int, isUtc: true);
  }

  /// Igual que [aEntero], para columnas que no admiten nulo.
  static int aEnteroObligatorio(DateTime momento) => momento.toUtc().millisecondsSinceEpoch;

  /// Igual que [aFecha], para columnas que no admiten nulo.
  static DateTime aFechaObligatoria(Object valor) =>
      DateTime.fromMillisecondsSinceEpoch(valor as int, isUtc: true);

  /// El rango de instantes que cubre los días de calendario de [desde] a [hasta], con el fin
  /// exclusivo.
  static (int desde, int hastaExclusivo) rangoLocalDe(
    DiaContable desde,
    DiaContable hasta,
  ) =>
      (
        aEnteroObligatorio(DateTime(desde.anio, desde.mes, desde.dia)),

        aEnteroObligatorio(DateTime(hasta.anio, hasta.mes, hasta.dia + 1)),
      );
}
