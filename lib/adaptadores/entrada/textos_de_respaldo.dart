/// Lo que dicen las pantallas de respaldos.
library;

import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/fecha_de_respaldo.dart';
import '../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../nucleo/aplicacion/puertos/salida/restaurador_de_la_base.dart';
import '../../nucleo/dominio/numeracion/resultado_de_numeracion.dart';

String textoDeRechazoDeRespaldo(RespaldoRechazado rechazo) => switch (rechazo) {
      RespaldoDanado() => 'El archivo está dañado o incompleto, así que no se usó. Pruebe con otra '
          'copia del respaldo.',
      NoEsUnRespaldo() => 'Ese archivo no es un respaldo de esta aplicación. Elija otro.',
      ContrasenaDeOtroRespaldo() => 'La contraseña no abre este archivo. Es la que tenía el '
          'propietario el día en que se sacó el respaldo, que puede no ser la de hoy.',
      RespaldoMasNuevo() => 'Este respaldo se sacó con una versión más nueva de la aplicación. '
          'Instale la versión más reciente y vuelva a intentar.',
      RespaldoDemasiadoGrande() =>
        'El archivo es demasiado grande para ser un respaldo. Revise que sea el correcto.',
    };

/// Para lo que puede salir mal al restaurar.
String textoDeFalloAlRestaurar(Object fallo) => switch (fallo) {
      RespaldoRechazado() => textoDeRechazoDeRespaldo(fallo),
      EquipoConDatos() => textoDeEquipoConDatos,
      HayUsuarios() => 'Este equipo ya tiene usuarios. Entre con su usuario y restaure desde '
          '«Respaldos».',
      RestauracionSinTerminar() => 'No se terminó de restaurar. En este equipo no cambió nada: puede '
          'intentarlo de nuevo.',
      DispositivoNoRegistrado() => 'Primero hay que elegir cuál equipo es este.',
      _ => 'No se pudo completar. Intente de nuevo.',
    };

const String textoDeEquipoConDatos = 'Este equipo ya tiene ventas, cotizaciones o clientes, así que '
    'no se puede restaurar encima. Para juntar la información de otro equipo, use «Sincronizar».';

/// El día y la hora de acá.
String diaYHora(DateTime momento) {
  final DateTime m = momento.toLocal();
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${fechaDeRespaldo(momento)} a las ${dos(m.hour)}:${dos(m.minute)}';
}

/// Mientras se abre o se guarda el archivo, que tarda unos segundos.
class Trabajando extends StatelessWidget {
  const Trabajando(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: <Widget>[
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(texto, textAlign: TextAlign.center),
            const Text('Puede tardar un momento. No cierre la aplicación.',
                textAlign: TextAlign.center),
          ],
        ),
      );
}
