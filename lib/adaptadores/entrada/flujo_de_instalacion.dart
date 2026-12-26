import 'dart:async';

import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/registrar_dispositivo.dart';
import '../../nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'logotipo.dart';

/// El flujo que corre la primera vez que se abre la aplicacion en un equipo.
class FlujoDeInstalacion extends StatefulWidget {
  const FlujoDeInstalacion({
    required this.registrar,
    required this.alTerminar,
    this.equipos = EquipoDelNegocio.values,
    super.key,
  });

  final RegistrarDispositivo registrar;
  final VoidCallback alTerminar;

  /// Cuáles puede ser este.
  final List<EquipoDelNegocio> equipos;

  @override
  State<FlujoDeInstalacion> createState() => _FlujoDeInstalacionState();
}

class _FlujoDeInstalacionState extends State<FlujoDeInstalacion> {
  EquipoDelNegocio? _elegido;
  bool _guardando = false;
  String? _error;

  bool get _esSeguro => widget.equipos.length == 1;

  @override
  void initState() {
    super.initState();
    if (_esSeguro) {
      _elegido = widget.equipos.single;
      _confirmar();
    }
  }

  Future<void> _confirmar() async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.registrar.ejecutar(_elegido!);
      widget.alTerminar();
    } on DispositivoYaRegistrado {
      widget.alTerminar();
    } catch (_) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = 'No se pudo guardar la configuración de este equipo. Intente de nuevo.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool hayTeclado = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: _esSeguro
                  ? _preparacion(context)
                  : _elegido == null
                      ? _eleccion(context, hayTeclado)
                      : _confirmacion(context),
            ),
          ),
        ),
      ),
    );
  }

  /// No hay nada que elegir.
  Widget _preparacion(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          EncabezadoDeMarca(hayTeclado: false),
          const SizedBox(height: 24),
          if (_error case final String error) ...<Widget>[
            Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 16),
            FilledButton(onPressed: _confirmar, child: const Text('Reintentar')),
          ] else
            const Text('Preparando este equipo…'),
        ],
      );

  Widget _eleccion(BuildContext context, bool hayTeclado) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        EncabezadoDeMarca(hayTeclado: hayTeclado),
        const SizedBox(height: 8),
        const Text('Configuración inicial de este equipo'),
        const SizedBox(height: 24),
        const Text('¿Cuál de estos equipos es este?'),
        const SizedBox(height: 12),

        for (final EquipoDelNegocio equipo in widget.equipos)
          Card(
            child: ListTile(
              title: Text(equipo.nombre),
              subtitle: Text('Facturas ${equipo.bloque.desde} a ${equipo.bloque.hasta}'),
              onTap: () => setState(() => _elegido = equipo),
            ),
          ),
      ],
    );
  }

  Widget _confirmacion(BuildContext context) {
    final EquipoDelNegocio equipo = _elegido!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text('Confirmar', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 24),
        Text('Este equipo es: ${equipo.nombre}'),
        const SizedBox(height: 8),
        Text('Sus facturas irán del ${equipo.bloque.desde} al ${equipo.bloque.hasta}.'),
        const SizedBox(height: 24),
        const Text(
          'Esta elección no se puede cambiar después. Si dos equipos quedan con el mismo '
          'rango, van a emitir facturas con el mismo número.',
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 16),
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _guardando ? null : _confirmar,
          child: Text(_guardando ? 'Guardando…' : 'Confirmar'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _guardando ? null : () => setState(() => _elegido = null),
          child: const Text('Elegir otro equipo'),
        ),
      ],
    );
  }
}
