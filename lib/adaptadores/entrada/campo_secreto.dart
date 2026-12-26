import 'dart:async';

import 'package:flutter/material.dart';

import 'sin_capturas.dart';

/// El campo de una contraseña.
class CampoSecreto extends StatefulWidget {
  const CampoSecreto({
    required this.controller,
    required this.decoration,
    this.ocupado = false,
    this.rotulo,
    this.enabled,
    this.autofocus = false,
    this.onSubmitted,
    super.key,
  });

  /// Cuánto se puede dejar de escribir antes de que el ojo se apague.
  static const Duration paraElQueEscribe = Duration(minutes: 2);

  final TextEditingController controller;
  final InputDecoration decoration;

  /// Cómo se llama este campo para el lector de pantalla, si [decoration] no lo dice con
  /// `labelText`.
  final String? rotulo;

  /// Que se está comprobando lo escrito.
  final bool ocupado;
  final bool? enabled;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;

  @override
  State<CampoSecreto> createState() => _CampoSecretoState();
}

class _CampoSecretoState extends State<CampoSecreto> {
  final FocusNode _foco = FocusNode();

  /// Con Tab se pasa de un campo al siguiente, sin detenerse en el ojo.
  final FocusNode _focoDelOjo = FocusNode(skipTraversal: true);
  late final AppLifecycleListener _alDejarLaAplicacion;
  bool _aLaVista = false;

  /// Que lo escrito ya no se puede ver.
  late bool _ojoApagado = _conTexto;
  Timer? _sinEscribir;

  /// Una nueva es otro campo, sin historial ni cambios por anotar.
  GlobalKey _campo = GlobalKey();
  late bool _conTexto = widget.controller.text.isNotEmpty;

  @override
  void initState() {
    super.initState();

    _alDejarLaAplicacion = AppLifecycleListener(onInactive: _ocultar, onHide: _apagarElOjo);
    widget.controller.addListener(_alCambiar);
  }

  @override
  void didUpdateWidget(CampoSecreto anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.controller != widget.controller) {
      anterior.controller.removeListener(_alCambiar);
      widget.controller.addListener(_alCambiar);
      _alCambiar();
    }
    if (widget.ocupado) {
      _aLaVista = false;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_alCambiar);
    _alDejarLaAplicacion.dispose();
    _sinEscribir?.cancel();
    _foco.dispose();
    _focoDelOjo.dispose();
    super.dispose();
  }

  void _ocultar() {
    if (_aLaVista) {
      setState(() => _aLaVista = false);
    }
  }

  void _apagarElOjo() {
    if (_conTexto) {
      setState(() {
        _aLaVista = false;
        _ojoApagado = true;
      });
    }
  }

  void _alEscribir(String texto) {
    _sinEscribir?.cancel();
    _sinEscribir = texto.isEmpty ? null : Timer(CampoSecreto.paraElQueEscribe, _apagarElOjo);
  }

  void _alCambiar() {
    final bool vaciado = _conTexto && widget.controller.text.isEmpty;
    _conTexto = widget.controller.text.isNotEmpty;
    if (!vaciado) {
      return;
    }
    final bool conFoco = _foco.hasFocus;
    setState(() {
      _campo = GlobalKey();
      _aLaVista = false;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_conTexto) {
        setState(() => _ojoApagado = false);
      }
    });
    if (conFoco) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final State<StatefulWidget>? estado = _campo.currentState;
        if (estado is TextSelectionGestureDetectorBuilderDelegate) {
          (estado! as TextSelectionGestureDetectorBuilderDelegate)
              .editableTextKey
              .currentState
              ?.requestKeyboard();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final Future<void> Function(bool bloquear)? bloquear = CapturasDePantalla.de(context);
    if (bloquear == null) {
      return _texto(widget.decoration, oculto: true);
    }
    return SinCapturas(
      bloquear: bloquear,
      activo: _aLaVista,
      siFallaSeMuestra: false,
      builder: (BuildContext context, bool sePuedeMostrar) => _texto(
        widget.decoration.copyWith(
          suffixIcon: IconButton(
            focusNode: _focoDelOjo,
            tooltip: switch ((_ojoApagado, _aLaVista)) {
              (true, _) => 'Para verla, bórrela y escríbala otra vez',
              (_, true) => 'Ocultar',
              _ => 'Mostrar',
            },

            icon: Icon(
              _aLaVista ? Icons.visibility_off : Icons.visibility,
              semanticLabel: widget.rotulo ?? widget.decoration.labelText,
            ),
            onPressed: widget.ocupado || widget.enabled == false || _ojoApagado
                ? null
                : () => setState(() => _aLaVista = !_aLaVista),
          ),
        ),
        oculto: !sePuedeMostrar,
      ),
    );
  }

  Widget _texto(InputDecoration decoracion, {required bool oculto}) => Actions(
        actions: <Type, Action<Intent>>{CopySelectionTextIntent: DoNothingAction()},
        child: TextField(
          key: _campo,
          controller: widget.controller,
          focusNode: _foco,
          obscureText: oculto,
          enabled: widget.enabled,
          autofocus: widget.autofocus,
          autocorrect: false,
          enableSuggestions: false,

          enableIMEPersonalizedLearning: false,
          keyboardType: oculto ? TextInputType.text : TextInputType.visiblePassword,

          autofillHints: null,
          contextMenuBuilder: _soloPegarYSeleccionar,
          decoration: decoracion,
          onChanged: _alEscribir,
          onSubmitted: widget.onSubmitted,
        ),
      );

  static Widget _soloPegarYSeleccionar(BuildContext context, EditableTextState campo) =>
      AdaptiveTextSelectionToolbar.buttonItems(
        anchors: campo.contextMenuAnchors,
        buttonItems: <ContextMenuButtonItem>[
          for (final ContextMenuButtonItem boton in campo.contextMenuButtonItems)
            if (boton.type == ContextMenuButtonType.paste ||
                boton.type == ContextMenuButtonType.selectAll)
              boton,
        ],
      );
}
