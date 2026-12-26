import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ancho_de_contenido.dart';
import '../../nucleo/aplicacion/casos/consultar_bitacora.dart';
import '../../nucleo/aplicacion/casos/guardia_de_soporte.dart';
import '../../nucleo/aplicacion/puertos/salida/reloj.dart';
import '../../nucleo/dominio/auditoria/asiento_bitacora.dart';
import '../../nucleo/dominio/auditoria/diferencias.dart';
import '../../nucleo/dominio/auditoria/hecho_asentado.dart';
import '../../nucleo/dominio/auditoria/titulo_de_asiento.dart';
import '../../nucleo/dominio/caja/dia_contable.dart';
import '../../nucleo/dominio/caja/periodo.dart';
import '../../nucleo/seguridad/accion.dart';
import '../../nucleo/seguridad/control_de_acceso.dart';
import '../../nucleo/seguridad/sesion.dart';
import 'boton_de_inicio.dart';
import 'control_de_periodo.dart';
import 'rastro_de_fallo.dart';
import 'textos_del_registro.dart';
import 'titulo_de_barra.dart';
import 'una_sola_vez.dart';
import 'tarjeta_de_fila.dart';
import 'vigilancia_de_soporte.dart';

/// La marca de lo que hizo soporte.
const String _modoSoporte = 'Modo soporte';

const String _noSeSabeElEquipo = 'No se sabe en qué equipo';

/// Cuántos renglones se arman de una vez.
const int _porTanda = 200;

/// Quién y en qué equipo.
String _quien(HechoAsentado hecho) => hecho.loTrajoUnaSincronizacion ? 'Sincronizó' : 'Quién';

String _equipo(HechoAsentado hecho) {
  final String? nombre = hecho.equipo?.nombre;
  if (!hecho.loTrajoUnaSincronizacion) {
    return nombre ?? _noSeSabeElEquipo;
  }
  return 'Llegó a: ${nombre ?? 'no se sabe en qué equipo'}';
}

/// El detalle que se muestra, sin lo que ya se dice aparte.
String _detalle(HechoAsentado hecho, int tope) => hecho.detalleSinMotivo == hecho.codigoDeCliente
    ? ''
    : textoCorto(
        hecho.tipo == AsientoDeExportacion.ventasExportadas ||
                hecho.tipo == AsientoDeExportacion.exportacionSinGuardar
            ? conFechasEnPantalla(hecho.detalleSinMotivo)
            : hecho.detalleSinMotivo,
        tope);

/// El dinero por resolver, un abono por renglón y con el nombre al final, donde no puede hacerse
/// pasar por el código ni por el monto.
List<Widget> _dinero(DineroPorResolver cuenta, NombresDelRegistro nombres) {
  String renglon(String codigo, [String? monto]) {
    final String nombre = textoCorto(nombres.clientes[codigo] ?? '', 60);
    return <String>[codigo, ?monto, if (nombre.isNotEmpty) nombre].join(' · ');
  }

  return <Widget>[
    Text('${textoCorto(cuenta.queEs, 4000)}.'),
    const SizedBox(height: 8),
    Text('A nombre de: '
        '${cuenta.aNombreDe == 'sin cliente' ? cuenta.aNombreDe : renglon(cuenta.aNombreDe)}'),
    const SizedBox(height: 8),
    const Text('Abonado:'),
    for (final AbonoAsentado abono in cuenta.abonos) Text(renglon(abono.codigo, abono.monto)),
  ];
}

/// Revisar quién hizo qué.
class PantallaDeRegistro extends StatefulWidget {
  const PantallaDeRegistro({
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.reloj,
    this.vigilancia,
    super.key,
  });

  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarBitacora consultar;
  final Reloj reloj;

  /// Solo cuando la abre soporte.
  final VigilanciaDeSoporte? vigilancia;

  @override
  State<PantallaDeRegistro> createState() => _PantallaDeRegistroState();
}

/// Lo que una consulta dejó, con lo que se pidió.
typedef _Consulta = ({List<HechoAsentado> hechos, NombresDelRegistro nombres});

class _PantallaDeRegistroState extends State<PantallaDeRegistro> {
  /// El día de calendario de acá y no el contable.
  late DiaContable _elegido =
      DiaContable.delCalendario(widget.reloj.momentoActual.toLocal());
  Granularidad _granularidad = Granularidad.mes;

  /// El período que se está viendo.
  late Periodo _periodo = Periodo.mes(_elegido);
  bool _soloCambios = true;
  bool _filtroAbierto = false;

  _Consulta? _consulta;
  String? _rechazo;
  bool _fallo = false;
  int _cuantos = _porTanda;

  /// Para descartar la respuesta de una consulta que ya se reemplazó por otra.
  int _pedido = 0;

