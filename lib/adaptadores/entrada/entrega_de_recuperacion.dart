import 'package:flutter/material.dart';

import '../../nucleo/seguridad/contrasena_de_recuperacion.dart';
import 'comunes_de_usuarios.dart';
import 'sin_capturas.dart';

/// Muestra una contraseña de recuperación y pide confirmar que se anotó.
class EntregaDeRecuperacion extends StatefulWidget {
  const EntregaDeRecuperacion({
    required this.contrasena,
    required this.alConfirmar,
    required this.alVolver,
    required this.bloquearCapturas,
    super.key,
  });

  final ContrasenaDeRecuperacion contrasena;

  final Future<String?> Function() alConfirmar;

  /// Volver sin guardar nada.
  final VoidCallback alVolver;

  /// Pide que no se pueda capturar la pantalla, o lo suelta.
  final Future<void> Function(bool bloquear) bloquearCapturas;

  @override
  State<EntregaDeRecuperacion> createState() => _EntregaDeRecuperacionState();
}

class _EntregaDeRecuperacionState extends State<EntregaDeRecuperacion> {
  final TextEditingController _ultimoGrupo = TextEditingController();
  String? _error;
  bool _guardando = false;

  @override
  void dispose() {
    _ultimoGrupo.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    if (_guardando) {
      return;
    }
    if (!widget.contrasena.esElUltimoGrupo(_ultimoGrupo.text)) {
      setState(() => _error = 'Ese no es el último grupo. Revise lo que anotó.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });

    String? fallo;
    try {
      fallo = await widget.alConfirmar();
    } finally {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = fallo;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme letras = Theme.of(context).textTheme;
    return HojaDeFormulario(
      children: <Widget>[
        Text('Anote su contraseña de recuperación', style: letras.headlineSmall),
        const SizedBox(height: 16),
        const Text(
          'Cópiela en un papel y guárdelo en un lugar seguro. Sirve para volver a entrar si '
          'olvida su contraseña. Se muestra solo esta vez.',
        ),
        const SizedBox(height: 24),

        SinCapturas(
          bloquear: widget.bloquearCapturas,
          builder: (BuildContext context, bool sePuedeMostrar) => FittedBox(
            fit: BoxFit.scaleDown,
            child: sePuedeMostrar
                ? Text(
                    widget.contrasena.presentada,
                    key: const Key('contrasena-de-recuperacion'),
                    style: letras.headlineMedium,
                  )
                : Text('…', style: letras.headlineMedium),
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Para confirmar que la anotó, escriba el último grupo (los 4 caracteres del final). '
          'Nada se guarda hasta que lo confirme.',
        ),
        const SizedBox(height: 8),
        const Text('Si toca Volver, esta deja de valer y se le dará otra.'),
        const SizedBox(height: 12),
        TextField(
          key: const Key('ultimo-grupo'),
          controller: _ultimoGrupo,

          autocorrect: false,
          enableSuggestions: false,

          autofillHints: null,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Último grupo'),
          onSubmitted: (_) => _confirmar(),
        ),
        Aviso.error(_error),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _guardando ? null : _confirmar,
          child: Text(_guardando ? 'Guardando…' : 'Ya la anoté'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _guardando ? null : widget.alVolver,
          child: const Text('Volver'),
        ),
      ],
    );
  }
}
