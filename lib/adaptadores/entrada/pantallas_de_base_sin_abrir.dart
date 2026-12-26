/// Lo que se ve cuando la base no se puede abrir.
library;

import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/recuperar_base_danada.dart';
import '../../nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import '../../nucleo/aplicacion/puertos/salida/base_apartada.dart';
import '../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../nucleo/aplicacion/puertos/salida/reloj.dart';
import '../../nucleo/aplicacion/puertos/salida/restaurador_de_la_base.dart';
import 'campo_secreto.dart';
import 'comunes_de_usuarios.dart';
import 'rastro_de_fallo.dart';
import 'textos_de_respaldo.dart';

/// La base está dañada o no está.
class PantallaDeRecuperacionDeBase extends StatefulWidget {
  const PantallaDeRecuperacionDeBase({
    required this.recuperar,
    required this.reloj,
    required this.faltaLaBase,
    required this.alRecuperar,
    required this.alSeguirConArchivo,
    this.noSePudoLeer = false,
    this.alVolver,
    this.desdeLaInstalacion = false,
    super.key,
  });

  /// La misma instancia siempre.
  final RecuperarBaseDanada recuperar;
  final Reloj reloj;

  /// Si no se encontró la base, en vez de estar dañada.
  final bool faltaLaBase;
  final VoidCallback alRecuperar;
  /// Nulo si no hay nada que apartar.
  final VoidCallback? alSeguirConArchivo;

  /// Si se vino a usar una copia con la base sana y sin información.
  final bool desdeLaInstalacion;

  /// Si se llegó porque el disco no dejó leer.
  final bool noSePudoLeer;

  /// Volver a lo de antes, si había algo antes.
  final VoidCallback? alVolver;

  @override
  State<PantallaDeRecuperacionDeBase> createState() => _PantallaDeRecuperacionDeBaseState();
}

class _PantallaDeRecuperacionDeBaseState extends State<PantallaDeRecuperacionDeBase> {
  final TextEditingController _contrasena = TextEditingController();

  List<CopiaGuardada>? _copias;
  bool _sinLista = false;
  CopiaGuardada? _elegida;
  bool _ocupado = false;
  String? _trabajando;
  String? _error;

  /// Ya no está dañada.
  bool _sana = false;

  @override
  void initState() {
    super.initState();
    _listar();
  }

