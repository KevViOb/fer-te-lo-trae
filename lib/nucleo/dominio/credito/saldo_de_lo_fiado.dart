import '../valor/colones.dart';

/// Cuánto falta y cuánto se cobró de más, con lo fiado y lo abonado.
({Colones saldo, Colones cobradoDeMas}) saldoDeLoFiado({
  required Colones fiado,
  required Colones abonado,
}) =>
    fiado.monto >= abonado.monto
        ? (saldo: fiado - abonado, cobradoDeMas: Colones.cero)
        : (saldo: Colones.cero, cobradoDeMas: abonado - fiado);
