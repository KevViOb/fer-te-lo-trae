import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
import '../../nucleo/aplicacion/casos/consultar_padron.dart';
import '../../nucleo/aplicacion/casos/editar_cliente.dart';
import '../../nucleo/aplicacion/casos/registrar_cliente.dart';
import '../../nucleo/dominio/cliente/buscador_de_clientes.dart';
import '../../nucleo/dominio/cliente/cliente.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'boton_de_inicio.dart';
import 'formulario_de_cliente.dart';
import 'tarjeta_de_fila.dart';
import 'titulo_de_barra.dart';

/// Encontrar, ver y corregir clientes.
class PantallaDeClientes extends StatefulWidget {
  const PantallaDeClientes({
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.registrar,
    required this.editar,
    this.verCompras,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarPadron consultar;
  final RegistrarCliente registrar;
  final EditarCliente editar;
  final Future<void> Function(BuildContext context, Cliente cliente)? verCompras;

  @override
  State<PantallaDeClientes> createState() => _PantallaDeClientesState();
}

class _PantallaDeClientesState extends State<PantallaDeClientes> {
  final TextEditingController _buscado = TextEditingController();

  /// Nulo mientras no se haya leído.
  BuscadorDeClientes? _padron;
  List<Cliente> _visibles = const <Cliente>[];
  String? _rechazo;
  bool _fallo = false;

  /// Hay un formulario abierto.
  bool _abriendo = false;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  @override
  void dispose() {
    _buscado.dispose();
    super.dispose();
  }

  Future<void> _leer() async {
    try {
      final Permiso permiso = await widget.controlDeAcceso.autorizar(
        widget.sesion,
        Accion.administrarClientes,
      );
      switch (permiso) {
        case Denegado(motivo: final String motivo):
          if (mounted) {
            setState(() => _rechazo = motivo);
          }
        case PermisoSimple():
          final List<Cliente> clientes = await widget.consultar.ejecutar(
            permiso: permiso,
            idUsuario: widget.sesion.idUsuario,
          );
          if (mounted) {
            setState(() {
              _padron = BuscadorDeClientes(clientes);
              _filtrar();
            });
          }
        case PermisoSensible():

          if (mounted) {
            setState(
                () => _rechazo = 'La política de acceso cambió y esta pantalla no la atiende');
          }
      }
    } on PermisoInvalido {
      rethrow;
    } catch (_) {
      if (mounted) {
        setState(() => _fallo = true);
      }
    }
  }

  Future<void> _reintentar() async {
    setState(() {
      _fallo = false;
      _padron = null;
    });
    await _leer();
  }

  void _filtrar() {
    final BuscadorDeClientes? padron = _padron;
    if (padron == null) {
      return;
    }
    _visibles = BuscadorDeClientes.hayQueBuscar(_buscado.text)
        ? padron.buscar(_buscado.text)
        : padron.todos;
  }

  Future<void> _abrir(FormularioDeCliente formulario) async {
    if (_abriendo) {
      return;
    }
    _abriendo = true;
    await Navigator.of(context).push<Cliente>(
      MaterialPageRoute<Cliente>(builder: (_) => formulario),
    );
    _abriendo = false;

    if (mounted) {
      await _leer();
    }
  }

  Future<void> _registrar() {
    final String escrito = _buscado.text.trim();
    return _abrir(
      FormularioDeCliente(
        sesion: widget.sesion,
        controlDeAcceso: widget.controlDeAcceso,
        registrar: widget.registrar,
        inicial: _visibles.isEmpty && BuscadorDeClientes.hayQueBuscar(escrito) ? escrito : null,
      ),
    );
  }

  Future<void> _editar(Cliente cliente) => _abrir(
        FormularioDeCliente(
          sesion: widget.sesion,
          controlDeAcceso: widget.controlDeAcceso,
          registrar: widget.registrar,
          edicion: (editar: widget.editar, existente: cliente),
          verCompras: widget.verCompras,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final bool hayTeclado = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      appBar: AppBar(
        title: const TituloDeBarra('Clientes'),
        actions: const <Widget>[BotonDeInicio()],
      ),
      body: SafeArea(child: AnchoDeContenido(child: _cuerpo(hayTeclado))),
    );
  }

  Widget _cuerpo(bool hayTeclado) {
    final String? rechazo = _rechazo;
    if (rechazo != null) {
      return _aviso(rechazo);
    }
    if (_fallo) {
      return _aviso(
        'No se pudieron leer los clientes. Intente de nuevo.',
        boton: FilledButton(onPressed: _reintentar, child: const Text('Reintentar')),
      );
    }
    final BuscadorDeClientes? padron = _padron;
    if (padron == null) {
      return _aviso('Cargando…');
    }

    final Widget registrar =
        FilledButton(onPressed: _registrar, child: const Text('Registrar cliente'));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(16, hayTeclado ? 0 : 8, 16, hayTeclado ? 0 : 8),
          child: TextField(
            key: const Key('buscar-en-clientes'),
            controller: _buscado,

            decoration: InputDecoration(
              labelText: hayTeclado ? null : 'Buscar',
              hintText: hayTeclado ? 'Buscar' : 'Nombre, código, WhatsApp o correo',
              isDense: hayTeclado,
            ),
            onChanged: (String _) => setState(_filtrar),
          ),
        ),
        Expanded(
          child: _visibles.isEmpty
              ? _aviso(
                  padron.todos.isEmpty
                      ? 'Todavía no hay clientes.'
                      : 'Ningún cliente coincide con lo escrito.',
                  boton: hayTeclado ? registrar : null,
                )
              : ListView.builder(
                  itemCount: _visibles.length + (hayTeclado ? 1 : 0),
                  itemBuilder: (BuildContext context, int i) => i < _visibles.length
                      ? _fila(_visibles[i], compacta: hayTeclado)
                      : Padding(padding: const EdgeInsets.all(16), child: registrar),
                ),
        ),

        if (!hayTeclado)
          Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: registrar),
      ],
    );
  }

  Widget _fila(Cliente cliente, {required bool compacta}) {
    final String? whatsapp = cliente.whatsapp;
    return TarjetaDeFila(
      clave: Key('cliente-${cliente.id}'),
      compacta: compacta,
      titulo: cliente.nombre,
      detalles: <String>[
        <String>['Cliente ${cliente.codigo.presentado}', ?whatsapp].join(' · '),
      ],
      alTocar: () => _editar(cliente),
    );
  }

  Widget _aviso(String mensaje, {Widget? boton}) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: <Widget>[
              Text(mensaje, textAlign: TextAlign.center),
              if (boton != null) ...<Widget>[const SizedBox(height: 16), boton],
            ],
          ),
        ),
      );
}
