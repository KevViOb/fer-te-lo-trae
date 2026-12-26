import 'package:flutter/material.dart';

import 'eleccion_de_instalacion.dart';
import 'pantalla_de_restauracion.dart';
import '../../nucleo/aplicacion/casos/restaurar_respaldo.dart';
import '../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../tema_de_la_aplicacion.dart';
import 'dependencias.dart';
import 'flujo_de_instalacion.dart';
import 'pantalla_de_ingreso.dart';
import 'sin_capturas.dart';
import 'idioma_de_la_aplicacion.dart';

class AplicacionFerTeLoTrae extends StatefulWidget {
  const AplicacionFerTeLoTrae(this.dependencias, {this.alUsarCopia, super.key});

  final Dependencias dependencias;

  /// Nulo si en la instalación no hay copia que ofrecer.
  final VoidCallback? alUsarCopia;

  @override
  State<AplicacionFerTeLoTrae> createState() => _AplicacionFerTeLoTraeState();
}

class _AplicacionFerTeLoTraeState extends State<AplicacionFerTeLoTrae> {
  late bool _hayDispositivo = widget.dependencias.hayDispositivo;

  /// Estado y no la dependencia.
  late bool _hayUsuarios = widget.dependencias.hayUsuarios;

  /// En la instalación.
  late bool _decidido = !widget.dependencias.equipoVacio || widget.alUsarCopia == null;
  bool _restaurando = false;

  /// Estado y no la dependencia, que es de cuando se abrió.
  late bool _vacio = widget.dependencias.equipoVacio;

  /// Dos condiciones independientes, y el bloque va primero.
  Widget get _pantallaInicial {
    if (!_hayDispositivo) {
      return FlujoDeInstalacion(
        registrar: widget.dependencias.registrarDispositivo,
        equipos: widget.dependencias.equiposPosibles,
        alTerminar: () => setState(() => _hayDispositivo = true),
      );
    }
    if (!_hayUsuarios && _restaurando) {
      final RestaurarRespaldo restaurar = widget.dependencias.restaurarRespaldo;
      return PantallaDeRestauracion(
        restaurar: restaurar,
        mantenerEncendida: widget.dependencias.mantenerPantallaEncendida,
        preparar: (ContenidoDeRespaldo contenido) async =>
            (porQueNo: null, poner: () => restaurar.enEquipoNuevo(contenido)),
        alRestaurar: () => setState(() {
          _restaurando = false;
          _decidido = true;
          _vacio = false;
        }),
        alSalir: () => setState(() => _restaurando = false),
        enLaInstalacion: true,
      );
    }
    if (!_hayUsuarios && !_decidido) {
      return EleccionDeInstalacion(
        alRestaurar: () => setState(() => _restaurando = true),
        alSerNuevo: () => setState(() => _decidido = true),
        alUsarCopia: widget.alUsarCopia,
      );
    }
    return PantallaDeIngreso(
      widget.dependencias,
      sinEstrenar: !_hayUsuarios,
      alEstrenar: () => setState(() => _hayUsuarios = true),
      alRestaurar: !_hayUsuarios && _vacio
          ? () => setState(() {
                if (widget.alUsarCopia == null) {
                  _restaurando = true;
                } else {
                  _decidido = false;
                }
              })
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return CapturasDePantalla(
      bloquear: widget.dependencias.bloquearCapturas,
      child: MaterialApp(
        title: 'Fer Te Lo Trae',
        debugShowCheckedModeBanner: false,
        locale: idioma,
        supportedLocales: const <Locale>[idioma],
        localizationsDelegates: textosDelIdioma,
        theme: temaDeLaAplicacion(),
        home: _pantallaInicial,
      ),
    );
  }
}
