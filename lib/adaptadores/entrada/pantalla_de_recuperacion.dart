import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/preparar_recuperacion.dart';
import '../../nucleo/aplicacion/casos/recuperar_acceso.dart';
import '../../nucleo/aplicacion/casos/verificar_recuperacion.dart';
import '../../nucleo/aplicacion/puertos/salida/repositorio_recuperacion.dart';
import 'campo_secreto.dart';
import 'comunes_de_usuarios.dart';
import 'entrega_de_recuperacion.dart';
import 'titulo_de_barra.dart';

/// «Olvidé mi contraseña».
class PantallaDeRecuperacion extends StatefulWidget {
  const PantallaDeRecuperacion({
    required this.verificar,
    required this.preparar,
    required this.recuperar,
    required this.bloquearCapturas,
    super.key,
  });

  final VerificarRecuperacion verificar;
  final PrepararRecuperacion preparar;
  final RecuperarAcceso recuperar;

  /// Pide que no se pueda capturar la pantalla, o lo suelta.
  final Future<void> Function(bool bloquear) bloquearCapturas;

  @override
  State<PantallaDeRecuperacion> createState() => _PantallaDeRecuperacionState();
}

class _PantallaDeRecuperacionState extends State<PantallaDeRecuperacion> {
  final TextEditingController _escrita = TextEditingController();
  final TextEditingController _contrasena = TextEditingController();
  final TextEditingController _repetida = TextEditingController();

  /// Lo que prueba que la de recuperación se escribió bien.
  RecuperacionVerificada? _verificada;

  /// La de recuperación nueva, mientras se la anota.
  RecuperacionPreparada? _preparada;

  /// La contraseña nueva, mientras se anota la recuperación.
  String _elegida = '';

  String? _error;
  bool _ocupado = false;
  bool _guardando = false;

  @override
  void dispose() {
    _escrita.clear();
    _escrita.dispose();
    _contrasena.dispose();
    _repetida.dispose();
    super.dispose();
  }

  Future<void> _verificar() async {
    if (_ocupado) {
      return;
    }
    final String escrita = _escrita.text;

    if (escrita.trim().isEmpty) {
      setState(() => _error = 'Escriba la contraseña de recuperación.');
      return;
    }
    setState(() {
      _ocupado = true;
      _error = null;
    });

    try {
      final ResultadoDeRecuperacion resultado = await widget.verificar.ejecutar(escrita);
      if (!mounted) {
        return;
      }
      setState(() {
        switch (resultado) {
          case RecuperacionVerificada():
            _escrita.clear();
            _verificada = resultado;
          case RecuperacionIncorrecta():
            _error = 'Esa no es la contraseña de recuperación de este equipo. Revise el papel e '
                'intente de nuevo.';
          case RecuperacionBloqueada(:final Duration restante):
            _escrita.clear();
            _error = 'Demasiados intentos. Espere ${esperaEnPalabras(restante)} antes de volver '
                'a probar.';
          case SinRecuperacion():
            _error = 'Este equipo no tiene una contraseña de recuperación.';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo revisar la contraseña. Intente de nuevo.');
      }
    } finally {
      if (mounted) {
        setState(() => _ocupado = false);
      }
    }
  }

  Future<void> _continuar() async {
    if (_ocupado) {
      return;
    }
    final String? problema = problemaDeContrasena(_contrasena.text, _repetida.text);
    if (problema != null) {
      setState(() => _error = problema);
      return;
    }

    _elegida = _contrasena.text;
    _contrasena.clear();
    _repetida.clear();
    setState(() {
      _ocupado = true;
      _error = null;
    });

    try {
      final RecuperacionPreparada preparada = await widget.preparar.ejecutar();
      if (mounted) {
        setState(() => _preparada = preparada);
      }
    } catch (_) {
      _elegida = '';
      if (mounted) {
        setState(() => _error = 'No se pudo continuar. Intente de nuevo.');
      }
    } finally {
      if (mounted) {
        setState(() => _ocupado = false);
      }
    }
  }

  Future<String?> _guardar() async {
    _guardando = true;
    try {
      await widget.recuperar.ejecutar(
        verificada: _verificada!,
        contrasena: _elegida,
        nueva: _preparada!,
      );
    } on RecuperacionQueCambio {
      _elegida = '';
      if (mounted) {
        setState(() {
          _verificada = null;
          _preparada = null;
          _error = 'Esa contraseña de recuperación ya se usó o se cambió, así que no se guardó '
              'nada. Empiece de nuevo.';
        });
      }
      return null;
    } catch (_) {
      return 'No se pudo guardar. Intente de nuevo.';
    } finally {
      _guardando = false;
    }
    _elegida = '';
    if (mounted) {
      Navigator.of(context).pop(true);
    }
    return null;
  }

  void _volver() {
    _elegida = '';
    setState(() => _preparada = null);
  }

  @override
  Widget build(BuildContext context) {
    final RecuperacionVerificada? verificada = _verificada;
    final RecuperacionPreparada? preparada = _preparada;

    return PopScope<bool>(
      canPop: preparada == null,
      onPopInvokedWithResult: (bool hecho, bool? _) {
        if (!hecho && !_guardando) {
          _volver();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const TituloDeBarra('Recuperar el acceso')),
        body: preparada != null
            ? EntregaDeRecuperacion(
                contrasena: preparada.contrasena,
                alConfirmar: _guardar,
                alVolver: _volver,
                bloquearCapturas: widget.bloquearCapturas,
              )
            : HojaDeFormulario(
                key: ValueKey<bool>(verificada == null),
                children: verificada == null
                    ? _pedirLaDeRecuperacion()
                    : _definirLaNueva(verificada),
              ),
      ),
    );
  }

  List<Widget> _pedirLaDeRecuperacion() => <Widget>[
        const Text('Escriba la contraseña de recuperación que anotó en papel. Es la del '
            'propietario.'),
        const SizedBox(height: 8),
        const Text('Si usted es la colaboradora, pídale al propietario que le defina otra '
            'contraseña.'),
        const SizedBox(height: 16),
        CampoSecreto(
          key: const Key('recuperacion'),
          controller: _escrita,
          ocupado: _ocupado,
          decoration: const InputDecoration(labelText: 'Contraseña de recuperación'),
          onSubmitted: (_) => _verificar(),
        ),
        Aviso.error(_error),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _ocupado ? null : _verificar,
          child: Text(_ocupado ? 'Verificando…' : 'Verificar'),
        ),
      ];

  List<Widget> _definirLaNueva(RecuperacionVerificada verificada) => <Widget>[
        Text('Su usuario es: ${verificada.nombreDeUsuario}',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        const Text('Defina su contraseña nueva.'),
        const SizedBox(height: 16),
        CamposDeContrasenaNueva(contrasena: _contrasena, repetida: _repetida),
        Aviso.error(_error),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _ocupado ? null : _continuar,
          child: Text(_ocupado ? 'Preparando…' : 'Continuar'),
        ),
      ];
}
