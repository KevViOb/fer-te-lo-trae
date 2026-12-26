import '../../../dominio/numeracion/bloque_de_numeracion.dart';
import '../../../dominio/numeracion/estado_de_tramo.dart';
import '../../../dominio/numeracion/resultado_de_numeracion.dart';
import '../../../dominio/numeracion/serie_de_numeracion.dart';
import 'transacciones.dart';

/// El número pedido no es del tramo de este equipo.
final class NumeroFueraDelTramo implements Exception {
  const NumeroFueraDelTramo();
}

/// Las dos cuentas de números del equipo, una por serie, cada una dentro del mismo tramo.
abstract interface class SecuenciaDeDocumentos {
  /// Crea las dos cuentas del equipo, arrancando en `bloque.desde - 1`.
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow);

  /// En qué situación está el tramo de [serie], sin consumir nada.
  Future<EstadoDeTramo> estado(SerieDeNumeracion serie, {UnidadDeTrabajo? uow});

  /// Entrega el siguiente número de [serie], o dice que el tramo se agotó.
  Future<ResultadoDeNumeracion> siguiente(SerieDeNumeracion serie, UnidadDeTrabajo uow);

  /// Deja la cuenta de [serie] en [numero], como si ya se hubiera entregado.
  Future<void> adelantarHasta(SerieDeNumeracion serie, int numero, UnidadDeTrabajo uow);
}
