import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/estado_de_soporte.dart';
import '../../nucleo/aplicacion/casos/guardia_de_soporte.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'campo_secreto.dart';
import 'comunes_de_usuarios.dart';
import 'rastro_de_fallo.dart';
import 'titulo_de_barra.dart';

/// La sesión de soporte y hasta cuándo sirve el código con que se abrió.
typedef IngresoDeSoporte = ({Sesion sesion, DateTime hasta});

/// Entrar con el código que dio el propietario.
class PantallaDeIngresoDeSoporte extends StatefulWidget {
  const PantallaDeIngresoDeSoporte({required this.entrar, required this.estado, super.key});

  final EntrarComoSoporte entrar;
  final EstadoDeSoporte estado;

  @override
  State<PantallaDeIngresoDeSoporte> createState() => _PantallaDeIngresoDeSoporteState();
}

class _PantallaDeIngresoDeSoporteState extends State<PantallaDeIngresoDeSoporte> {
  static const String _apagado =
      'El modo soporte está apagado. Pídale al dueño que lo active.';

  final TextEditingController _codigo = TextEditingController();
  String? _mensaje;
  bool _verificando = false;

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (_verificando) {
      return;
    }
    final String escrito = _codigo.text;
    setState(() {
      _verificando = true;
      _mensaje = null;
    });
    String? mensaje;
    try {
      final ResultadoDeSoporte resultado = await widget.entrar.ejecutar(escrito);
      switch (resultado) {
        case final EntroSoporte entro:
          final DateTime? hasta = await widget.estado.ejecutar();
          if (hasta == null) {
            mensaje = _apagado;
          } else if (mounted) {
            _codigo.clear();
            Navigator.of(context).pop<IngresoDeSoporte>((sesion: entro.sesion, hasta: hasta));
            return;
          }
        case CodigoIncorrecto():
          mensaje = 'El código no es correcto.';
        case SoporteEnEspera(:final Duration restante):
          mensaje = 'Demasiados intentos. Espere ${esperaEnPalabras(restante)}';
        case SoporteApagado():
          mensaje = _apagado;
      }
    } catch (fallo) {
      dejarRastro('No se pudo revisar el código de soporte', fallo);
      mensaje = 'No se pudo revisar el código. Intente de nuevo.';
    }
    if (mounted) {
      _codigo.clear();
      setState(() {
        _verificando = false;
        _mensaje = mensaje;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const TituloDeBarra('Entrar como soporte')),
        body: HojaDeFormulario(
          children: <Widget>[
            const Text('Escriba el código que le dio el dueño.'),
            const SizedBox(height: 16),
            CampoSecreto(
              controller: _codigo,
              ocupado: _verificando,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Código'),
              onSubmitted: (_) => _entrar(),
            ),
            Aviso.error(_mensaje),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _verificando ? null : _entrar,
              child: Text(_verificando ? 'Verificando…' : 'Entrar'),
            ),
          ],
        ),
      );
}
