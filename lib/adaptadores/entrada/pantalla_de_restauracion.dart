import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/restaurar_respaldo.dart';
import '../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'boton_de_inicio.dart';
import 'campo_secreto.dart';
import 'comunes_de_usuarios.dart';
import 'rastro_de_fallo.dart';
import 'textos_de_respaldo.dart';
import 'titulo_de_barra.dart';

/// Lo que hay que hacer para poner un contenido, ya con su permiso; o por qué no se dio.
typedef Preparado = ({String? porQueNo, Future<void> Function()? poner});

/// Poner un respaldo en este equipo, paso a paso.
class PantallaDeRestauracion extends StatefulWidget {
  const PantallaDeRestauracion({
    required this.restaurar,
    required this.preparar,
    required this.alRestaurar,
    required this.alSalir,
    required this.mantenerEncendida,
    this.enLaInstalacion = false,
    super.key,
  });

  final RestaurarRespaldo restaurar;

  /// Todavía no hay usuarios.
  final bool enLaInstalacion;

  /// Pide el permiso que haga falta y devuelve cómo ponerlo.
  final Future<Preparado> Function(ContenidoDeRespaldo contenido) preparar;

  /// Se llama al tocar «Continuar», con lo restaurado ya en la base.
  final VoidCallback alRestaurar;
  final VoidCallback alSalir;

  /// Pide que el teléfono no apague la pantalla.
  final Future<void> Function(bool encendida) mantenerEncendida;

  @override
  State<PantallaDeRestauracion> createState() => _PantallaDeRestauracionState();
}

class _PantallaDeRestauracionState extends State<PantallaDeRestauracion> {
  final TextEditingController _contrasena = TextEditingController();

  Uint8List? _archivo;
  ContenidoDeRespaldo? _contenido;
  bool _listo = false;
  bool _ocupado = false;
  String? _trabajando;
  String? _error;

  @override
  void dispose() {
    _contrasena.dispose();
    super.dispose();
  }

  /// Un solo trabajo a la vez.
  Future<void> _hacer(Future<void> Function() trabajo) async {
    if (_ocupado) {
      return;
    }
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      await trabajo();
    } catch (fallo) {
      dejarRastro('No se pudo restaurar', fallo);
      if (mounted) {
        setState(() => _error = textoDeFalloAlRestaurar(fallo));
      }
    } finally {
      if (mounted) {
        setState(() {
          _ocupado = false;
          _trabajando = null;
        });
      }
    }
  }

  /// Deja la pantalla encendida y el aviso a la vista mientras dura.
  Future<T> _despacio<T>(String texto, Future<T> Function() trabajo) async {
    setState(() => _trabajando = texto);
    await _encender(true);
    try {
      return await trabajo();
    } finally {
      await _encender(false);
    }
  }

  Future<void> _encender(bool encendida) async {
    try {
      await widget.mantenerEncendida(encendida);
    } catch (fallo) {
      dejarRastro('No se pudo cambiar la pantalla encendida', fallo);
    }
  }

  Future<void> _elegir() => _hacer(() async {
        final Uint8List? elegido = await widget.restaurar.elegirArchivo();
        if (elegido != null && mounted) {
          setState(() => _archivo = elegido);
        }
      });

  Future<void> _abrir() => _hacer(() async {
        final String contrasena = _contrasena.text;
        if (contrasena.isEmpty) {
          setState(() => _error = 'Escriba la contraseña del respaldo.');
          return;
        }
        _contrasena.clear();
        final ContenidoDeRespaldo contenido = await _despacio(
            'Abriendo el respaldo…', () => widget.restaurar.abrir(_archivo!, contrasena));
        if (mounted) {
          setState(() => _contenido = contenido);
        }
      });

  Future<void> _restaurar() => _hacer(() async {
        final Preparado preparado = await widget.preparar(_contenido!);
        if (!mounted) {
          return;
        }
        if (preparado.porQueNo != null) {
          setState(() => _error = preparado.porQueNo);
          return;
        }
        await _despacio('Restaurando…', preparado.poner!);
        if (mounted) {
          setState(() => _listo = true);
        }
      });

  void _empezarDeNuevo() => setState(() {
        _archivo = null;
        _contenido = null;
        _error = null;
        _contrasena.clear();
      });

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_ocupado && !_listo,
      child: Scaffold(
        appBar: AppBar(
          title: const TituloDeBarra('Restaurar'),
          automaticallyImplyLeading: !_ocupado && !_listo,

          actions: widget.enLaInstalacion || _listo
              ? null
              : <Widget>[BotonDeInicio(porQueNo: _ocupado ? 'Se está restaurando el respaldo: espere a que termine.' : null)],
        ),
        body: HojaDeFormulario(children: _paso(context)),
      ),
    );
  }

  List<Widget> _paso(BuildContext context) {
    if (_listo) {
      return <Widget>[
        Text('Listo: se restauró el respaldo.', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        if (widget.enLaInstalacion)
          const Text('Lo vendido después de esa hora no está. Entre ahora mismo con la contraseña inicial de Rafael y '
              'ponga la suya: hasta entonces, cualquiera que la conozca puede entrar. Después se le pedirá el '
              'último número entregado.')
        else ...<Widget>[
          const Text('Lo vendido después de esa hora no está. Si ya entregó números más altos, '
              'póngalos en la pantalla que sigue para no repetirlos.'),
          const SizedBox(height: 12),
          const Text('Ya puede vender, pero conviene sincronizar primero con los otros equipos.'),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: widget.alRestaurar, child: const Text('Continuar')),
      ];
    }
    final List<Widget> salida = <Widget>[
      Aviso.error(_error),
      if (_trabajando != null) Trabajando(_trabajando!),
    ];
    final ContenidoDeRespaldo? contenido = _contenido;
    if (contenido != null) {
      return <Widget>[
        Text('Este respaldo es del ${diaYHora(contenido.momento)}'
            '${contenido.equipo == null ? '' : ', de ${contenido.equipo!.nombre}'}.'),
        const SizedBox(height: 12),
        const Text('Lo que se haya vendido o registrado después de esa hora no viene en el respaldo.'),
        ...salida,
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _ocupado ? null : _restaurar,
          child: const Text('Sí, restaurar'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _ocupado ? null : _empezarDeNuevo,
          child: const Text('Elegir otro archivo'),
        ),
      ];
    }
    if (_archivo != null) {
      return <Widget>[
        const Text('Escriba la contraseña del propietario que había el día en que se sacó el '
            'respaldo.'),
        const SizedBox(height: 16),
        CampoSecreto(
          key: const Key('contrasenaDelRespaldo'),
          controller: _contrasena,
          enabled: !_ocupado,
          decoration: const InputDecoration(labelText: 'Contraseña del respaldo'),
          onSubmitted: (_) => _abrir(),
        ),
        ...salida,
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _ocupado ? null : _abrir,
          child: const Text('Abrir el respaldo'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _ocupado ? null : _empezarDeNuevo,
          child: const Text('Elegir otro archivo'),
        ),
      ];
    }
    return <Widget>[
      const Text('Elija el archivo del respaldo. Se necesita la contraseña que tenía el propietario '
          'el día en que se sacó.'),
      ...salida,
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _ocupado ? null : _elegir,
        child: const Text('Elegir el archivo'),
      ),
      const SizedBox(height: 8),
      TextButton(onPressed: _ocupado ? null : widget.alSalir, child: const Text('Volver')),
    ];
  }
}