  @override
  void initState() {
    super.initState();
    _consultar();
  }

  Future<void> _consultar() async {
    final int pedido = ++_pedido;
    final Periodo periodo = _periodo;
    final bool soloCambios = _soloCambios;
    bool vigente() => mounted && pedido == _pedido;

    setState(() {
      _consulta = null;
      _fallo = false;
      _cuantos = _porTanda;
    });

    try {
      final Permiso permiso = await widget.controlDeAcceso
          .autorizar(widget.sesion, Accion.consultarBitacora);
      switch (permiso) {
        case Denegado(motivo: final String motivo):
          if (vigente()) {
            setState(() => _rechazo = motivo);
          }
        case PermisoConcedido():
          final String usuario = widget.sesion.idUsuario;
          final List<HechoAsentado> hechos = await widget.consultar
              .ejecutar(permiso, usuario, periodo, soloCambios: soloCambios);
          final NombresDelRegistro nombres = await widget.consultar.nombres(
            permiso,
            usuario,
            personas: hechos.map((HechoAsentado h) => h.idAutor).nonNulls.toSet(),
            codigos: hechos.expand((HechoAsentado h) => h.codigosNombrados).toSet(),
          );
          if (vigente()) {
            setState(() => _consulta = (hechos: hechos, nombres: nombres));
          }
      }
    } on PermisoInvalido {
      rethrow;
    } on SoporteTerminado {
      widget.vigilancia?.terminar();
    } catch (_) {
      if (vigente()) {
        setState(() => _fallo = true);
      }
    }
  }

  void _ver({required bool soloCambios}) {
    _soloCambios = soloCambios;
    _consultar();
  }

  void _buscar() {
    _filtroAbierto = false;
    _periodo = switch (_granularidad) {
      Granularidad.dia => Periodo.dia(_elegido),
      Granularidad.semana => Periodo.semana(_elegido),
      Granularidad.mes => Periodo.mes(_elegido),
      Granularidad.anio => Periodo.anio(_elegido),
    };
    _consultar();
  }

  void _abrirFiltro() => setState(() => _filtroAbierto = !_filtroAbierto);

