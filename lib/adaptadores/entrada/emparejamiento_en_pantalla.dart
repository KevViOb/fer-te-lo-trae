import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/esperar_equipo.dart';
import '../../nucleo/dominio/sincronizacion/comprobar_pareja.dart';
import '../../nucleo/dominio/sincronizacion/equipo_presentado.dart';

/// Lo que se ve y se dice mientras dos equipos se conectan.
const String textoSinRed = 'Este equipo no está en ninguna red. Conéctelo a la misma '
    'Wi-Fi que el otro. Sin Wi-Fi, use la conexión compartida de un teléfono.';
const String textoCancelado = 'Se canceló. No quedó nada conectado.';
const String textoActualiceEste =
    'La aplicación de este equipo es más vieja. Actualícela y vuelva a intentarlo.';
const String textoActualiceElOtro =
    'La aplicación del otro equipo es más vieja. Actualícela allá y vuelva a intentarlo.';

String textoDeRechazo(EquipoPresentado otro, ParejaIncompatible motivo) {
  final String porQue = switch (motivo) {
    EsEsteMismoEquipo() => 'Los dos figuran como el mismo equipo. Avise antes de seguir.',
    MismoBloque() =>
      'Los dos usan los mismos números de factura. No use este equipo para vender y avise.',
    HayQueActualizarEste() => textoActualiceEste,
    HayQueActualizarElOtro() => textoActualiceElOtro,
    RechazadaPorElOtro() => 'El otro equipo no aceptó. Mire el mensaje que muestra.',
  };
  return 'No se conectó con ${otro.equipo}, donde está ${otro.persona}. $porQue';
}

/// El código, el plazo y la dirección primero.
class CodigoParaDictar extends StatelessWidget {
  const CodigoParaDictar({required this.codigo, required this.espera, super.key});

  final String codigo;
  final EsperaDeEquipo espera;

  @override
  Widget build(BuildContext context) {
    final List<String> direcciones = espera.direcciones;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            codigo,
            key: const Key('codigo-mostrado'),
            style: Theme.of(context).textTheme.displayMedium?.copyWith(letterSpacing: 4),
          ),
        ),
        Text('Vence en ${_enReloj(espera.queda)}', textAlign: TextAlign.center),
        if (direcciones.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          Text('Dirección de este equipo: ${direcciones.first}'),
          if (direcciones.length > 1) Text('Si no sirve, pruebe: ${direcciones.skip(1).join(', ')}'),
        ],
        const SizedBox(height: 16),
        const Text('Escriba el código en el otro equipo. La dirección hace falta solo si no se '
            'encuentran solos.'),
        if (defaultTargetPlatform == TargetPlatform.windows) ...<Widget>[
          const SizedBox(height: 16),
          const Text('Si Windows pregunta si permite la aplicación en la red, elija Permitir.'),
        ],
      ],
    );
  }

  /// Los minutos y segundos que quedan, hacia arriba.
  static String _enReloj(Duration queda) {
    final int segundos = (queda.inMilliseconds / 1000).ceil();
    return '${segundos ~/ 60}:${(segundos % 60).toString().padLeft(2, '0')}';
  }
}

/// El avance y «Cancelar».
class BusquedaEnCurso extends StatefulWidget {
  const BusquedaEnCurso({required this.alCancelar, super.key});

  final VoidCallback alCancelar;

  @override
  State<BusquedaEnCurso> createState() => _BusquedaEnCursoState();
}

class _BusquedaEnCursoState extends State<BusquedaEnCurso> {
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Scrollable.ensureVisible(context, alignment: 0.5);
      }
    });
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text('Buscando el otro equipo…', textAlign: TextAlign.center),
          const SizedBox(height: 8),
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: widget.alCancelar, child: const Text('Cancelar')),
        ],
      );
}
