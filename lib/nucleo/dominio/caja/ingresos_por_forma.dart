import '../pago/forma_de_pago.dart';
import '../valor/colones.dart';
import 'periodo.dart';

/// Por dónde entró el dinero de un período.
final class IngresosPorForma {
  /// Completa con [Colones.cero] las formas que [montos] no traiga.
  IngresosPorForma({required this.periodo, required Map<FormaDePago, Colones> montos})
      : _montos = <FormaDePago, Colones>{
          for (final FormaDePago forma in FormaDePago.values)
            forma: montos[forma] ?? Colones.cero,
        };

  /// Un período en el que no entró nada.
  IngresosPorForma.enCero(Periodo periodo)
      : this(periodo: periodo, montos: const <FormaDePago, Colones>{});

  /// El rango que este desglose resume, con su granularidad.
  final Periodo periodo;

  final Map<FormaDePago, Colones> _montos;

  /// Las formas, en el orden en que el dominio las declara.
  List<FormaDePago> get formas => FormaDePago.values;

  /// Cuánto entró por [forma].
  Colones montoDe(FormaDePago forma) => _montos[forma] ?? Colones.cero;

  /// La suma de las tres, calculada acá.
  Colones get total => _montos.values.fold(
        Colones.cero,
        (Colones suma, Colones monto) => suma + monto,
      );
}
