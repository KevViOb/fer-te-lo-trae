import '../../../dominio/numeracion/bloque_de_numeracion.dart';
import '../../../dominio/numeracion/equipo_del_negocio.dart';

/// Cuántos hay de cada cosa que se guarda, y nada de lo que dicen.
final class CuantosHay {
  const CuantosHay({
    required this.facturas,
    required this.cotizaciones,
    required this.clientes,
    required this.cuentas,
    required this.abonos,
    required this.anulaciones,
    required this.usuarios,
    required this.asientos,
  });

  final int facturas;
  final int cotizaciones;
  final int clientes;
  final int cuentas;
  final int abonos;
  final int anulaciones;
  final int usuarios;
  final int asientos;
}

/// Por dónde van las cuentas de este equipo.
final class NumeracionDelEquipo {
  const NumeracionDelEquipo({
    required this.equipo,
    required this.tramo,
    required this.ultimaFactura,
    required this.ultimaCotizacion,
    required this.ultimoCliente,
  });

  final EquipoDelNegocio equipo;
  final BloqueDeNumeracion tramo;
  final int ultimaFactura;
  final int ultimaCotizacion;
  final int ultimoCliente;
}

/// Cómo está la base de este equipo, para el diagnóstico.
abstract interface class EstadoDeLaBase {
  Future<int> version();

  Future<bool> estaSana();

  Future<int> bytes();

  Future<CuantosHay> cuantosHay();

  /// Nulo si todavía no se eligió qué equipo es.
  Future<NumeracionDelEquipo?> numeracion();

  /// Nulo si este equipo nunca sincronizó.
  Future<DateTime?> ultimaSincronizacion();
}

/// Qué aplicación es y sobre qué corre.
abstract interface class SistemaDelEquipo {
  String get versionDeLaAplicacion;

  String get sistema;
}
