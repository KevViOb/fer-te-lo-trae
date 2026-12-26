/// Los botones y los avisos del PDF de un documento, una vez para las tres pantallas.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import 'rastro_de_fallo.dart';

const String textoDeGuardarElPdf = 'Guardar el PDF';

/// En la computadora compartir abre el visor, así que el botón dice lo que hace.
bool get _abreElVisor => defaultTargetPlatform == TargetPlatform.windows;

String get textoDeCompartir => _abreElVisor ? 'Ver el documento' : 'Compartir el documento';

/// Lo que no se pudo hacer, dicho con el verbo del botón.
String get verboDeCompartir => _abreElVisor ? 'abrir' : 'compartir';

IconData get iconoDeCompartir => _abreElVisor ? Icons.visibility_outlined : Icons.share_outlined;

String avisoDeClienteAusente(String de) =>
    'No se pudo producir el documento: el cliente de $de no está en este equipo. Sincronice con '
    'el equipo donde se registró; registrarlo de nuevo crearía otro cliente.';

/// Guarda y dice cómo terminó.
Future<void> guardarElPdf(
  BuildContext context, {
  required String documento,
  required Future<ResultadoDeGuardado> Function() guardar,
}) async {
  final ScaffoldMessengerState avisos = ScaffoldMessenger.of(context);
  void decir(String mensaje) {
    if (avisos.mounted) {
      avisos
        ..removeCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(mensaje)));
    }
  }

  try {
    if (await guardar() == ResultadoDeGuardado.guardado) {
      decir('El PDF quedó guardado.');
    }
  } catch (fallo) {
    dejarRastro('No se pudo guardar el PDF', fallo);
    decir('No se pudo guardar el PDF. La $documento sigue guardada en la aplicación; el archivo '
        'puede haber quedado incompleto. Si estaba abierto, ciérrelo e intente de nuevo.');
  }
}
