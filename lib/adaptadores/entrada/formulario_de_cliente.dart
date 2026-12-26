import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
import '../../nucleo/aplicacion/casos/editar_cliente.dart';
import '../../nucleo/aplicacion/casos/registrar_cliente.dart';
import '../../nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import '../../nucleo/dominio/cliente/buscador_de_clientes.dart';
import '../../nucleo/dominio/cliente/cliente.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';

import 'boton_de_inicio.dart';
import 'titulo_de_barra.dart';

/// Lo que hace falta para editar un cliente.
typedef EdicionDeCliente = ({EditarCliente editar, Cliente existente});

/// El alta y la edición de un cliente.
class FormularioDeCliente extends StatefulWidget {
  const FormularioDeCliente({
    required this.sesion,
    required this.controlDeAcceso,
    required this.registrar,
    this.edicion,
    this.inicial,
    this.verCompras,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final RegistrarCliente registrar;

  /// Nulo para dar de alta; con el caso de uso y el cliente, edita el suyo conservando su código.
  final EdicionDeCliente? edicion;

  /// Lo que se estaba buscando cuando no apareció nadie.
  final String? inicial;

  /// Abre lo que compró el cliente que se edita.
  final Future<void> Function(BuildContext context, Cliente cliente)? verCompras;

  bool get esEdicion => edicion != null;

  @override
  State<FormularioDeCliente> createState() => _FormularioDeClienteState();
}

/// Ancho máximo del formulario en pantalla ancha, para que los campos no se estiren a lo largo de
/// un monitor.
const double _anchoMaximoDelFormulario = 480;

enum _Campo { nombre, whatsapp, correo }

/// Los de un número de Costa Rica sin el prefijo del país.
const int _digitosDeUnTelefono = 8;

class _FormularioDeClienteState extends State<FormularioDeCliente> {
  late final TextEditingController _nombre =
      TextEditingController(text: widget.edicion?.existente.nombre ?? _sugeridoPara(_Campo.nombre));
  late final TextEditingController _whatsapp = TextEditingController(
      text: widget.edicion?.existente.whatsapp ?? _sugeridoPara(_Campo.whatsapp));
  late final TextEditingController _correo = TextEditingController(
      text: widget.edicion?.existente.correo ?? _sugeridoPara(_Campo.correo));

  /// [FormularioDeCliente.inicial] si le toca a [campo]; vacío si no.
  String _sugeridoPara(_Campo campo) {
    final String? inicial = widget.inicial;
    if (inicial == null) {
      return '';
    }
    final _Campo? destino;
    if (inicial.contains('@')) {
      destino = _Campo.correo;
    } else if (!BuscadorDeClientes.esNumero(inicial)) {
      destino = _Campo.nombre;
    } else {
      final bool esTelefono =
          BuscadorDeClientes.digitosDe(inicial).length >= _digitosDeUnTelefono;
      destino = esTelefono ? _Campo.whatsapp : null;
    }
    return campo == destino ? inicial : '';
  }

  /// El cliente que se edita, como se leyó la última vez.
  late Cliente? _leido = widget.edicion?.existente;

  String? _error;
  bool _guardando = false;

  /// Lo que compró ya está abierto.
  bool _viendoCompras = false;

  @override
  void dispose() {
    _nombre.dispose();
    _whatsapp.dispose();
    _correo.dispose();
    super.dispose();
  }

  /// El permiso se pide al control de acceso y llega por parámetro al caso de uso.
  Future<void> _guardar() async {
    setState(() {
      _error = null;
      _guardando = true;
    });

    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.administrarClientes,
      );

      switch (permiso) {
        case Denegado(motivo: final String motivo):
          setState(() => _error = motivo);
        case PermisoSimple():
          await _aplicar(permiso);
        case PermisoSensible():

          setState(() => _error = 'La política de acceso cambió y esta pantalla no la atiende');
      }
    } on ClienteCambiado catch (fallo) {
      if (mounted) {
        _mostrarLoActual(fallo.actual);
      }
    } on NombreDeClienteVacio {
      setState(() => _error = 'El cliente necesita un nombre para guardarse');
    } on SinCodigosDisponibles catch (fallo) {
      setState(() => _error = fallo.motivo);
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      setState(() => _error = 'No se pudo guardar el cliente. Intente de nuevo.');
    } finally {
      if (mounted) {
        setState(() => _guardando = false);
      }
    }
  }

