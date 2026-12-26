import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/cambiar_mi_contrasena.dart';
import '../../nucleo/aplicacion/casos/comprobar_contrasena.dart';
import '../../nucleo/seguridad/rol.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'boton_de_inicio.dart';
import 'campo_secreto.dart';
import 'comunes_de_usuarios.dart';
import 'rastro_de_fallo.dart';
import 'titulo_de_barra.dart';

/// Cada quien cambia su contraseña desde su menú.
class PantallaDeCambiarContrasena extends StatefulWidget {
  const PantallaDeCambiarContrasena({required this.sesion, required this.cambiar, super.key});

  final Sesion sesion;
  final CambiarMiContrasena cambiar;

  @override
  State<PantallaDeCambiarContrasena> createState() => _PantallaDeCambiarContrasenaState();
}

class _PantallaDeCambiarContrasenaState extends State<PantallaDeCambiarContrasena> {
  final TextEditingController _actual = TextEditingController();
  final TextEditingController _nueva = TextEditingController();
  final TextEditingController _repetida = TextEditingController();

  String? _error;
  String? _exito;
  bool _ocupado = false;

  @override
  void dispose() {
    _actual.dispose();
    _nueva.dispose();
    _repetida.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_ocupado) {
      return;
    }
    final String? problema = _actual.text.isEmpty
        ? 'Escriba la contraseña que tiene ahora.'
        : _nueva.text == _actual.text
            ? 'La nueva es igual a la que tiene ahora.'
            : problemaDeContrasena(_nueva.text, _repetida.text);
    if (problema != null) {
      setState(() {
        _error = problema;
        _exito = null;
      });
      return;
    }
    final String actual = _actual.text;
    final String nueva = _nueva.text;
    for (final TextEditingController campo in <TextEditingController>[_actual, _nueva, _repetida]) {
      campo.clear();
    }
    setState(() {
      _ocupado = true;
      _error = null;
      _exito = null;
    });

    String? error;
    try {
      error = switch (await widget.cambiar
          .ejecutar(idUsuario: widget.sesion.idUsuario, actual: actual, nueva: nueva)) {
        ContrasenaCorrecta() => null,
        ContrasenaIncorrecta() => 'La contraseña que tiene ahora no es esa. No se cambió nada.',
        ContrasenaEnEspera(:final Duration restante) =>
          'Demasiados intentos. Espere ${esperaEnPalabras(restante)}.',
      };
    } catch (fallo) {
      dejarRastro('No se pudo cambiar la contraseña', fallo);
      error = 'No se pudo guardar. Intente de nuevo.';
    }
    if (mounted) {
      setState(() {
        _ocupado = false;
        _error = error;
        _exito = error == null
            ? 'Su contraseña quedó cambiada. Si entraba con la huella, el rostro o el PIN, '
                'actívelo otra vez en su menú.'
            : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
        canPop: !_ocupado,
        child: Scaffold(
          appBar: AppBar(
            title: const TituloDeBarra('Cambiar mi contraseña'),
            actions: <Widget>[BotonDeInicio(porQueNo: _ocupado ? 'Espere a que termine.' : null)],
          ),
          body: HojaDeFormulario(children: <Widget>[
            const Text('Se cambia solo en este equipo. En los otros sigue la que ya tenía.'),
            if (widget.sesion.rol == Rol.propietario) ...<Widget>[
              const SizedBox(height: 8),
              const Text('Los respaldos que ya sacó se abren con la contraseña de ese día.'),
            ],
            const SizedBox(height: 24),
            CampoSecreto(
              key: const Key('actual'),
              controller: _actual,
              rotulo: 'La que tiene ahora',
              decoration: const InputDecoration(
                label: FittedBox(fit: BoxFit.scaleDown, child: Text('La que tiene ahora')),
              ),
            ),
            const SizedBox(height: 24),
            CamposDeContrasenaNueva(contrasena: _nueva, repetida: _repetida),
            Aviso.error(_error),
            Aviso(_exito),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _ocupado ? null : _guardar,
              child: Text(_ocupado ? 'Guardando…' : 'Cambiar'),
            ),
          ]),
        ),
      );
}
