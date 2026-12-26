import 'package:flutter/material.dart';

import '../../nucleo/dominio/caja/dia_contable.dart';
import '../../nucleo/dominio/caja/periodo.dart';
import 'una_sola_vez.dart';

class ControlDePeriodo extends StatelessWidget {
  const ControlDePeriodo({
    required this.elegido,
    required this.granularidad,
    required this.onGranularidad,
    required this.onDia,
    required this.onBuscar,
    required this.onCerrar,
    super.key,
  });

  final DiaContable elegido;
  final Granularidad granularidad;
  final ValueChanged<Granularidad> onGranularidad;
  final ValueChanged<DiaContable> onDia;
  final VoidCallback onBuscar;
  final VoidCallback onCerrar;

  static const Map<Granularidad, String> _etiquetas = <Granularidad, String>{
    Granularidad.dia: 'Día',
    Granularidad.semana: 'Semana',
    Granularidad.mes: 'Mes',
    Granularidad.anio: 'Año',
  };

  Future<void> _elegirDia(BuildContext context) async {
    final DiaContable? dia = await elegirDiaEnCalendario(context, elegido);

    if (dia != null) {
      onDia(dia);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Wrap(
              spacing: 8,
              children: <Widget>[
                for (final MapEntry<Granularidad, String> e in _etiquetas.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: granularidad == e.key,
                    onSelected: (_) => onGranularidad(e.key),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => abrirUnaVez(context, () => _elegirDia(context)),
              icon: const Icon(Icons.event),
              label: Text(diaEnPantalla(elegido)),
            ),
            const SizedBox(height: 8),

            OverflowBar(
              alignment: MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: 8,
              children: <Widget>[
                TextButton(onPressed: onCerrar, child: const Text('Cerrar')),
                FilledButton(onPressed: onBuscar, child: const Text('Buscar')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// El calendario de toda la aplicación.
Future<DiaContable?> elegirDiaEnCalendario(BuildContext context, DiaContable elegido) async {
  final DateTime? fecha = await showDatePicker(
    cancelText: 'Cancelar',
    confirmText: 'Aceptar',
    context: context,
    initialDate: DateTime(elegido.anio, elegido.mes, elegido.dia),
    firstDate: DateTime(2020),
    lastDate: DateTime(2100),
  );

  return fecha == null ? null : DiaContable.delCalendario(fecha);
}

/// Un instante en hora local, con el mismo formato que el papel.
String emisionEnLocal(DateTime instante) {
  final DateTime local = instante.toLocal();
  String dos(int v) => v.toString().padLeft(2, '0');

  return '${fechaEnLocal(instante)} ${dos(local.hour)}:${dos(local.minute)}';
}

/// El único sitio que escribe una fecha en pantalla.
String diaEnPantalla(DiaContable dia) {
  String dos(int v) => v.toString().padLeft(2, '0');

  return '${dos(dia.dia)}/${dos(dia.mes)}/${dia.anio}';
}

/// El mes de [dia] como `MM/AAAA`.
String mesEnPantalla(DiaContable dia) => diaEnPantalla(dia).substring(3);

/// [texto] con los días que se guardaron como `AAAA-MM-DD` escritos como en pantalla.
String conFechasEnPantalla(String texto) => texto.replaceAllMapped(
      RegExp(r'\b(\d{4})-(\d{2})-(\d{2})\b'),
      (Match m) => diaEnPantalla(
          DiaContable.delCalendario(DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!)))),
    );

/// `DD/MM/AAAA`, en hora local.
String fechaEnLocal(DateTime instante) =>
    diaEnPantalla(DiaContable.delCalendario(instante.toLocal()));

/// Cómo se nombra un período en pantalla.
String descripcionDe(Periodo periodo) => switch (periodo.granularidad) {
      Granularidad.dia => 'el ${diaEnPantalla(periodo.desde)}',
      Granularidad.semana =>
        'en la semana del ${diaEnPantalla(periodo.desde)} al ${diaEnPantalla(periodo.hasta)}',
      Granularidad.mes => 'en el mes del ${diaEnPantalla(periodo.desde)} al ${diaEnPantalla(periodo.hasta)}',
      Granularidad.anio => 'en ${periodo.desde.anio}',
    };
