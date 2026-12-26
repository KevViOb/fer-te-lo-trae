/// Lo que la bitácora de este equipo dice de sus respaldos.
final class ResumenDeRespaldos {
  const ResumenDeRespaldos({
    required this.ultimoSacado,
    required this.avisoPendiente,
    required this.faltaElUltimoNumero,
  });

  /// Cuándo se guardó el último, en UTC.
  final DateTime? ultimoSacado;

  /// Si todavía hay que sincronizar, restaurar o decir que el equipo es nuevo antes de vender.
  final bool avisoPendiente;

  /// Si hay que ofrecer poner el último número entregado.
  final bool faltaElUltimoNumero;
}

abstract interface class EstadoDeRespaldos {
  Future<ResumenDeRespaldos> resumen();
}
