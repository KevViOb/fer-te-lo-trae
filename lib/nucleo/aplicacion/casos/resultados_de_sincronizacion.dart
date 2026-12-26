/// Lo que la pantalla ve de una sincronización.
library;

import '../../dominio/caja/dia_contable.dart';
import '../../dominio/sincronizacion/avisos_de_fusion.dart';

/// En qué va la conversación.
enum PasoDeSincronizacion {
  hora,

  /// Se espera acá la contraseña del propietario, para aprobar al otro equipo.
  aprobando,

  /// Se espera que el propietario apruebe a éste en el otro.
  esperandoAprobacion,

  /// Se resume lo propio y se cambian los índices.
  comparando,
  enviando,
  recibiendo,

  /// Se comprueba que los dos vayan a quedar iguales.
  comprobando,

  /// Desde acá no se puede cancelar.
  guardando,

  /// Se espera saber qué hizo el otro.
  confirmando,

  /// Solo en la computadora.
  copiando,
}

class AvanceDeSincronizacion {
  const AvanceDeSincronizacion(this.paso, {this.hecho = 0, this.total = 0});

  final PasoDeSincronizacion paso;

  /// Registros pasados de [total].
  final int hecho;
  final int total;

  @override
  bool operator ==(Object other) =>
      other is AvanceDeSincronizacion &&
      other.paso == paso &&
      other.hecho == hecho &&
      other.total == total;

  @override
  int get hashCode => Object.hash(paso, hecho, total);

  @override
  String toString() => '${paso.name} $hecho/$total';
}

/// Una sincronización que todavía puede estar pasando.
abstract interface class SincronizacionEnCurso {
  /// Cómo terminó.
  Future<ResultadoDeSincronizacion> get resultado;

  AvanceDeSincronizacion get avanceActual;

  /// Cada cambio de [avanceActual].
  Stream<AvanceDeSincronizacion> get avance;

  /// `false` desde que empieza a guardar.
  bool get sePuedeCancelar;

  /// Corta la conversación y el canal.
  Future<void> cancelar();
}

/// Cuánto cambió en un equipo.
class CuentaDeRegistros {
  const CuentaDeRegistros({
    this.clientes = 0,
    this.cotizaciones = 0,
    this.ventas = 0,
    this.abonos = 0,
    this.anulaciones = 0,
    this.bitacora = 0,
  });

  /// Nuevos o con otros datos.
  final int clientes;

  /// Nuevas o que pasaron a vendidas.
  final int cotizaciones;

  /// Nuevas o corregidas.
  final int ventas;

  final int abonos;
  final int anulaciones;

  /// Asientos de la bitácora.
  final int bitacora;

  @override
  bool operator ==(Object other) =>
      other is CuentaDeRegistros &&
      other.clientes == clientes &&
      other.cotizaciones == cotizaciones &&
      other.ventas == ventas &&
      other.abonos == abonos &&
      other.anulaciones == anulaciones &&
      other.bitacora == bitacora;

  @override
  int get hashCode =>
      Object.hash(clientes, cotizaciones, ventas, abonos, anulaciones, bitacora);

  @override
  String toString() => 'clientes $clientes, cotizaciones $cotizaciones, ventas $ventas, '
      'abonos $abonos, anulaciones $anulaciones, bitácora $bitacora';
}

/// Lo que hace falta para decir de quién habla un aviso.
typedef ClienteNombrado = ({String codigo, String nombre});

/// La hora que tiene un equipo, con su zona.
class HoraDeEquipo {
  const HoraDeEquipo(this.instante, this.desfaseConUtc);

  final DateTime instante;
  final Duration desfaseConUtc;

  /// Lo que marca el reloj de ese equipo.
  DateTime get horaLocal => instante.add(desfaseConUtc);
}

/// Qué pasó con la copia automática de la computadora.
enum CopiaDeSincronizacion {
  /// No es la computadora.
  noCorresponde,
  guardada,

  /// Lo sincronizado vale igual.
  fallida,
}

sealed class ResultadoDeSincronizacion {
  const ResultadoDeSincronizacion();
}

/// En este equipo sí quedó guardado.
sealed class SincronizacionGuardada extends ResultadoDeSincronizacion {
  const SincronizacionGuardada({
    required this.recibido,
    required this.conflictos,
    required this.avisos,
    required this.diasQueCambian,
    required this.clientes,
    this.copia = CopiaDeSincronizacion.noCorresponde,
  });

  final CopiaDeSincronizacion copia;

  SincronizacionGuardada conCopia(CopiaDeSincronizacion copia);

  /// Lo que de verdad cambió en este equipo.
  final CuentaDeRegistros recibido;

