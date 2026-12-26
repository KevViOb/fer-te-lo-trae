import 'package:flutter/material.dart';

import 'comunes_de_usuarios.dart';

/// Después de decir cuál equipo es.
class EleccionDeInstalacion extends StatelessWidget {
  const EleccionDeInstalacion({
    required this.alRestaurar,
    required this.alSerNuevo,
    this.alUsarCopia,
    super.key,
  });

  final VoidCallback alRestaurar;
  final VoidCallback alSerNuevo;

  /// Nulo si este equipo no tiene copias que se puedan usar.
  final VoidCallback? alUsarCopia;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: HojaDeFormulario(
        children: <Widget>[
          Text('¿Tiene un respaldo?', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          const Text('Si este equipo reemplaza a otro, o se perdió la información, restaure un '
              'respaldo. Si no, siga como equipo nuevo.'),
          const SizedBox(height: 24),
          FilledButton(onPressed: alRestaurar, child: const Text('Restaurar un respaldo')),
          const SizedBox(height: 12),
          if (alUsarCopia != null) ...<Widget>[
            OutlinedButton(
              onPressed: alUsarCopia,
              child: const Text('Usar una copia de este equipo'),
            ),
            const SizedBox(height: 12),
          ],
          OutlinedButton(onPressed: alSerNuevo, child: const Text('Es un equipo nuevo')),
        ],
      ),
    );
  }
}
