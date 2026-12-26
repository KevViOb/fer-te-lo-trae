import 'package:flutter/material.dart';

/// Pide por qué se anula o se corrige una factura.
class DialogoDeMotivo extends StatefulWidget {
  const DialogoDeMotivo({
    required this.titulo,
    required this.ayuda,
    required this.confirmar,
    required this.errorDe,
    required this.claveDelCampo,
    required this.claveDeCancelar,
    required this.claveDeConfirmar,
    super.key,
  });

  final String titulo;
  final String ayuda;

  /// Lo que dice el botón que sigue adelante.
  final String confirmar;

  final String? Function(String texto) errorDe;

  final Key claveDelCampo;
  final Key claveDeCancelar;
  final Key claveDeConfirmar;

  @override
  State<DialogoDeMotivo> createState() => _DialogoDeMotivoState();
}

/// Es un `StatefulWidget` con el controlador adentro, por lo que `dialogo_de_contrasena.dart` dejó
/// pagado.
class _DialogoDeMotivoState extends State<DialogoDeMotivo> {
  final TextEditingController _motivo = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _motivo.dispose();
    super.dispose();
  }

  void _confirmar() {
    final String? falta = widget.errorDe(_motivo.text);
    if (falta != null) {
      setState(() => _error = falta);
      return;
    }
    Navigator.of(context).pop(_motivo.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(widget.titulo),

      content: SizedBox(
        width: double.maxFinite,
        child: TextField(
          key: widget.claveDelCampo,
          controller: _motivo,
          autofocus: true,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Motivo',
            helperText: widget.ayuda,
            helperMaxLines: 3,
            errorText: _error,
            errorMaxLines: 3,
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: widget.claveDeCancelar,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: widget.claveDeConfirmar,
          onPressed: _confirmar,
          child: Text(widget.confirmar),
        ),
      ],
    );
  }
}
