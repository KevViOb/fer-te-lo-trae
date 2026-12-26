import 'dart:math';

import 'package:flutter/material.dart';

import '../../nucleo/seguridad/politica_contrasena.dart';
import '../../nucleo/seguridad/usuario_inicial.dart';
import 'campo_secreto.dart';

/// Lo que hay que corregir antes de guardar, o nulo si sirve.
String? problemaDeContrasena(String contrasena, String repetida) {
  if (!PoliticaContrasena.alcanzaElMinimo(contrasena)) {
    return 'La contraseña debe tener al menos ${PoliticaContrasena.largoMinimo} caracteres.';
  }
  if (UsuarioInicial.esDeAlguien(contrasena)) {
    return 'Esa es una contraseña inicial y está en el manual. Elija otra.';
  }
  if (contrasena != repetida) {
    return 'Las dos contraseñas no coinciden.';
  }
  return null;
}

/// La espera en unidades que se leen de un vistazo.
String esperaEnPalabras(Duration restante) {
  final int segundos = max(1, (restante.inMilliseconds / 1000).ceil());
  if (segundos == 1) {
    return 'un segundo';
  }
  if (segundos < 60) {
    return '$segundos segundos';
  }
  final int minutos = (segundos / 60).ceil();
  return minutos == 1 ? 'un minuto' : '$minutos minutos';
}

/// Solo al mostrarlo.
String conMayuscula(String nombre) =>
    nombre.isEmpty ? nombre : nombre[0].toUpperCase() + nombre.substring(1);

/// Una columna angosta y desplazable.
class HojaDeFormulario extends StatelessWidget {
  const HojaDeFormulario({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// La contraseña nueva, dos veces.
class CamposDeContrasenaNueva extends StatelessWidget {
  const CamposDeContrasenaNueva({
    required this.contrasena,
    required this.repetida,
    super.key,
  });

  final TextEditingController contrasena;
  final TextEditingController repetida;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        CampoSecreto(
          key: const Key('contrasena'),
          controller: contrasena,
          decoration: const InputDecoration(
            labelText: 'Contraseña',
            helperText: 'Al menos ${PoliticaContrasena.largoMinimo} caracteres',
            helperMaxLines: 3,
          ),
        ),
        const SizedBox(height: 12),
        CampoSecreto(
          key: const Key('repetida'),
          controller: repetida,
          rotulo: 'Repita la contraseña',
          decoration: const InputDecoration(
            label: FittedBox(fit: BoxFit.scaleDown, child: Text('Repita la contraseña')),
          ),
        ),
      ],
    );
  }
}

/// Un fallo o una confirmación, o nada.
class Aviso extends StatefulWidget {
  const Aviso(this.mensaje, {super.key}) : esError = false;

  const Aviso.error(this.mensaje, {super.key}) : esError = true;

  final String? mensaje;
  final bool esError;

  @override
  State<Aviso> createState() => _AvisoState();
}

class _AvisoState extends State<Aviso> {
  @override
  void initState() {
    super.initState();
    _traerALaVista();
  }

  @override
  void didUpdateWidget(Aviso anterior) {
    super.didUpdateWidget(anterior);

    _traerALaVista();
  }

  void _traerALaVista() {
    if (widget.mensaje == null) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Scrollable.ensureVisible(context, alignment: 0.5);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final String? texto = widget.mensaje;
    if (texto == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        texto,
        style: widget.esError ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
      ),
    );
  }
}
