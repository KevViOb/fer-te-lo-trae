import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../adaptadores/entrada/pantallas_de_base_sin_abrir.dart';
import '../adaptadores/entrada/rastro_de_fallo.dart';
import '../adaptadores/entrada/sin_capturas.dart';
import '../adaptadores/entrada/textos_de_respaldo.dart';
import '../adaptadores/salida/persistencia/apertura_de_la_base.dart';
import '../nucleo/aplicacion/puertos/salida/reloj.dart';
import '../nucleo/aplicacion/casos/recuperar_base_danada.dart';
import '../nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import '../adaptadores/entrada/aplicacion_fer_te_lo_trae.dart';
import '../adaptadores/entrada/dependencias.dart';
import '../tema_de_la_aplicacion.dart';
import '../adaptadores/entrada/idioma_de_la_aplicacion.dart';

/// Abre la base y, según lo que encuentre, muestra la aplicación o dice qué pasa.
class ArranqueFerTeLoTrae extends StatefulWidget {
  const ArranqueFerTeLoTrae({
    required this.abrir,
    required this.componer,
    required this.recuperar,
    required this.reloj,
    required this.bloquearCapturas,
    super.key,
  });

  final Future<ResultadoDeApertura> Function({bool comoInstalacionNueva}) abrir;
  final Future<Dependencias> Function(Database db) componer;
  final RecuperarBaseDanada recuperar;
  final Reloj reloj;

  /// El mismo que recibe la aplicación.
  final Future<void> Function(bool bloquear) bloquearCapturas;

  @override
  State<ArranqueFerTeLoTrae> createState() => _ArranqueFerTeLoTraeState();
}

class _ArranqueFerTeLoTraeState extends State<ArranqueFerTeLoTrae> {
  /// Nulo mientras se abre.
  ResultadoDeApertura? _resultado;
  Dependencias? _dependencias;

  /// Cambia cada vez que se vuelve a armar la aplicación, para que no arrastre pantallas.
  int _vez = 0;

  /// Que, con el disco sin dejar leer, se eligió recuperar en vez de reintentar.
  bool _recuperando = false;

  /// Después de apartar la dañada se abre como instalación nueva, aunque haya copias.
  bool _nueva = false;

  /// La abierta, para cerrarla antes de poner una copia encima.
  Database? _db;

  /// Si en la instalación se puede ofrecer una copia de este equipo, y si se está en eso.
  bool _hayCopias = false;
  bool _copiando = false;

  @override
  void initState() {
    super.initState();
    _abrir();
  }

  Future<(ResultadoDeApertura, Dependencias?)> _intentar() async {
    try {
      final ResultadoDeApertura resultado = await widget.abrir(comoInstalacionNueva: _nueva);
      if (resultado is! BaseAbierta) {
        return (resultado, null);
      }
      try {
        final Dependencias dependencias = await widget.componer(resultado.db);
        _db = resultado.db;
        _hayCopias = dependencias.equipoVacio && !dependencias.hayUsuarios && await _hayQueUsar();
        return (resultado, dependencias);
      } catch (_) {
        await resultado.db.close();
        rethrow;
      }
    } catch (error) {
      dejarRastro('No se pudo abrir la aplicación', error);
      return (const AperturaFallida(), null);
    }
  }

  Future<bool> _hayQueUsar() async {
    try {
      return (await widget.recuperar.copias()).any((CopiaGuardada c) => c.esquema != null);
    } catch (error) {
      dejarRastro('No se pudieron revisar las copias', error);
      return false;
    }
  }

  Future<void> _usarCopia() async {
    setState(() {
      _resultado = null;
      _dependencias = null;
      _vez++;
    });
    try {
      await _db?.close();
    } catch (error) {
      dejarRastro('No se pudo cerrar la base', error);
    }
    if (mounted) {
      setState(() => _copiando = true);
    }
  }

  Future<void> _abrir() async {
    setState(() {
      _resultado = null;
      _recuperando = false;
      _copiando = false;
    });
    final (ResultadoDeApertura resultado, Dependencias? dependencias) = await _intentar();
    if (mounted) {
      _poner(resultado, dependencias);
    }
  }

  void _poner(ResultadoDeApertura resultado, Dependencias? dependencias) => setState(() {
        _resultado = resultado;
        _dependencias = dependencias;
        _vez++;
      });

  /// Sin quitar la pantalla.
  Future<void> _reintentar() async {
    final ResultadoDeApertura? antes = _resultado;
    final (ResultadoDeApertura resultado, Dependencias? dependencias) = await _intentar();
    if (!mounted) {
      return;
    }
    if (resultado.runtimeType == antes.runtimeType) {
      throw StateError('Sigue igual');
    }
    _poner(resultado, dependencias);
  }

  Widget _recuperacion({required bool falta, VoidCallback? alVolver}) =>
      PantallaDeRecuperacionDeBase(
        recuperar: widget.recuperar,
        reloj: widget.reloj,
        faltaLaBase: falta,
        noSePudoLeer: alVolver != null,
        alVolver: alVolver,
        alRecuperar: _abrir,
        alSeguirConArchivo: () {
          _nueva = true;
          _abrir();
        },
      );

  Widget get _sinAbrir {
    if (_copiando) {
      return PantallaDeRecuperacionDeBase(
        recuperar: widget.recuperar,
        reloj: widget.reloj,
        faltaLaBase: false,
        desdeLaInstalacion: true,
        alVolver: _abrir,
        alRecuperar: () {
          _nueva = false;
          _abrir();
        },
        alSeguirConArchivo: null,
      );
    }
    return switch (_resultado) {
      null => const Scaffold(body: Trabajando('Abriendo…')),
      BaseAbierta() => const SizedBox.shrink(),
      BaseDanada() => _recuperacion(falta: false),
      BaseQueFalta() => _recuperacion(falta: true),
      BaseMasNueva() => const PantallaDeBaseMasNueva(),
      SinCopiaPrevia() => PantallaDeBaseSinAbrir.sinCopiaPrevia(alReintentar: _reintentar),
      AperturaFallida(:final int? codigo) => _recuperando
          ? _recuperacion(falta: false, alVolver: () => setState(() => _recuperando = false))
          : PantallaDeBaseSinAbrir.falloAlAbrir(
              alReintentar: _reintentar,

              alRecuperar: codigo == null || codigo & 0xff == 10
                  ? () => setState(() => _recuperando = true)
                  : null,
            ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final Dependencias? dependencias = _dependencias;
    if (_resultado is BaseAbierta && dependencias != null) {
      return AplicacionFerTeLoTrae(
        dependencias,
        key: ValueKey<int>(_vez),
        alUsarCopia: _hayCopias ? _usarCopia : null,
      );
    }
    return CapturasDePantalla(
      bloquear: widget.bloquearCapturas,
      child: MaterialApp(
        key: ValueKey<String>('sin abrir $_vez'),
        title: 'Fer Te Lo Trae',
        debugShowCheckedModeBanner: false,
        locale: idioma,
        supportedLocales: const <Locale>[idioma],
        localizationsDelegates: textosDelIdioma,
        theme: temaDeLaAplicacion(),
        home: _sinAbrir,
      ),
    );
  }
}
