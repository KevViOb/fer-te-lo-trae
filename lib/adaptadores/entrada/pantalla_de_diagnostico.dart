import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../nucleo/aplicacion/casos/consultar_diagnostico.dart';
import '../../nucleo/aplicacion/casos/guardia_de_soporte.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'boton_de_inicio.dart';
import 'comunes_de_usuarios.dart';
import 'rastro_de_fallo.dart';
import 'titulo_de_barra.dart';
import 'vigilancia_de_soporte.dart';

/// Cómo está el equipo, para mandárselo a alguien.
class PantallaDeDiagnostico extends StatefulWidget {
  const PantallaDeDiagnostico({
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.vigilancia,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarDiagnostico consultar;
  final VigilanciaDeSoporte vigilancia;

  @override
  State<PantallaDeDiagnostico> createState() => _PantallaDeDiagnosticoState();
}

class _PantallaDeDiagnosticoState extends State<PantallaDeDiagnostico> {
  Diagnostico? _visto;
  String? _error;
  bool _copiando = false;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  /// El permiso, o nulo con el motivo ya puesto en pantalla.
  Future<PermisoConcedido?> _permiso() async {
    final Permiso permiso =
        await widget.controlDeAcceso.autorizar(widget.sesion, Accion.diagnosticar);
    if (permiso case Denegado(motivo: final String motivo)) {
      if (mounted) {
        setState(() => _error = motivo);
      }
      return null;
    }
    return permiso as PermisoConcedido;
  }

  Future<void> _leer() async {
    setState(() {
      _visto = null;
      _error = null;
    });
    try {
      final PermisoConcedido? permiso = await _permiso();
      if (permiso == null) {
        return;
      }
      final Diagnostico visto = await widget.consultar
          .ejecutar(permiso: permiso, idUsuario: widget.sesion.idUsuario);
      if (mounted) {
        setState(() => _visto = visto);
      }
    } on SoporteTerminado {
      widget.vigilancia.terminar();
    } on PermisoInvalido {
      rethrow;
    } catch (fallo) {
      dejarRastro('No se pudo leer el diagnóstico', fallo);
      if (mounted) {
        setState(() => _error = 'No se pudo leer el diagnóstico. Intente de nuevo.');
      }
    }
  }

  Future<void> _copiar(Diagnostico visto) async {
    if (_copiando) {
      return;
    }
    _copiando = true;
    String dicho = 'No se pudo copiar. Intente de nuevo.';
    try {
      final PermisoConcedido? permiso = await _permiso();
      if (permiso == null) {
        return;
      }
      final String texto = await widget.consultar
          .copiar(visto, permiso: permiso, idUsuario: widget.sesion.idUsuario);
      await Clipboard.setData(ClipboardData(text: texto));
      dicho = 'Copiado.';
    } on SoporteTerminado {
      widget.vigilancia.terminar();
      return;
    } on PermisoInvalido {
      rethrow;
    } catch (fallo) {
      dejarRastro('No se pudo copiar el diagnóstico', fallo);
    } finally {
      _copiando = false;
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(dicho)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const TituloDeBarra('Diagnóstico'),
          actions: const <Widget>[BotonDeInicio()],
        ),
        body: HojaDeFormulario(children: _contenido()),
      );

  List<Widget> _contenido() {
    final String? error = _error;
    if (error != null) {
      return <Widget>[
        Text(error, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton(onPressed: _leer, child: const Text('Reintentar')),
      ];
    }
    final Diagnostico? visto = _visto;
    if (visto == null) {
      return const <Widget>[Center(child: CircularProgressIndicator())];
    }
    final TextTheme letras = Theme.of(context).textTheme;
    return <Widget>[
      for (final RenglonDeDiagnostico renglon in visto.renglones)

        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(renglon.que, style: letras.labelLarge),
                Text(renglon.valor, style: letras.bodyLarge),
              ],
            ),
          ),
        ),
      FilledButton.icon(
        onPressed: () => _copiar(visto),
        icon: const Icon(Icons.copy),
        label: const Text('Copiar'),
      ),
    ];
  }
}