  @override
  void dispose() {
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _listar() async {
    setState(() => _sinLista = false);
    try {
      final List<CopiaGuardada> copias = await widget.recuperar.copias();
      if (mounted) {
        setState(() => _copias = copias);
      }
    } catch (fallo) {
      dejarRastro('No se pudieron revisar las copias', fallo);
      if (mounted) {
        setState(() => _sinLista = true);
      }
    }
  }

  Future<void> _usar() async {
    final CopiaGuardada? copia = _elegida;
    if (_ocupado || copia == null) {
      return;
    }
    final String contrasena = _contrasena.text;
    if (contrasena.isEmpty) {
      setState(() => _error = 'Escriba la contraseña.');
      return;
    }
    _contrasena.clear();
    setState(() {
      _ocupado = true;
      _error = null;
      _trabajando = 'Recuperando…';
    });
    try {
      await widget.recuperar.usarCopia(copia, contrasena);

      if (mounted) {
        setState(() => _trabajando = null);
      }
      widget.alRecuperar();
    } on LaBaseEstaSana {
      if (mounted) {
        setState(() => _sana = true);
      }
    } catch (fallo) {
      dejarRastro('No se pudo recuperar', fallo);
      if (mounted) {
        setState(() {
          _ocupado = false;
          _trabajando = null;
          _error = _texto(fallo);
        });
      }
    }
  }

  static const String _enCurso =
      'Ya hay una recuperación en marcha. Espere un momento e intente de nuevo.';

  String get _siNo => widget.alSeguirConArchivo == null ? 'vuelva atrás' : 'siga con un archivo';

  String _texto(Object fallo) => switch (fallo) {
        EsperaPorIntentos(:final DateTime hasta) =>
          'Demasiados intentos. Espere ${esperaEnPalabras(hasta.difference(widget.reloj.momentoActual))}.',
        ContrasenaDeLaCopiaIncorrecta() => 'La contraseña no es la de esa copia. Es la que tenía el '
            'propietario el día de la copia.',
        CopiaSinPropietario() =>
          'Esa copia no trae los usuarios. Elija otra o $_siNo.',
        RecuperacionEnCurso() => _enCurso,
        RestauracionSinTerminar() => 'No se pudo poner la copia. Revise que haya espacio libre. Si la '
            'información está en uso, cierre las otras ventanas de la aplicación. Intente de nuevo.',
        RespaldoRechazado() => 'Esa copia no se puede usar: está dañada o es de una versión más '
            'nueva. Elija otra o $_siNo.',
        _ => 'No se pudo recuperar. La información no se borró. Intente de nuevo.',
      };

  Future<void> _seguirConArchivo() async {
    if (_ocupado) {
      return;
    }
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final bool? seguir = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogo) => AlertDialog(
          scrollable: true,
          title: const Text('Seguir con un archivo'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text('La información dañada se aparta y no se borra. Después podrá restaurar '
                  'un respaldo que haya guardado.'),
              if (_copias?.any((CopiaGuardada c) => c.esquema != null) ?? false) ...<Widget>[
                const SizedBox(height: 12),
                const Text('En este equipo hay copias. Si no tiene un archivo guardado, toque '
                    '«Cancelar» y use una.'),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(dialogo).pop(true),
                child: const Text('Seguir'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogo).pop(false),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ),
      );
      if (seguir != true) {
        return;
      }
      await widget.recuperar.apartar();
      widget.alSeguirConArchivo!();
    } on LaBaseEstaSana {
      if (mounted) {
        setState(() => _sana = true);
      }
    } catch (fallo) {
      dejarRastro('No se pudo apartar', fallo);
      if (mounted) {
        setState(() => _error = fallo is RecuperacionEnCurso
            ? _enCurso
            : 'No se pudo apartar la información dañada. Intente de nuevo.');
      }
    } finally {
      if (mounted) {
        setState(() => _ocupado = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sana) {
      return Scaffold(
        body: HojaDeFormulario(
          children: <Widget>[
            Text('La información ya está bien', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            const Text('Puede que se haya recuperado desde otra ventana. No se cambió nada.'),
            const SizedBox(height: 16),
            FilledButton(onPressed: widget.alRecuperar, child: const Text('Abrir de nuevo')),
          ],
        ),
      );
    }
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: HojaDeFormulario(
          children: <Widget>[
            Text(
              widget.desdeLaInstalacion
                  ? 'Usar una copia'
                  : widget.noSePudoLeer
                  ? 'Recuperar la información'
                  : widget.faltaLaBase
                      ? 'No se encontró la información de este equipo'
                      : 'La información de este equipo está dañada',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            Text(widget.noSePudoLeer || widget.desdeLaInstalacion
                ? 'La información actual se aparta y queda guardada: no se borra.'
                : 'Nada se borra: lo dañado se aparta y queda guardado.'),
            const SizedBox(height: 16),
            ..._lista(context),
            Aviso.error(_error),
            if (_trabajando != null) Trabajando(_trabajando!),
            const SizedBox(height: 16),
            if (widget.alSeguirConArchivo != null)
              OutlinedButton(
                onPressed: _ocupado ? null : _seguirConArchivo,
                child: const Text('Seguir con un archivo'),
              ),
            if (widget.alVolver != null)
              TextButton(
                onPressed: _ocupado ? null : widget.alVolver,
                child: const Text('Volver'),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _lista(BuildContext context) {
    if (_sinLista) {
      return <Widget>[
        const Text('No se pudieron revisar las copias de este equipo.'),
        TextButton(onPressed: _listar, child: const Text('Reintentar')),
      ];
    }
    final List<CopiaGuardada>? copias = _copias;
    if (copias == null) {
      return const <Widget>[Center(child: CircularProgressIndicator())];
    }
    if (copias.isEmpty) {
      return const <Widget>[Text('No hay copias en este equipo.')];
    }
    final CopiaGuardada? elegida = _elegida;
    if (elegida != null) {
      return <Widget>[
        Text('Copia del ${diaYHora(elegida.momento)}'
            '${elegida.equipo == null ? '' : ', de ${elegida.equipo!.nombre}'}.'),
        const SizedBox(height: 12),
        const Text('Escriba la contraseña del propietario.'),
        const SizedBox(height: 12),
        const Text('Lo que se haya vendido o registrado después de esa hora no viene. Valen las '
            'contraseñas que había ese día.'),
        const SizedBox(height: 12),
        CampoSecreto(
          key: const Key('contrasenaDeLaCopia'),
          controller: _contrasena,
          enabled: !_ocupado,
          decoration: const InputDecoration(labelText: 'Contraseña'),
          onSubmitted: (_) => _usar(),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _ocupado ? null : _usar,
          child: const Text('Recuperar con esta copia'),
        ),
        TextButton(
          onPressed: _ocupado
              ? null
              : () => setState(() {
                    _elegida = null;
                    _error = null;
                    _contrasena.clear();
                  }),
          child: const Text('Elegir otra copia'),
        ),
      ];
    }
    return <Widget>[
      const Text('Elija una copia, la primera es la más nueva:'),
      for (final CopiaGuardada copia in copias)
        Card(
          child: ListTile(
            enabled: copia.esquema != null,
            title: Text('Copia del ${diaYHora(copia.momento)}'),
            subtitle: Text(copia.esquema == null
                ? 'Está dañada: no se puede usar'
                : copia.equipo?.nombre ?? 'Equipo sin elegir'),
            onTap: () => setState(() {
              _elegida = copia;
              _error = null;
            }),
          ),
        ),
    ];
  }
}

/// La base la hizo una versión más nueva.
class PantallaDeBaseMasNueva extends StatelessWidget {
  const PantallaDeBaseMasNueva({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: HojaDeFormulario(
        children: <Widget>[
          Text('Instale la versión más reciente', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          const Text('La información de este equipo se guardó con una versión más nueva de la '
              'aplicación. No se tocó nada. Instale la versión más reciente y ábrala de nuevo.'),
        ],
      ),
    );
  }
}

/// No se pudo abrir, y lo que queda es intentar de nuevo.
class PantallaDeBaseSinAbrir extends StatefulWidget {
  /// No se pudo guardar la copia previa, así que la base no se actualizó.
  const PantallaDeBaseSinAbrir.sinCopiaPrevia({required this.alReintentar, super.key})
      : alRecuperar = null,
        titulo = 'No se pudo guardar una copia antes de actualizar',
        mensaje = 'Antes de actualizar la información se guarda una copia, y no se pudo. No se '
            'cambió nada. Libere espacio en este equipo y vuelva a intentar.';

  const PantallaDeBaseSinAbrir.falloAlAbrir({
    required this.alReintentar,
    this.alRecuperar,
    super.key,
  })
      : titulo = 'No se pudo abrir la información',
        mensaje = 'No se cambió ni se borró nada. Cierre la aplicación y ábrala de nuevo. Si '
            'sigue igual, reinicie el equipo.';

  final String titulo;
  final String mensaje;
  final Future<void> Function() alReintentar;

  /// Segunda salida cuando el disco no deja leer.
  final VoidCallback? alRecuperar;

  @override
  State<PantallaDeBaseSinAbrir> createState() => _PantallaDeBaseSinAbrirState();
}

class _PantallaDeBaseSinAbrirState extends State<PantallaDeBaseSinAbrir> {
  bool _ocupado = false;
  bool _fallo = false;

  Future<void> _reintentar() async {
    if (_ocupado) {
      return;
    }
    setState(() {
      _ocupado = true;
      _fallo = false;
    });
    try {
      await widget.alReintentar();
    } catch (fallo) {
      dejarRastro('No se pudo reintentar', fallo);
      _fallo = true;
    }
    if (mounted) {
      setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: HojaDeFormulario(
        children: <Widget>[
          Text(widget.titulo, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          Text(widget.mensaje),
          Aviso.error(_fallo ? 'Tampoco se pudo esta vez.' : null),
          const SizedBox(height: 16),
          if (_ocupado) const Center(child: CircularProgressIndicator()),
          FilledButton(
            onPressed: _ocupado ? null : _reintentar,
            child: const Text('Reintentar'),
          ),
          if (widget.alRecuperar != null) ...<Widget>[
            const SizedBox(height: 24),
            const Text('Si sigue sin abrir, puede recuperar desde una copia o un archivo. La '
                'información actual se aparta y no se borra.'),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _ocupado ? null : widget.alRecuperar,
              child: const Text('Recuperar desde una copia o un archivo'),
            ),
          ],
        ],
      ),
    );
  }
}