  /// Antes de mostrar algo ya cargado.
  Future<bool> _sePuedeMostrar() async {
    final VigilanciaDeSoporte? vigilancia = widget.vigilancia;
    if (vigilancia == null) {
      return true;
    }
    try {
      return await vigilancia.sigue() && mounted;
    } catch (error) {
      dejarRastro('No se pudo revisar el modo soporte', error);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No se pudo revisar el modo soporte. Intente de nuevo.')));
      }
      return false;
    }
  }

  Future<void> _verMas() async {
    if (await _sePuedeMostrar()) {
      setState(() => _cuantos += _porTanda);
    }
  }

  Future<void> _abrir(HechoAsentado hecho, NombresDelRegistro nombres) async {
    if (!await _sePuedeMostrar() || !mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _DetalleDelHecho(
          hecho: hecho,
          nombres: nombres,
          sesion: widget.sesion,
          controlDeAcceso: widget.controlDeAcceso,
          consultar: widget.consultar,
          vigilancia: widget.vigilancia,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool angosta = MediaQuery.sizeOf(context).width < anchoDeEscritorio;
    final String? rechazo = _rechazo;

    return Scaffold(
      appBar: AppBar(
        title: const TituloDeBarra('Bitácora'),
        actions: <Widget>[
          if (!angosta && rechazo == null)
            TextButton.icon(
              onPressed: _abrirFiltro,
              icon: const Icon(Icons.filter_list),
              label: const Text('Filtro'),
            ),
          const BotonDeInicio(),
        ],
      ),
      body: AnchoDeContenido(child: rechazo != null ? _Mensaje(rechazo) : _cuerpo()),

      floatingActionButton: angosta && rechazo == null && !_filtroAbierto
          ? FloatingActionButton.extended(
              onPressed: _abrirFiltro,
              icon: const Icon(Icons.filter_list),
              label: const Text('Filtro'),
            )
          : null,
    );
  }

  /// Todo se desplaza junto.
  Widget _cuerpo() {
    final _Consulta? consulta = _consulta;

    return CustomScrollView(
      slivers: <Widget>[
        if (_filtroAbierto)
          SliverToBoxAdapter(
            child: ControlDePeriodo(
              elegido: _elegido,
              granularidad: _granularidad,
              onGranularidad: (Granularidad g) => setState(() => _granularidad = g),
              onDia: (DiaContable d) => setState(() => _elegido = d),
              onBuscar: _buscar,
              onCerrar: _abrirFiltro,
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  children: <Widget>[
                    ChoiceChip(
                      label: const Text('Cambios'),
                      selected: _soloCambios,
                      onSelected: (_) => _ver(soloCambios: true),
                    ),
                    ChoiceChip(
                      label: const Text('Todo'),
                      selected: !_soloCambios,
                      onSelected: (_) => _ver(soloCambios: false),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('Lo que pasó ${descripcionDe(_periodo)}.'),
              ],
            ),
          ),
        ),
        if (_fallo)
          SliverToBoxAdapter(
            child: _Mensaje(
              'No se pudo leer el registro. Intente de nuevo.',
              boton: 'Reintentar',
              alTocar: _consultar,
            ),
          )
        else if (consulta == null)
          const SliverToBoxAdapter(child: _Cargando())
        else if (consulta.hechos.isEmpty)
          SliverToBoxAdapter(
            child: _soloCambios
                ? _Mensaje(
                    'No hubo cambios ${descripcionDe(_periodo)}.',
                    boton: 'Ver todo',
                    alTocar: () => _ver(soloCambios: false),
                  )
                : _Mensaje('No hay nada asentado ${descripcionDe(_periodo)}.'),
          )
        else ...<Widget>[
          SliverList.builder(
            itemCount: math.min(_cuantos, consulta.hechos.length),
            itemBuilder: (BuildContext context, int i) =>
                _renglon(consulta.hechos[i], consulta.nombres),
          ),
          if (consulta.hechos.length > _cuantos)
            SliverToBoxAdapter(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: OutlinedButton(
                    onPressed: _verMas,
                    child: Text('Ver más (faltan ${consulta.hechos.length - _cuantos})'),
                  ),
                ),
              ),
            ),
        ],

        const SliverPadding(padding: EdgeInsets.only(bottom: 96)),
      ],
    );
  }

  Widget _renglon(HechoAsentado hecho, NombresDelRegistro nombres) {
    final String? codigo = hecho.codigoDeCliente;

    final String resumen = _detalle(hecho, 160);
    final String quien = textoCorto(nombres.quien(hecho.idAutor), 80);

    return TarjetaDeFila(
      clave: Key('hecho-${hecho.id}'),
      titulo: tituloDeAsiento(hecho.tipo),
      detalles: <String>[
        '${hecho.loTrajoUnaSincronizacion ? 'Sincronizó: ' : ''}$quien · '
            '${emisionEnLocal(hecho.momento)}',
        _equipo(hecho),
        if (codigo != null) 'Cliente: ${textoCorto(nombres.cliente(codigo), 80)}',
      ],
      marcas: <Widget>[
        if (hecho.enModoSoporte) const MarcaDeEstado(_modoSoporte, resaltada: true),
      ],
      recorte: resumen.isEmpty ? null : resumen,
      alTocar: () => abrirUnaVez(context, () => _abrir(hecho, nombres)),
    );
  }
}

class _Cargando extends StatelessWidget {
  const _Cargando();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
}

/// Un aviso en el medio, con un botón si hay algo que hacer.
class _Mensaje extends StatelessWidget {
  const _Mensaje(this.texto, {this.boton, this.alTocar});

  final String texto;
  final String? boton;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Column(
            children: <Widget>[
              Text(texto, textAlign: TextAlign.center),
              if (boton != null) ...<Widget>[
                const SizedBox(height: 12),
                FilledButton(onPressed: alTocar, child: Text(boton!)),
              ],
            ],
          ),
        ),
      );
}

/// Un hecho entero, con lo que cambió si lo tiene.
class _DetalleDelHecho extends StatefulWidget {
  const _DetalleDelHecho({
    required this.hecho,
    required this.nombres,
    required this.sesion,
    required this.controlDeAcceso,
    required this.consultar,
    required this.vigilancia,
  });

  final VigilanciaDeSoporte? vigilancia;
  final HechoAsentado hecho;
  final NombresDelRegistro nombres;
  final Sesion sesion;
  final ControlDeAcceso controlDeAcceso;
  final ConsultarBitacora consultar;

  @override
  State<_DetalleDelHecho> createState() => _DetalleDelHechoState();
}