  final List<Conflicto> conflictos;
  final List<AvisoDeFusion> avisos;

  /// En orden y sin montos.
  final List<DiaContable> diasQueCambian;

  /// Por identificador, los clientes que nombran los avisos.
  final Map<String, ClienteNombrado> clientes;
}

/// Los dos guardaron.
final class SincronizacionCompleta extends SincronizacionGuardada {
  const SincronizacionCompleta({
    required super.recibido,
    required this.enviado,
    required super.conflictos,
    required super.avisos,
    required super.diasQueCambian,
    required super.clientes,
    super.copia,
  });

  /// Lo que cambió en el otro, según lo dijo él.
  final CuentaDeRegistros enviado;

  @override
  SincronizacionCompleta conCopia(CopiaDeSincronizacion copia) => SincronizacionCompleta(
        recibido: recibido,
        enviado: enviado,
        conflictos: conflictos,
        avisos: avisos,
        diasQueCambian: diasQueCambian,
        clientes: clientes,
        copia: copia,
      );
}

/// Este equipo guardó y del otro no se sabe.
final class GuardadoSinConfirmar extends SincronizacionGuardada {
  const GuardadoSinConfirmar({
    required super.recibido,
    required super.conflictos,
    required super.avisos,
    required super.diasQueCambian,
    required super.clientes,
    super.copia,
  });

  @override
  GuardadoSinConfirmar conCopia(CopiaDeSincronizacion copia) => GuardadoSinConfirmar(
        recibido: recibido,
        conflictos: conflictos,
        avisos: avisos,
        diasQueCambian: diasQueCambian,
        clientes: clientes,
        copia: copia,
      );
}

/// Este equipo guardó y el otro contestó que no pudo.
final class GuardadoSoloAqui extends SincronizacionGuardada {
  const GuardadoSoloAqui({
    required super.recibido,
    required super.conflictos,
    required super.avisos,
    required super.diasQueCambian,
    required super.clientes,
    super.copia,
  });

  @override
  GuardadoSoloAqui conCopia(CopiaDeSincronizacion copia) => GuardadoSoloAqui(
        recibido: recibido,
        conflictos: conflictos,
        avisos: avisos,
        diasQueCambian: diasQueCambian,
        clientes: clientes,
        copia: copia,
      );
}

/// En este equipo no entró nada.
sealed class SincronizacionSinGuardar extends ResultadoDeSincronizacion {
  const SincronizacionSinGuardar();
}

/// Más de cinco minutos de diferencia, u otra zona horaria.
final class RelojesDistintos extends SincronizacionSinGuardar {
  const RelojesDistintos({required this.aqui, required this.alla});

  final HoraDeEquipo aqui;
  final HoraDeEquipo alla;
}

final class NoSeAproboAqui extends SincronizacionSinGuardar {
  const NoSeAproboAqui(this.porQue);

  /// Sin punto final.
  final String porQue;
}

final class ElOtroNoAprobo extends SincronizacionSinGuardar {
  const ElOtroNoAprobo();
}

/// El otro la canceló mientras esperaba que lo aprobaran.
final class ElOtroCancelo extends SincronizacionSinGuardar {
  const ElOtroCancelo();
}

/// No se pudo leer lo que mandó el otro.
final class LoRecibidoIlegible extends SincronizacionSinGuardar {
  const LoRecibidoIlegible();
}

/// El otro no pudo leer lo que se le mandó.
final class ElOtroNoPudoLeer extends SincronizacionSinGuardar {
  const ElOtroNoPudoLeer();
}

/// Dos registros distintos con el mismo número.
final class HayNumerosRepetidos extends SincronizacionSinGuardar {
  const HayNumerosRepetidos(this.numeros);

  final List<NumeroRepetido> numeros;
}

/// Los dos equipos no iban a quedar iguales.
final class NoQuedarianIguales extends SincronizacionSinGuardar {
  const NoQuedarianIguales();
}

/// Alguien vendió, abonó o corrigió acá mientras se sincronizaba.
final class CambioLoGuardado extends SincronizacionSinGuardar {
  const CambioLoGuardado({required this.elOtroGuardo});

  /// Si el otro ya había guardado su parte.
  final bool elOtroGuardo;
}

/// El otro contestó que no pudo guardar.
final class ElOtroNoGuardo extends SincronizacionSinGuardar {
  const ElOtroNoGuardo();
}

final class SincronizacionCancelada extends SincronizacionSinGuardar {
  const SincronizacionCancelada();
}

/// Se cortó la conexión, o el otro dejó de contestar.
final class SeCortoLaSincronizacion extends SincronizacionSinGuardar {
  const SeCortoLaSincronizacion();
}
