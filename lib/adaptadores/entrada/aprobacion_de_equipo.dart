import 'package:flutter/material.dart';

import '../../nucleo/dominio/sincronizacion/equipo_presentado.dart';
import 'campo_secreto.dart';

class AprobacionDeEquipo extends StatefulWidget {
  const AprobacionDeEquipo({
    required this.otro,
    required this.alContestar,
    super.key,
  });

  final EquipoPresentado otro;

  /// Con la contraseña escrita, o con nulo si no se aprueba.
  final ValueChanged<String?>? alContestar;

  @override
  State<AprobacionDeEquipo> createState() => _AprobacionDeEquipoState();
}

class _AprobacionDeEquipoState extends State<AprobacionDeEquipo> {
  final TextEditingController _contrasena = TextEditingController();

  /// Que se tocó «Aprobar» sin escribirla.
  bool _vacia = false;

  @override
  void initState() {
    super.initState();
    _contrasena.addListener(() {
      if (_vacia && _contrasena.text.isNotEmpty) {
        setState(() => _vacia = false);
      }
    });
  }

  @override
  void dispose() {
    _contrasena.dispose();
    super.dispose();
  }

  void _aprobar() {
    final String escrita = _contrasena.text;

    if (escrita.isEmpty) {
      setState(() => _vacia = true);
      return;
    }
    widget.alContestar?.call(escrita);
    _contrasena.clear();
  }

  @override
  Widget build(BuildContext context) {
    final ValueChanged<String?>? contestar = widget.alContestar;
    if (contestar == null) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Comprobando la contraseña…'),
          SizedBox(height: 8),
          LinearProgressIndicator(),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          liveRegion: true,
          child: Text('¿Aprobar el otro equipo?', style: Theme.of(context).textTheme.titleMedium),
        ),
        const SizedBox(height: 12),
        Text('Dice ser ${widget.otro.equipo}, y que lo usa ${widget.otro.persona}. Si lo aprueba, los '
            'dos van a compartir todas las ventas y los clientes.'),
        const SizedBox(height: 12),
        const Text('Apruébelo solo si lo tiene a la vista y si el propietario ya entra ahí con su propia '
            'contraseña.'),
        const SizedBox(height: 16),
        CampoSecreto(
          controller: _contrasena,
          decoration: InputDecoration(
            labelText: 'Contraseña del propietario',
            errorText: _vacia ? 'Escriba la contraseña' : null,
            helperText: 'La que el propietario usa para entrar en este equipo',
            helperMaxLines: 3,
          ),
          onSubmitted: (_) => _aprobar(),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _aprobar, child: const Text('Aprobar')),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: () => contestar(null), child: const Text('No aprobar')),
      ],
    );
  }
}
