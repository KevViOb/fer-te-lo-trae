import 'package:flutter/material.dart';

import 'control_de_periodo.dart';
import '../../nucleo/dominio/documento/estado_de_factura.dart';
import '../../nucleo/dominio/documento/resumen_de_factura.dart';
import 'tarjeta_de_fila.dart';

/// Una factura en una lista.
class FilaDeFactura extends StatelessWidget {
  const FilaDeFactura({required this.factura, required this.alTocar, super.key});

  final ResumenDeFactura factura;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final ResumenDeFactura f = factura;

    final bool fiada = f.estado == EstadoDeFactura.fiada;

    final bool anulada = f.estado == EstadoDeFactura.anulada;

    return TarjetaDeFila(
      clave: Key('factura-${f.id}'),
      titulo: f.numero.presentado,
      detalles: <String>[
        '${emisionEnLocal(f.fechaHora)} · día contable ${diaEnPantalla(f.diaContable)}',
        f.cliente ?? 'Sin cliente',
      ],
      monto: f.total.toString(),
      marcas: <Widget>[
        if (fiada) MarcaDeEstado('Fiada', key: Key('fiada-${f.id}'), resaltada: true),
        if (anulada) MarcaDeEstado('Anulada', key: Key('anulada-${f.id}')),
      ],
      alTocar: alTocar,
    );
  }
}