class _DetalleDelHechoState extends State<_DetalleDelHecho> {
  /// Lo que cambió y los nombres de los clientes que nombra.
  ({List<Diferencia>? cambios, NombresDelRegistro nombres})? _leido;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.hecho.tieneValores) {
      _leer();
    }
  }

  Future<void> _leer() async {
    setState(() => _error = null);
    try {
      final Permiso permiso = await widget.controlDeAcceso
          .autorizar(widget.sesion, Accion.consultarBitacora);
      switch (permiso) {
        case Denegado(motivo: final String motivo):
          if (mounted) {
            setState(() => _error = motivo);
          }
        case PermisoConcedido():
          final String usuario = widget.sesion.idUsuario;
          final List<Diferencia>? cambios =
              await widget.consultar.diferenciasDe(permiso, usuario, widget.hecho);
          final NombresDelRegistro nombres = await widget.consultar.nombres(
            permiso,
            usuario,
            codigos: <String>{
              for (final CambioElCliente cambio
                  in (cambios ?? <Diferencia>[]).whereType<CambioElCliente>()) ...<String>[
                ?cambio.antes,
                ?cambio.despues,
              ],
            },
          );
          if (mounted) {
            setState(() => _leido = (cambios: cambios, nombres: nombres));
          }
      }
    } on PermisoInvalido {
      rethrow;
    } on SoporteTerminado {
      widget.vigilancia?.terminar();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo leer lo que cambió. Intente de nuevo.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final HechoAsentado hecho = widget.hecho;
    final TextTheme letras = Theme.of(context).textTheme;
    final String? codigo = hecho.codigoDeCliente;
    final DineroPorResolver? dinero = hecho.dinero;
    final String detalle = dinero == null ? _detalle(hecho, 4000) : '';
    final String motivo = textoCorto(hecho.motivo ?? '', 4000);

    return Scaffold(
      appBar: AppBar(
        title: const TituloDeBarra('Detalle'),
        actions: const <Widget>[BotonDeInicio()],
      ),
      body: AnchoDeContenido(child: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(tituloDeAsiento(hecho.tipo), style: letras.titleLarge),
          const SizedBox(height: 8),
          if (hecho.enModoSoporte)
            const Align(
              alignment: Alignment.centerLeft,
              child: MarcaDeEstado(_modoSoporte, resaltada: true),
            ),
          Text('${_quien(hecho)}: ${textoCorto(widget.nombres.quien(hecho.idAutor), 80)}'),
          Text('Cuándo: ${emisionEnLocal(hecho.momento)}'),
          Text(hecho.loTrajoUnaSincronizacion ? _equipo(hecho) : 'Equipo: ${_equipo(hecho)}'),
          if (codigo != null) ...<Widget>[
            const SizedBox(height: 12),
            Text('Cliente: ${textoCorto(widget.nombres.cliente(codigo), 200)}'),
            const Text('Los datos de antes no se guardan.'),
          ],
          if (dinero != null) ...<Widget>[
            const SizedBox(height: 12),
            ..._dinero(dinero, widget.nombres),
          ],
          if (detalle.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text(detalle),
          ],
          if (motivo.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text('Motivo', style: letras.titleMedium),
            Text(motivo),
          ],

          if (hecho.tipo == AsientoDeCorreccion.facturaAnulada ||
              hecho.llegoAnulada) ...const <Widget>[
            SizedBox(height: 12),
            Text('Antes: emitida'),
            Text('Después: anulada'),
          ],
          if (hecho.tieneValores) ..._cambios(letras),
        ],
      )),
    );
  }

  /// Un conflicto compara dos versiones, y ninguna es el «antes».
  bool get _dosVersiones => widget.hecho.tipo == AsientoDeSincronizacion.conflictoDeVenta;

  List<Widget> _cambios(TextTheme letras) {
    final leido = _leido;
    final String? error = _error;

    if (error != null) {
      return <Widget>[_Mensaje(error, boton: 'Reintentar', alTocar: _leer)];
    }
    if (leido == null) {
      return const <Widget>[_Cargando()];
    }

    final List<Diferencia>? cambios = leido.cambios;

    if (cambios != null && cambios.isEmpty && widget.hecho.llegoAnulada) {
      return const <Widget>[];
    }
    return <Widget>[
      const SizedBox(height: 16),
      Text(_dosVersiones ? 'En qué se diferencian' : 'Qué cambió', style: letras.titleMedium),
      if (cambios == null)
        Text(_dosVersiones
            ? 'No se puede mostrar en qué se diferenciaban.'
            : 'No se puede mostrar cómo estaba antes y cómo quedó.')
      else if (cambios.isEmpty)
        Text(_dosVersiones
            ? 'Las dos dicen lo mismo en artículos, montos y pagos.'
            : 'La factura dice lo mismo antes y después.')
      else
        for (final CambioMostrado cambio
            in describirCambios(cambios, leido.nombres, dosVersiones: _dosVersiones))
          ..._cambio(cambio, letras),
    ];
  }

  List<Widget> _cambio(CambioMostrado cambio, TextTheme letras) => <Widget>[
        const SizedBox(height: 12),
        Text(cambio.titulo, style: letras.titleSmall),
        if (cambio.antes case final String antes)
          Text('${_dosVersiones ? 'La que se descartó' : 'Antes'}: $antes'),
        if (cambio.despues case final String despues)
          Text('${_dosVersiones ? 'La que quedó' : 'Después'}: $despues'),
      ];
}
