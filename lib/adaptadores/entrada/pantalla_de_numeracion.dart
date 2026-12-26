import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../nucleo/aplicacion/casos/ajustar_numeracion.dart';
import '../../nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import '../../nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import '../../nucleo/dominio/numeracion/dispositivo.dart';
import '../../nucleo/dominio/numeracion/numero_de_documento.dart';
import '../../nucleo/dominio/numeracion/serie_de_numeracion.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'boton_de_inicio.dart';
import 'comunes_de_usuarios.dart';
import 'dialogo_de_contrasena.dart';
import 'numero_escrito.dart';
import 'rastro_de_fallo.dart';
import 'titulo_de_barra.dart';

/// Poner el último número ya entregado, para no repetirlo.
class PantallaDeNumeracion extends StatefulWidget {
  const PantallaDeNumeracion({
    required this.sesion,
    required this.controlDeAcceso,
    required this.ajustar,
    required this.equipo,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final AjustarNumeracion ajustar;

  /// El de este equipo, para decir cuáles son sus números.
  final Future<Dispositivo?> Function() equipo;

  @override
  State<PantallaDeNumeracion> createState() => _PantallaDeNumeracionState();
}

class _PantallaDeNumeracionState extends State<PantallaDeNumeracion> {
  final Map<SerieDeNumeracion, TextEditingController> _campos =
      <SerieDeNumeracion, TextEditingController>{
    for (final SerieDeNumeracion s in SerieDeNumeracion.values) s: TextEditingController(),
  };

  bool _ocupado = false;
  final List<String> _mensajes = <String>[];
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final TextEditingController campo in _campos.values) {
      campo.addListener(() => setState(() {}));
    }
  }

  bool get _hayAlgoEscrito => _campos.values.any((TextEditingController c) => c.text.isNotEmpty);

  Future<void> _salir() async {
    if (await confirmarSalida(context, queSePierde: 'Los números que escribió se pierden.') &&
        mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    for (final TextEditingController c in _campos.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _guardar() async {
    if (_ocupado) {
      return;
    }
    final Map<SerieDeNumeracion, int> numeros = <SerieDeNumeracion, int>{
      for (final MapEntry<SerieDeNumeracion, TextEditingController> campo in _campos.entries)
        if (numeroEscrito(campo.value.text) case final int numero) campo.key: numero,
    };
    if (numeros.isEmpty) {
      setState(() => _error = 'Escriba al menos un número.');
      return;
    }
    setState(() {
      _ocupado = true;
      _error = null;
      _mensajes.clear();
    });
    try {
      final (:PermisoSensible? permiso, :String porQueNo, contrasena: _) =
          await autorizarConContrasena(context,
              controlDeAcceso: widget.controlDeAcceso,
              sesion: widget.sesion,
              accion: Accion.restaurarRespaldo,
              motivo: 'poner el último número entregado');
      if (permiso == null) {
        _decir(porQueNo);
        return;
      }
      for (final MapEntry<SerieDeNumeracion, int> numero in numeros.entries) {
        await _ajustar(permiso, numero.key, numero.value);
      }
    } catch (fallo) {
      dejarRastro('No se pudo poner el número', fallo);
      _decir('No se pudo guardar. Intente de nuevo.');
    } finally {
      if (mounted) {
        setState(() => _ocupado = false);
      }
    }
  }

  void _decir(String error) {
    if (mounted) {
      setState(() => _error = error);
    }
  }

  Future<void> _ajustar(PermisoSensible permiso, SerieDeNumeracion serie, int numero,
      {bool confirmado = false}) async {
    final String documento = serie == SerieDeNumeracion.facturas ? 'facturas' : 'cotizaciones';
    final String presentado = NumeroDeDocumento(serie: serie, valor: numero).presentado;
    final ResultadoDeAjuste resultado;
    try {
      resultado = await widget.ajustar.ejecutar(
        permiso: permiso,
        idUsuario: widget.sesion.idUsuario,
        serie: serie,
        numero: numero,
        confirmado: confirmado,
      );
    } on NumeroFueraDelTramo {
      final BloqueDeNumeracion? bloque = (await widget.equipo())?.bloque;
      final String rango = bloque == null
          ? ''
          : ': van de ${NumeroDeDocumento(serie: serie, valor: bloque.desde).presentado} a '
              '${NumeroDeDocumento(serie: serie, valor: bloque.hasta).presentado}';
      _anotar('El número de $documento no es de los de este equipo$rango. No se cambió.');
      return;
    }
    if (!mounted) {
      return;
    }
    switch (resultado) {
      case NumeroAjustado():
        _campos[serie]!.clear();
        _anotar('Quedó $presentado como último número entregado de $documento.');
      case NumeroYaEntregado(:final int ultimo):
        _anotar('En $documento ya se cuenta hasta el '
            '${NumeroDeDocumento(serie: serie, valor: ultimo).presentado}. Nunca se vuelve atrás.');
      case HayQueConfirmar(:final int salto):
        if (await _confirmarSalto(documento, presentado, salto) && mounted) {
          await _ajustar(permiso, serie, numero, confirmado: true);
        } else {
          _anotar('No se cambió el número de $documento.');
        }
    }
  }

  void _anotar(String mensaje) {
    if (mounted) {
      setState(() => _mensajes.add(mensaje));
    }
  }

  Future<bool> _confirmarSalto(String documento, String presentado, int salto) async =>
      await showDialog<bool>(
        context: context,

        builder: (BuildContext dialogo) => AlertDialog(
          scrollable: true,
          title: const Text('Son muchos números'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text('Con $presentado en $documento se saltan $salto números, que ya no se van a '
                  'usar. ¿Es el número correcto?'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(dialogo).pop(true),
                child: const Text('Sí, es correcto'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogo).pop(false),
                child: const Text('No, revisar'),
              ),
            ],
          ),
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_ocupado && !_hayAlgoEscrito,
      onPopInvokedWithResult: (bool hecho, Object? _) {
        if (!hecho && !_ocupado) {
          _salir();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const TituloDeBarra('Último número'),
          actions: <Widget>[BotonDeInicio(porQueNo: _ocupado ? 'Se está guardando: espere a que termine.' : null)],
        ),
        body: HojaDeFormulario(
          children: <Widget>[
            const Text('Si después del respaldo se entregaron facturas o cotizaciones desde este '
                'equipo, escriba el último número de cada una. Deje en blanco lo que no haga falta.'),
            const SizedBox(height: 16),
            for (final SerieDeNumeracion serie in SerieDeNumeracion.values) ...<Widget>[
              TextField(
                key: Key('ultimo_${serie.clave}'),
                controller: _campos[serie],
                enabled: !_ocupado,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: serie == SerieDeNumeracion.facturas
                      ? 'Última factura'
                      : 'Última cotización',
                ),
              ),
              const SizedBox(height: 12),
            ],
            for (final String mensaje in _mensajes) Aviso(mensaje),
            Aviso.error(_error),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _ocupado ? null : _guardar,
              child: const Text('Guardar'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _ocupado ? null : () => Navigator.of(context).maybePop(),
              child: const Text('Terminar'),
            ),
          ],
        ),
      ),
    );
  }
}
