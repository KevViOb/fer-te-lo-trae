import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/ajustar_numeracion.dart';
import '../../nucleo/aplicacion/casos/consultar_estado_de_respaldos.dart';
import '../../nucleo/aplicacion/casos/exportar_ventas.dart' show GuardadoFallido;
import '../../nucleo/aplicacion/casos/restaurar_respaldo.dart';
import '../../nucleo/aplicacion/casos/sacar_respaldo.dart';
import '../../nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import '../../nucleo/aplicacion/puertos/salida/estado_de_respaldos.dart';
import '../../nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import '../../nucleo/dominio/numeracion/dispositivo.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'boton_de_inicio.dart';
import 'comunes_de_usuarios.dart';
import 'dialogo_de_contrasena.dart';
import 'pantalla_de_numeracion.dart';
import 'pantalla_de_restauracion.dart';
import 'rastro_de_fallo.dart';
import 'textos_de_respaldo.dart';
import 'titulo_de_barra.dart';

/// Sacar y restaurar respaldos.
class PantallaDeRespaldos extends StatefulWidget {
  const PantallaDeRespaldos({
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.sacar,
    required this.restaurar,
    required this.ajustar,
    required this.equipo,
    required this.mantenerEncendida,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarEstadoDeRespaldos consultar;
  final SacarRespaldo sacar;
  final RestaurarRespaldo restaurar;
  final AjustarNumeracion ajustar;
  final Future<Dispositivo?> Function() equipo;
  final Future<void> Function(bool encendida) mantenerEncendida;

  @override
  State<PantallaDeRespaldos> createState() => _PantallaDeRespaldosState();
}

class _PantallaDeRespaldosState extends State<PantallaDeRespaldos> {
  /// Nulo mientras se revisa el rol.
  bool? _puede;
  String? _rechazo;

  ResumenDeRespaldos? _resumen;
  bool _sinResumen = false;

  bool _ocupado = false;
  String? _trabajando;
  String? _aviso;
  String? _error;

  @override
  void initState() {
    super.initState();
    _entrar();
  }

  Future<void> _entrar() async {
    String? porQueNo;
    try {
      porQueNo = await widget.controlDeAcceso
          .rechazoPorRol(widget.sesion, Accion.exportarRespaldo);
    } catch (fallo) {
      dejarRastro('No se pudo revisar el permiso', fallo);
      porQueNo = 'No se pudo revisar su permiso. Vuelva a entrar.';
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _puede = porQueNo == null;
      _rechazo = porQueNo;
    });
    if (porQueNo == null) {
      await _consultar();
    }
  }

  Future<void> _consultar() async {
    try {
      final ResumenDeRespaldos resumen = await widget.consultar.ejecutar();
      if (mounted) {
        setState(() {
          _resumen = resumen;
          _sinResumen = false;
        });
      }
    } catch (fallo) {
      dejarRastro('No se pudo leer el último respaldo', fallo);
      if (mounted) {
        setState(() => _sinResumen = true);
      }
    }
  }

  Future<void> _sacar() async {
    if (_ocupado) {
      return;
    }
    setState(() {
      _ocupado = true;
      _aviso = null;
      _error = null;
    });

    try {
      final (:PermisoSensible? permiso, :String porQueNo, :String? contrasena) =
          await autorizarConContrasena(context,
              controlDeAcceso: widget.controlDeAcceso,
              sesion: widget.sesion,
              accion: Accion.exportarRespaldo,
              motivo: 'sacar un respaldo', alEscribirla: () {
        if (mounted) {
          setState(() => _trabajando = 'Comprobando…');
        }
      });
      if (permiso == null || contrasena == null) {
        _decir(error: porQueNo);
        return;
      }
      if (mounted) {
        setState(() => _trabajando = 'Armando el respaldo…');
      }
      await _encender(true);
      final ResultadoDeGuardado resultado = await widget.sacar.ejecutar(
        permiso: permiso,
        idUsuario: widget.sesion.idUsuario,
        contrasena: contrasena,
      );
      _decir(
        aviso: resultado == ResultadoDeGuardado.guardado
            ? 'El respaldo quedó guardado. Lleve el archivo fuera de este equipo, por ejemplo a una '
                'memoria USB: si este equipo se daña, ahí sigue.'
            : 'No se guardó ningún respaldo.',
      );
    } on GuardadoFallido {
      _decir(
          error: 'No se pudo guardar el respaldo. Si apareció un archivo nuevo, puede haber quedado '
              'incompleto: bórrelo. Intente de nuevo.');
    } on RespaldoSinComprobar {
      _decir(error: 'El respaldo no salió bien y no se guardó nada. Intente de nuevo.');
    } on ContrasenaNoVerificada {
      _decir(error: 'La contraseña no es correcta.');
    } on RespaldoDemasiadoGrande {
      _decir(error: 'El respaldo salió demasiado grande y no se guardó nada. Avise a quien le da '
          'soporte.');
    } catch (fallo) {
      dejarRastro('No se pudo sacar el respaldo', fallo);
      _decir(error: 'No se pudo sacar el respaldo. Intente de nuevo.');
    } finally {
      await _encender(false);
      if (mounted) {
        setState(() {
          _ocupado = false;
          _trabajando = null;
        });
        await _consultar();
      }
    }
  }

  void _decir({String? aviso, String? error}) {
    if (mounted) {
      setState(() {
        _aviso = aviso;
        _error = error;
      });
    }
  }

  Future<void> _encender(bool encendida) async {
    try {
      await widget.mantenerEncendida(encendida);
    } catch (fallo) {
      dejarRastro('No se pudo cambiar la pantalla encendida', fallo);
    }
  }

  Future<void> _restaurar() async {
    if (_ocupado) {
      return;
    }
    setState(() {
      _ocupado = true;
      _aviso = null;
      _error = null;
    });
    try {
      if (!await widget.restaurar.estaVacio()) {
        _decir(error: textoDeEquipoConDatos);
        return;
      }
      if (!mounted) {
        return;
      }
      bool restaurado = false;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (BuildContext pagina) => PantallaDeRestauracion(
          restaurar: widget.restaurar,
          mantenerEncendida: widget.mantenerEncendida,
          preparar: (ContenidoDeRespaldo contenido) => _preparar(pagina, contenido),
          alRestaurar: () {
            restaurado = true;
            Navigator.of(pagina).pop();
          },
          alSalir: () => Navigator.of(pagina).pop(),
        ),
      ));
      if (restaurado && mounted) {
        await _ponerNumero();
        await _consultar();
      }
    } catch (fallo) {
      dejarRastro('No se pudo revisar el equipo', fallo);
      _decir(error: 'No se pudo revisar este equipo. Intente de nuevo.');
    } finally {
      if (mounted) {
        setState(() => _ocupado = false);
      }
    }
  }

  Future<Preparado> _preparar(BuildContext pagina, ContenidoDeRespaldo contenido) async {
    final (:PermisoSensible? permiso, :String porQueNo, contrasena: _) =
        await autorizarConContrasena(pagina,
            controlDeAcceso: widget.controlDeAcceso,
            sesion: widget.sesion,
            accion: Accion.restaurarRespaldo,
            motivo: 'restaurar el respaldo');
    if (permiso == null) {
      return (porQueNo: porQueNo, poner: null);
    }
    return (
      porQueNo: null,
      poner: () => widget.restaurar
          .conPermiso(contenido, permiso: permiso, idUsuario: widget.sesion.idUsuario),
    );
  }

  Future<void> _abrirNumero() async {
    if (_ocupado) {
      return;
    }
    setState(() => _ocupado = true);
    await _ponerNumero();
    if (mounted) {
      setState(() => _ocupado = false);
    }
  }

  Future<void> _ponerNumero() => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PantallaDeNumeracion(
          sesion: widget.sesion,
          controlDeAcceso: widget.controlDeAcceso,
          ajustar: widget.ajustar,
          equipo: widget.equipo,
        ),
      ));

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_ocupado,
      child: Scaffold(
        appBar: AppBar(
          title: const TituloDeBarra('Respaldos'),
          automaticallyImplyLeading: !_ocupado,
          actions: <Widget>[BotonDeInicio(porQueNo: _ocupado ? 'Hay un respaldo en curso: espere a que termine.' : null)],
        ),
        body: HojaDeFormulario(children: _contenidoDePantalla(context)),
      ),
    );
  }

  List<Widget> _contenidoDePantalla(BuildContext context) {
    if (_puede == null) {
      return const <Widget>[Center(child: CircularProgressIndicator())];
    }
    if (_puede == false) {
      return <Widget>[Aviso.error(_rechazo)];
    }
    final DateTime? ultimo = _resumen?.ultimoSacado;
    return <Widget>[
      if (_sinResumen) ...<Widget>[
        const Text('No se pudo revisar cuándo se sacó el último respaldo.'),
        TextButton(onPressed: _consultar, child: const Text('Reintentar')),
      ] else if (_resumen != null)
        Text(
          ultimo == null
              ? 'Todavía no se ha sacado ningún respaldo desde este equipo.'
              : 'Último respaldo: ${diaYHora(ultimo)}.',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      const SizedBox(height: 16),
      const Text('El archivo se abre con la contraseña del propietario de hoy. Si después la cambia, '
          'este archivo sigue con la de hoy. Si la olvida, no lo puede abrir nadie.'),
      Aviso(_aviso),
      Aviso.error(_error),
      if (_trabajando != null) Trabajando(_trabajando!),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _ocupado ? null : _sacar,
        child: const Text('Sacar un respaldo'),
      ),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: _ocupado ? null : _restaurar,
        child: const Text('Restaurar un respaldo'),
      ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: _ocupado ? null : _abrirNumero,
        child: const Text('Poner el último número entregado'),
      ),
    ];
  }
}
