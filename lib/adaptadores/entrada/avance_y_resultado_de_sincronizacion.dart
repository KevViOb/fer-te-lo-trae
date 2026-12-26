import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import '../../nucleo/dominio/sincronizacion/avisos_de_fusion.dart';
import 'textos_de_sincronizacion.dart';

/// Qué paso va y cuánto, y «Cancelar» mientras se pueda.
class AvanceEnPantalla extends StatelessWidget {
  const AvanceEnPantalla({
    required this.avance,
    required this.alCancelar,
    required this.pidioSalir,
    super.key,
  });

  final AvanceDeSincronizacion avance;

  /// Nulo si ya no se puede cancelar.
  final VoidCallback? alCancelar;

  /// Si tocó atrás cuando ya no se podía.
  final bool pidioSalir;

  @override
  Widget build(BuildContext context) {
    final bool seCuenta = avance.total > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(textoDelPaso(avance.paso)),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: seCuenta ? avance.hecho / avance.total : null),
        if (seCuenta) Text('${avance.hecho} de ${avance.total}', textAlign: TextAlign.center),
        const SizedBox(height: 16),
        if (alCancelar != null)
          OutlinedButton(onPressed: alCancelar, child: const Text('Cancelar'))
        else
          const Text('No cierre la aplicación.'),
        if (pidioSalir) ...<Widget>[
          const SizedBox(height: 12),
          const Text('Se está guardando: espere a que termine.'),
        ],
      ],
    );
  }
}

/// Cómo terminó.
class ResultadoEnPantalla extends StatelessWidget {
  const ResultadoEnPantalla({
    required this.fin,
    required this.pasoAlTerminar,
    required this.otroEquipo,
    required this.alVolverASincronizar,
    required this.alTerminar,
    super.key,
  });

  /// Nulo si terminó en un error.
  final ResultadoDeSincronizacion? fin;
  final PasoDeSincronizacion pasoAlTerminar;
  final String otroEquipo;
  final VoidCallback alVolverASincronizar;
  final VoidCallback alTerminar;

  @override
  Widget build(BuildContext context) {
    final ResultadoDeSincronizacion? resultado = fin;
    final List<String> parrafos = resultado == null
        ? <String>[textoDeFalloInesperado(pasoAlTerminar)]
        : textoDelFinal(resultado, otroEquipo: otroEquipo);
    final TextStyle? titular = resultado is SincronizacionCompleta
        ? Theme.of(context).textTheme.titleMedium
        : TextStyle(color: Theme.of(context).colorScheme.error);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Parrafo(parrafos.first, estilo: titular),
        for (final String parrafo in parrafos.skip(1)) _Parrafo(parrafo),
        if (resultado is SincronizacionGuardada) ..._detalle(resultado),
        const SizedBox(height: 16),
        FilledButton(onPressed: alVolverASincronizar, child: const Text('Volver a sincronizar')),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: alTerminar, child: const Text('Terminar')),
      ],
    );
  }

  static List<Widget> _detalle(SincronizacionGuardada fin) {
    if (fin is SincronizacionCompleta && yaEstabanIguales(fin)) {
      return const <Widget>[_Parrafo('Los dos equipos ya estaban iguales.')];
    }
    return <Widget>[
      if (fin.avisos.isNotEmpty) ...<Widget>[
        const _Parrafo('Hay que revisar:'),
        for (final AvisoDeFusion aviso in fin.avisos) _Punto(textoDeAviso(aviso, fin.clientes)),
      ],
      _Parrafo('Se recibió: ${_cuenta(fin.recibido)}.'),

      if (fin is SincronizacionCompleta) _Parrafo('Se envió: ${_cuenta(fin.enviado)}.'),
      _Parrafo(tituloDeConflictos(fin.conflictos.length)),
      for (final Conflicto conflicto in fin.conflictos)
        _Punto(textoDeConflicto(conflicto, fin.clientes)),
      if (fin.diasQueCambian.isNotEmpty) _Parrafo(textoDeDias(fin.diasQueCambian)),
    ];
  }

  static String _cuenta(CuentaDeRegistros cuenta) {
    final String palabras = cuentaEnPalabras(cuenta);
    return palabras.isEmpty ? 'nada nuevo' : palabras;
  }
}

class _Parrafo extends StatelessWidget {
  const _Parrafo(this.texto, {this.estilo});

  final String texto;
  final TextStyle? estilo;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(texto, style: estilo),
      );
}

/// Un aviso o un conflicto, separado del que sigue.
class _Punto extends StatelessWidget {
  const _Punto(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(top: 8),
        child: Padding(padding: const EdgeInsets.all(12), child: Text(texto)),
      );
}
