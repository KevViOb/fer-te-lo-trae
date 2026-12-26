import 'package:flutter/material.dart';

import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'campo_secreto.dart';

/// Pide la contraseña del propietario.
Future<String?> pedirContrasenaDelPropietario(
  BuildContext context, {
  required String motivo,
  bool faltoLaHuella = true,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _DialogoDeContrasena(
        '${faltoLaHuella ? 'No se confirmó con la huella, el rostro o el PIN. ' : ''}'
        'Escriba la contraseña del propietario para $motivo.',
      ),
    );

/// La de quien está usando la aplicación, sea quien sea.
Future<String?> pedirSuContrasena(BuildContext context, {required String motivo}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _DialogoDeContrasena('Escriba su contraseña para $motivo.'),
    );

/// El permiso de una acción que se confirma con la contraseña del propietario.
Future<({PermisoSensible? permiso, String porQueNo, String? contrasena})> autorizarConContrasena(
  BuildContext context, {
  required ControlDeAcceso controlDeAcceso,
  required Sesion sesion,
  required Accion accion,
  required String motivo,
  VoidCallback? alEscribirla,
}) async {
  String? contrasena;
  final Permiso permiso = await controlDeAcceso.autorizar(
    sesion,
    accion,
    pedirContrasenaDelPropietario: () async {
      if (context.mounted) {
        contrasena =
            await pedirContrasenaDelPropietario(context, motivo: motivo, faltoLaHuella: false);
      }
      if (contrasena != null) {
        alEscribirla?.call();
      }
      return contrasena;
    },
  );
  return (
    permiso: permiso is PermisoSensible ? permiso : null,
    porQueNo: permiso is Denegado ? permiso.motivo : 'No se pudo confirmar su identidad',
    contrasena: contrasena,
  );
}

/// Es un `StatefulWidget` y no una función, y eso lo pagó una prueba.
class _DialogoDeContrasena extends StatefulWidget {
  const _DialogoDeContrasena(this.explicacion);

  final String explicacion;

  @override
  State<_DialogoDeContrasena> createState() => _DialogoDeContrasenaState();
}

class _DialogoDeContrasenaState extends State<_DialogoDeContrasena> {
  final TextEditingController _campo = TextEditingController();

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double ancho = MediaQuery.sizeOf(context).width;

    return AlertDialog(
      scrollable: true,
      title: const Text('Confirme su identidad'),
      content: SizedBox(
        width: ancho < 400 ? ancho * 0.6 : 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(widget.explicacion),
            const SizedBox(height: 16),
            CampoSecreto(
              controller: _campo,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Contraseña',
              ),
              onSubmitted: (String valor) => Navigator.of(context).pop(valor),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_campo.text),
          child: const Text('Confirmar'),
        ),
      ],
    );
  }
}
