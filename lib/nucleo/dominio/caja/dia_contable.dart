/// El día al que pertenece una venta.
library;

/// El texto que se intentó leer no es una fecha `AAAA-MM-DD` válida.
class DiaContableInvalido implements Exception {
  const DiaContableInvalido(this.mensaje);

  final String mensaje;

  @override
  String toString() => 'DiaContableInvalido: $mensaje';
}

/// El día contable de un documento.
final class DiaContable {
  const DiaContable._(this.anio, this.mes, this.dia);

  /// La hora a partir de la cual la venta cuenta para el día siguiente.
  static const int horaDeCorte = 22;

  /// Resuelve a qué día contable pertenece una venta emitida en [momento].
  factory DiaContable.deEmision(DateTime momento) {
    final DateTime dia = momento.hour >= horaDeCorte
        ? DateTime(momento.year, momento.month, momento.day + 1)
        : DateTime(momento.year, momento.month, momento.day);

    return DiaContable._(dia.year, dia.month, dia.day);
  }

  /// El día de calendario de [fecha], sin el corte de las 22:00.
  factory DiaContable.delCalendario(DateTime fecha) =>
      DiaContable._(fecha.year, fecha.month, fecha.day);

  /// Reconstruye el día contable desde lo guardado.
  factory DiaContable.deTexto(String texto) {
    final RegExp formato = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
    final RegExpMatch? partes = formato.firstMatch(texto);

    if (partes == null) {
      throw DiaContableInvalido('No tiene la forma AAAA-MM-DD: "$texto"');
    }

    final int anio = int.parse(partes.group(1)!);
    final int mes = int.parse(partes.group(2)!);
    final int dia = int.parse(partes.group(3)!);

    final DateTime comprobacion = DateTime(anio, mes, dia);
    if (comprobacion.year != anio || comprobacion.month != mes || comprobacion.day != dia) {
      throw DiaContableInvalido('No es una fecha del calendario: "$texto"');
    }

    return DiaContable._(anio, mes, dia);
  }

  final int anio;
  final int mes;
  final int dia;

  /// Cómo se persiste y cómo se ordena.
  String get texto => '${_relleno(anio, 4)}-${_relleno(mes, 2)}-${_relleno(dia, 2)}';

  static String _relleno(int valor, int ancho) => valor.toString().padLeft(ancho, '0');

  @override
  bool operator ==(Object other) =>
      other is DiaContable && other.anio == anio && other.mes == mes && other.dia == dia;

  @override
  int get hashCode => Object.hash(anio, mes, dia);

  @override
  String toString() => texto;
}