  /// Abre encima y con el cliente como está guardado.
  Future<void> _verCompras() async {
    if (_viendoCompras) {
      return;
    }
    _viendoCompras = true;
    await widget.verCompras!(context, _leido!);
    _viendoCompras = false;
  }

  /// Otra ventana lo cambió.
  void _mostrarLoActual(Cliente actual) {
    setState(() {
      _leido = actual;
      _nombre.text = actual.nombre;
      _whatsapp.text = actual.whatsapp ?? '';
      _correo.text = actual.correo ?? '';
      _error = 'Otra ventana cambió este cliente. Revise los datos y corrija de nuevo.';
    });
  }

  Future<void> _aplicar(PermisoSimple permiso) async {
    final DatosDeCliente datos = DatosDeCliente(
      nombre: _nombre.text,
      whatsapp: _whatsapp.text,
      correo: _correo.text,
    );

    final Cliente resultado = switch (widget.edicion) {
      null => await widget.registrar.ejecutar(permiso, widget.sesion.idUsuario, datos),
      (editar: final EditarCliente editar, existente: _) =>
        await editar.ejecutar(permiso, widget.sesion.idUsuario, _leido!, datos),
    };

    if (mounted) {
      Navigator.of(context).pop(resultado);
    }
  }

  bool get _hayCambios =>
      _nombre.text != (_leido?.nombre ?? _sugeridoPara(_Campo.nombre)) ||
      _whatsapp.text != (_leido == null ? _sugeridoPara(_Campo.whatsapp) : _leido!.whatsapp ?? '') ||
      _correo.text != (_leido == null ? _sugeridoPara(_Campo.correo) : _leido!.correo ?? '');

  Future<void> _salir() async {
    if (_guardando) {
      return;
    }
    if (_hayCambios &&
        !await confirmarSalida(context, queSePierde: 'Lo que escribió del cliente se pierde.')) {
      return;
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (bool hecho, Object? _) {
        if (!hecho) {
          _salir();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: TituloDeBarra(widget.esEdicion ? 'Editar cliente' : 'Nuevo cliente'),
          actions: <Widget>[BotonDeInicio(porQueNo: _guardando ? 'Se está guardando: espere a que termine.' : null)],
        ),
        body: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints medidas) =>
              medidas.maxWidth >= anchoDeEscritorio ? _ancha() : _angosta(),
        ),
      ),
    );
  }

  /// En el teléfono, los campos van apilados y guardar queda abajo, al alcance del pulgar.
  Widget _angosta() => Column(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(children: _campos()),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(width: double.infinity, child: _botonDeGuardar()),
            ),
          ),
        ],
      );

  /// En pantalla ancha, el mismo formulario centrado y con ancho máximo.
  Widget _ancha() => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _anchoMaximoDelFormulario),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                ..._campos(),
                const SizedBox(height: 24),
                SizedBox(width: double.infinity, child: _botonDeGuardar()),
              ],
            ),
          ),
        ),
      );

  /// Los mismos campos en las dos disposiciones.
  List<Widget> _campos() => <Widget>[
        if (widget.edicion case (editar: _, existente: final Cliente existente)) ...<Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Código ${existente.codigo.presentado}'),
          ),
          const SizedBox(height: 16),
          if (widget.verCompras != null) ...<Widget>[
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _guardando ? null : _verCompras,
                child: const Text('Ver lo que compró'),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ],
        TextField(
          controller: _nombre,
          decoration: const InputDecoration(
            labelText: 'Nombre',
            helperText: 'Es lo único obligatorio',
          ),
          textInputAction: TextInputAction.next,
          autofocus: true,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _whatsapp,
          decoration: const InputDecoration(labelText: 'WhatsApp (opcional)'),
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _correo,
          decoration: const InputDecoration(labelText: 'Correo (opcional)'),
          keyboardType: TextInputType.emailAddress,
          onSubmitted: (_) => _guardar(),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 16),
          Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ];

  Widget _botonDeGuardar() => FilledButton(
        onPressed: _guardando ? null : _guardar,
        child: Text(widget.esEdicion ? 'Guardar cambios' : 'Registrar cliente'),
      );
}
