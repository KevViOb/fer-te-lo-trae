import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/entrada/correccion_preparada.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_emision.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_facturas.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/anular_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/buscar_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/compartir_documento.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_articulos_escritos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/articulos_escritos.dart';
import 'package:fertelotrae/nucleo/dominio/linea/articulo_escrito.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_facturas.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_saldo_del_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/corregir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_cotizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_abono.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/compartidor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/emisor_comprobante.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_de_correcciones.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/trabajo_aparte.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/dobles_de_respaldos.dart' show GuardadorFalso;
import 'package:fertelotrae/nucleo/aplicacion/casos/guardar_documento.dart';

final DateTime _ahora = DateTime.utc(2026, 12, 23, 16, 45);
const String _contrasena = 'la-del-propietario';
const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gab', nombre: 'gabriela', rol: Rol.colaboradora);

String _colones(int monto) => Colones.de(monto).presentado;

/// La fecha como la escriben las pantallas, en la hora de la máquina que corre la prueba.
String _fecha(DateTime instante) {
  final DateTime local = instante.toLocal();
  String dos(int v) => v.toString().padLeft(2, '0');
  return '${dos(local.day)}/${dos(local.month)}/${local.year}';
}

const String _numero = 'F-0001';

Factura _factura({
  int total = 20000,
  int pagado = 20000,
  String? clienteId,
  EstadoDeFactura? estado,
  DateTime? corregidaEn,
  Descuento descuento = const SinDescuento(),
}) {
  final EstadoDeFactura cual =
      estado ?? (pagado < total ? EstadoDeFactura.fiada : EstadoDeFactura.pagada);
  return Factura(
    id: 'f-1',
    numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 1),
    fechaHora: DateTime.utc(2026, 9, 6, 15, 30),
    diaContable: DiaContable.deTexto('2026-09-06'),
    clienteId: clienteId,
    usuarioId: 'id-gab',
    dispositivoId: 'eq-1',
    lineas: <LineaDocumento>[
      LineaProducto(
        id: 'l-1',
        orden: 1,
        descripcion: 'Tenis',
        cantidad: 1,
        precioUnitario: Colones.de(total),
        descuento: descuento,
      ),
    ],
    descuentoTotal: const SinDescuento(),
    estado: cual,
    pagos: <Pago>[
      if (pagado > 0)
        PagoEfectivo(
          id: 'p-1',
          monto: Colones.de(pagado),
          fechaHora: DateTime.utc(2026, 9, 6, 15, 30),
          efectivoEntregado: Colones.de(pagado),
        ),
    ],
    anulacion: cual != EstadoDeFactura.anulada
        ? null
        : Anulacion(
            id: 'an-1',
            facturaId: 'f-1',
            usuarioId: 'id-rafael',
            motivo: MotivoDeAnulacion('Error'),
            fechaHora: _ahora,
            montoPorDevolver: null,
          ),
    corregidaEn: corregidaEn,
  );
}

CuentaPorCobrar _cuenta({
  required int fiado,
  int abonado = 0,
  int deMas = 0,
  String clienteId = 'c-1',
}) =>
    CuentaPorCobrar.rehidratada(
      id: 'k-1',
      documentoId: 'f-1',
      clienteId: clienteId,
      montoOriginal: Colones.de(fiado),
      saldo: Colones.de(fiado - abonado),
      cobradoDeMas: Colones.de(deMas),
      estado: fiado == abonado ? EstadoDeCuenta.saldada : EstadoDeCuenta.abierta,
    );

/// Lo que no usa este archivo lanza.
class _Mudo {
  @override
  Object? noSuchMethod(Invocation llamada) =>
      throw UnimplementedError('este doble no hace ${llamada.memberName}');
}

class _Documentos extends _Mudo implements RepositorioDocumentos {
  _Documentos(this.factura);

  Factura factura;

  /// Cuántas lecturas quedan antes de que la base deje de contestar, o nulo si no falla.
  int? lecturasRestantes;

  @override
  Future<Factura?> porId(String id) async {
    final int? quedan = lecturasRestantes;
    if (quedan != null) {
      if (quedan == 0) {
        throw StateError('database is locked');
      }
      lecturasRestantes = quedan - 1;
    }
    return factura;
  }

  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) async => <ResumenDeFactura>[
        ResumenDeFactura(
          id: factura.id,
          numero: factura.numero,
          fechaHora: factura.fechaHora,
          diaContable: factura.diaContable,
          cliente: null,
          estado: factura.estado,
          total: factura.total,
        ),
      ];

  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) async =>
      throw FacturaQueCambio(anulacion.facturaId);

  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) async =>
      factura = _factura(
        total: factura.total.monto,
        pagado: factura.pagos.fold<int>(0, (int suma, Pago p) => suma + p.monto.monto),
        clienteId: factura.clienteId,
        estado: EstadoDeFactura.pagada,
      );
}

class _Cuentas extends _Mudo implements RepositorioCuentasPorCobrar {
  _Cuentas(this.cuenta);

  CuentaPorCobrar? cuenta;
  final Map<String, int> saldos = <String, int>{};
  int lecturas = 0;
  Completer<void>? pausa;

  @override
  Future<List<Abono>> abonosDe(String documentoId) async =>
      const <Abono>[];

  @override
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId) async {
    lecturas++;
    await pausa?.future;
    return cuenta;
  }

  @override
  Future<Colones> saldoDe(String clienteId) async => Colones.de(saldos[clienteId] ?? 0);

  @override
  Future<void> registrarAbono(
    Abono abono,
    CuentaPorCobrar cuenta,
    UnidadDeTrabajo uow,
  ) async {
    this.cuenta = cuenta;
  }

  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async {
    this.cuenta = cuenta;
  }
}

class _Correcciones implements RepositorioDeCorrecciones {
  _Correcciones(this.documentos, this.cuentas);

  final _Documentos documentos;
  final _Cuentas cuentas;
  int veces = 0;
  Factura? corregida;
  Object? fallo;
  Completer<void>? pausa;

  @override
  Future<void> corregir({
    required Factura leida,
    required Factura corregida,
    required ({CuentaPorCobrar leida, CuentaPorCobrar corregida})? cuenta,
    required UnidadDeTrabajo uow,
  }) async {
    veces++;
    await pausa?.future;
    if (fallo != null) {
      throw fallo!;
    }
    this.corregida = corregida;
    documentos.factura = corregida;
    if (cuenta != null) {
      cuentas.cuenta = cuenta.corregida;
    }
  }
}

class _Clientes extends _Mudo implements RepositorioClientes {
  final Map<String, Cliente> porIdentificador = <String, Cliente>{
    'c-1': Cliente(id: 'c-1', codigo: CodigoCliente(7), nombre: 'Ana Ficticia', creadoEn: _ahora),
    'c-2': Cliente(id: 'c-2', codigo: CodigoCliente(8), nombre: 'Beto Ficticio', creadoEn: _ahora),
  };

  void llamar(String id, String nombre) => porIdentificador[id] = Cliente(
        id: id,
        codigo: porIdentificador[id]!.codigo,
        nombre: nombre,
        creadoEn: _ahora,
      );

  @override
  Future<Cliente?> porId(String id) async => porIdentificador[id];

  @override
  Future<List<Cliente>> buscar(String texto) async => porIdentificador.values
      .where((Cliente c) => c.nombre.toLowerCase().contains(texto.toLowerCase()))
      .toList();
}

class _Secuencias extends _Mudo implements SecuenciaDeDocumentos {
  @override
  Future<EstadoDeTramo> estado(SerieDeNumeracion serie, {UnidadDeTrabajo? uow}) async =>
      const Holgado(100);
}

class _SinUso extends _Mudo
    implements
        GeneradorPDF,
        CompartidorDeArchivo,
        EmisorComprobante,
        SecuenciaDeClientes {}

class _AlMomento implements TrabajoAparte {
  @override
  Future<T> hacer<T>(T Function() trabajo) async => trabajo();
}

class _Articulos implements ArticulosEscritos {
  @override
  Future<List<ArticuloEscrito>> vendidos() async => <ArticuloEscrito>[
        ArticuloEscrito(
          clase: ClaseDeArticulo.producto,
          descripcion: 'Bolso de cuero',
          precioUnitario: Colones.de(7000),
          vendidoEn: _ahora,
          documentoId: 'f-9',
          orden: 1,
        ),
      ];
}

/// Todo lo que hace falta para abrir el listado y corregir desde ahí.
class _Escenario {
  _Escenario({
    Factura? factura,
    CuentaPorCobrar? cuenta,
    this.sesion = _rafael,
  })  : documentos = _Documentos(factura ?? _factura()),
        cuentas = _Cuentas(cuenta);

  final Sesion sesion;
  final _Documentos documentos;
  final _Cuentas cuentas;
  late final _Correcciones correcciones = _Correcciones(documentos, cuentas);
  final _Clientes clientes = _Clientes();
  final _Articulos articulos = _Articulos();
  final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
  final RepositorioUsuariosEnMemoria usuarios = RepositorioUsuariosEnMemoria();
  final SegundoFactorFalso huella = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
  final GlobalKey<NavigatorState> navegador = GlobalKey<NavigatorState>();

  Widget app({TextScaler? escala, String? tipografia}) {
    final ControlDeAcceso control = ControlDeAcceso(
      repositorioUsuarios: usuarios,
      segundoFactor: huella,
      bitacora: bitacora,
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    );
    final EjecutorDeTransacciones ejecutor = EjecutorDeTransacciones(MotorEnMemoria());
    final _SinUso sinUso = _SinUso();
    final RelojFijo reloj = RelojFijo(_ahora);
    final GeneradorEnSecuencia ids = GeneradorEnSecuencia(100);

    final CorregirFactura corregir = CorregirFactura(
      documentos: documentos,
      cuentas: cuentas,
      correcciones: correcciones,
      clientes: clientes,
      bitacora: bitacora,
      ejecutor: ejecutor,
      reloj: reloj,
      identificadores: ids,
    );

    return MaterialApp(
      theme: tipografia == null ? null : ThemeData(fontFamily: tipografia),
      navigatorKey: navegador,
      builder: escala == null
          ? null
          : (BuildContext context, Widget? hijo) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: escala),
                child: hijo!,
              ),
      home: PantallaDeFacturas(
        sesion: sesion,
        controlDeAcceso: control,
        consultar: ConsultarFacturas(
          repositorio: documentos,
          pdf: sinUso,
          clientes: clientes,
          cuentas: cuentas,
          reloj: reloj,
          compartidor: sinUso,
          guardador: GuardadorFalso(<String>[]),
        ),
        reloj: reloj,
        registrarAbono: RegistrarAbono(
          cuentas: cuentas,
          documentos: documentos,
          ejecutor: ejecutor,
          reloj: reloj,
        ),
        anularFactura: AnularFactura(
          documentos: documentos,
          cuentas: cuentas,
          bitacora: bitacora,
          ejecutor: ejecutor,
          reloj: reloj,
          identificadores: ids,
        ),
        corregir: (CorreccionPreparada preparada) =>
            navegador.currentState!.push<ResultadoDeCorreccion>(
          MaterialPageRoute<ResultadoDeCorreccion>(
            builder: (_) => PantallaDeEmision(
              modo: DocumentoAEmitir.factura,
              correccion: preparada,
              corregirFactura: corregir,
              sesion: sesion,
              controlDeAcceso: control,
              emitirFactura: EmitirFactura(
                documentos: documentos,
                cuentas: cuentas,
                secuencias: _Secuencias(),
                ejecutor: ejecutor,
                pdf: sinUso,
                clientes: clientes,
                emisor: sinUso,
                reloj: reloj,
                identificadores: ids,
              ),
              emitirCotizacion: EmitirCotizacion(
                documentos: documentos,
                secuencias: _Secuencias(),
                ejecutor: ejecutor,
                pdf: sinUso,
                clientes: clientes,
                reloj: reloj,
                identificadores: ids,
              ),
              buscarClientes: BuscarClientes(clientes),
              registrarCliente: RegistrarCliente(
                repositorio: clientes,
                secuencia: sinUso,
                ejecutor: ejecutor,
                reloj: reloj,
                identificadores: ids,
              ),
              consultarSaldo: ConsultarSaldoDelCliente(cuentas),
              consultarArticulos: ConsultarArticulosEscritos(articulos, _AlMomento()),
              compartir: CompartirDocumento(sinUso),
              guardar: GuardarDocumento(GuardadorFalso(<String>[])),
              secuencias: _Secuencias(),
              identificadores: ids,
              reloj: reloj,
              dispositivoId: 'eq-1',
            ),
          ),
        ),
        cuentas: cuentas,
        identificadores: ids,
      ),
    );
  }
}

/// Se usa `view.physicalSize`.
void _conTamano(WidgetTester t, Size tamano) {
  t.view.physicalSize = tamano;
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
}

Future<void> _tocar(WidgetTester t, Finder que) async {
  expect(que, findsWidgets, reason: 'No está en pantalla lo que había que tocar.');
  await t.ensureVisible(que.first);
  await t.pumpAndSettle();
  await t.tap(que.first);
  await t.pumpAndSettle();
}

Finder _clave(String clave) => find.byKey(Key(clave));

Future<void> _abrirDetalle(WidgetTester t, _Escenario e, {TextScaler? escala}) async {
  await t.pumpWidget(e.app(escala: escala));
  await t.pumpAndSettle();
  await _tocar(t, _clave('factura-f-1'));
}

Future<void> _abrirEditor(WidgetTester t, _Escenario e, {TextScaler? escala}) async {
  _conTamanoPorDefecto(t);
  await _abrirDetalle(t, e, escala: escala);
  await _tocar(t, _clave('corregir-factura'));
}

/// Alta y angosta, salvo que la prueba ya haya fijado otra.
void _conTamanoPorDefecto(WidgetTester t) {
  if (t.view.physicalSize == const Size(2400, 1800)) {
    _conTamano(t, const Size(600, 2000));
  }
}

/// Rebaja en colones la única línea, desde la captura.
Future<void> _rebajar(WidgetTester t, int colones) async {
  await _tocar(t, _clave('descuento-1'));
  await _tocar(t, find.text('Sí, un monto en colones'));
  await t.enterText(_clave('valor-descuento'), '$colones');
  await _tocar(t, _clave('confirmar-descuento'));
}

/// De la captura al cobro, contestando que no a las preguntas obligatorias.
Future<void> _alCobro(WidgetTester t) async {
  await _tocar(t, find.text('Revisar la corrección'));
  if (_clave('confirmar-envio').evaluate().isNotEmpty) {
    await _tocar(t, _clave('confirmar-envio'));
  }
  await _tocar(t, _clave('confirmar-descuento'));
  await _tocar(t, find.text('Continuar al cobro'));
}

/// Cambia el pago registrado por uno en efectivo de [monto].
Future<void> _cobrar(WidgetTester t, int monto) async {
  while (_clave('quitar-pago-0').evaluate().isNotEmpty) {
    await _tocar(t, _clave('quitar-pago-0'));
  }
  await t.enterText(_clave('monto-pago'), '$monto');
  await t.enterText(_clave('efectivo-entregado'), '$monto');
  await _tocar(t, _clave('agregar-pago'));
}

/// La corrección de siempre.
Future<void> _listaParaGuardar(WidgetTester t, _Escenario e) async {
  await _abrirEditor(t, e);
  await _rebajar(t, 5000);
  await _alCobro(t);
  await _cobrar(t, 15000);
}

/// Registra un pago que no es en efectivo.
Future<void> _cobrarPor(WidgetTester t, String forma, int monto) async {
  await _tocar(t, find.widgetWithText(RadioListTile<FormaDePago>, forma));
  await t.enterText(_clave('monto-pago'), '$monto');
  await _tocar(t, _clave('agregar-pago'));
}

/// Los renglones del aviso que dicen qué cambia en el cobro, o ninguno.
List<String> _cambiosDelCobro(WidgetTester t) => t
    .widgetList<Text>(
      find.descendant(of: _clave('cambios-del-cobro'), matching: find.byType(Text)),
    )
    .map((Text texto) => texto.data!)
    .toList();

Future<void> _elegirABeto(WidgetTester t) async {
  await t.enterText(_clave('buscar-cliente'), 'Beto');
  await t.pumpAndSettle();
  await _tocar(t, _clave('cliente-c-2'));
}

/// Deja la venta a nombre del otro cliente.
Future<void> _pasarABeto(WidgetTester t) async {
  await _tocar(t, _clave('quitar-cliente'));
  await _elegirABeto(t);
}

/// El renglón del aviso que dice a quién pasa la factura.
String _cambioDeCliente(WidgetTester t) {
  expect(_clave('cambio-de-cliente'), findsOneWidget);
  return _textoDe(t, 'cambio-de-cliente');
}

Future<void> _guardar(WidgetTester t) async => _tocar(t, _clave('emitir-cobrado'));

Future<void> _darMotivo(WidgetTester t, [String motivo = 'Le cobré de más']) async {
  await t.enterText(_clave('motivo-de-correccion'), motivo);
  await _tocar(t, _clave('confirmar-motivo'));
}

/// Motivo, aviso del cierre y huella.
Future<void> _confirmarTodo(WidgetTester t) async {
  await _guardar(t);
  await _darMotivo(t);
  await _tocar(t, _clave('confirmar-cierre'));
}

FilledButton _botonDeGuardar(WidgetTester t) => t.widget<FilledButton>(_clave('emitir-cobrado'));

String _textoDe(WidgetTester t, String clave) => t.widget<Text>(_clave(clave)).data!;

/// Que el texto esté entero a la vista tal como quedó.
void _seVeEntero(WidgetTester t, Finder que, Size pantalla) {
  expect(que.hitTestable(), findsOneWidget);
  Rect visible = Offset.zero & pantalla;
  final Finder marco = find.ancestor(of: que, matching: find.byType(Scrollable));
  if (marco.evaluate().isNotEmpty) {
    visible = visible.intersect(t.getRect(marco.first));
  }
  final Rect caja = t.getRect(que);
  expect(visible.contains(caja.topLeft) && caja.bottom <= visible.bottom, isTrue,
      reason: 'El texto ocupa $caja y se ve $visible.');
}

void main() {
  group('el detalle', () {
    testWidgets('una anulada no ofrece corregir', (WidgetTester t) async {
      final _Escenario e = _Escenario(factura: _factura(estado: EstadoDeFactura.anulada));

      await _abrirDetalle(t, e);

      expect(_clave('corregir-factura'), findsNothing);
    });

    testWidgets('a la colaboradora se le niega antes de abrir la captura',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(sesion: _gabriela);
      _conTamano(t, const Size(600, 2000));
      await _abrirDetalle(t, e);
      final int alAbrir = e.cuentas.lecturas;

      await _tocar(t, _clave('corregir-factura'));

      expect(find.text('Su rol no permite esta operación'), findsOneWidget);
      expect(find.byType(PantallaDeEmision), findsNothing);
      expect(e.cuentas.lecturas, alAbrir, reason: 'No se lee nada de quien no puede corregir.');
      expect(e.bitacora.asientos, isNotEmpty);
    });

    testWidgets('una corregida dice cuándo, y una que no, no', (WidgetTester t) async {
      final _Escenario sin = _Escenario();
      await _abrirDetalle(t, sin);
      expect(find.textContaining('Corregida el'), findsNothing);

      final _Escenario con = _Escenario(factura: _factura(corregidaEn: _ahora));
      await t.pumpWidget(const SizedBox.shrink());
      await _abrirDetalle(t, con);

      expect(find.text('Corregida el ${_fecha(_ahora)}'), findsOneWidget);
    });

    testWidgets('si el cliente de la factura no está en este equipo, no abre y lo dice',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(factura: _factura(clienteId: 'c-9'));
      _conTamano(t, const Size(600, 2000));
      await _abrirDetalle(t, e);

      await _tocar(t, _clave('corregir-factura'));

      expect(find.byType(PantallaDeEmision), findsNothing);
      expect(find.textContaining('no está en este equipo'), findsOneWidget);
    });

    testWidgets('anular una factura que cambió lo dice, y no que no se pudo',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      _conTamano(t, const Size(600, 2000));
      await _abrirDetalle(t, e);

      await _tocar(t, _clave('anular-factura'));
      await t.enterText(_clave('motivo-de-anulacion'), 'Error');
      await _tocar(t, _clave('confirmar-anulacion'));

      expect(find.textContaining('cambió mientras se anulaba'), findsOneWidget);
    });
  });

  group('el editor abre sobre lo que hay, no sobre lo que se veía', () {
    testWidgets('abonar todo y corregir sin salir del detalle guarda', (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 5000, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 15000),
      );
      _conTamano(t, const Size(600, 2000));
      await _abrirDetalle(t, e);
      await t.enterText(_clave('monto-del-abono'), '15000');
      await _tocar(t, _clave('registrar-abono'));
      await _tocar(t, _clave('terminar-abono'));

      await _tocar(t, _clave('corregir-factura'));
      await _alCobro(t);
      await _tocar(t, _clave('quitar-pago-0'));
      await _cobrarPor(t, 'SINPE Móvil', 5000);
      await _confirmarTodo(t);

      expect(find.textContaining('cambió'), findsNothing);
      expect(e.correcciones.veces, 1);
    });

    testWidgets('lo que cambió antes de abrir se ve en el editor y en el detalle',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      _conTamano(t, const Size(600, 2000));
      await _abrirDetalle(t, e);
      e.documentos.factura =
          _factura(total: 30000, pagado: 30000, corregidaEn: DateTime.utc(2026, 12, 20));

      await _tocar(t, _clave('corregir-factura'));
      expect(find.textContaining(_colones(30000)), findsWidgets);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      expect(find.text('Corregida el ${_fecha(DateTime.utc(2026, 12, 20))}'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text(_colones(30000)), findsOneWidget, reason: 'El listado se relee.');
    });

    testWidgets('si pasó a otro cliente, lo dice y borra el monto escrito',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 5000, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 15000),
      );
      _conTamano(t, const Size(600, 2000));
      await _abrirDetalle(t, e);
      await t.enterText(_clave('monto-del-abono'), '1000');
      e.documentos.factura =
          _factura(pagado: 5000, clienteId: 'c-2', corregidaEn: DateTime.utc(2026, 12, 20));
      e.cuentas.cuenta = _cuenta(fiado: 15000, clienteId: 'c-2');

      await _tocar(t, _clave('corregir-factura'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      expect(find.textContaining('pasó a nombre de otro cliente'), findsOneWidget);
      expect(t.widget<TextField>(_clave('monto-del-abono')).controller!.text, isEmpty);
    });

    Future<_Escenario> conMontoEscrito(WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 5000, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 15000),
      );
      _conTamano(t, const Size(600, 2000));
      await _abrirDetalle(t, e);
      await t.enterText(_clave('monto-del-abono'), '1000');
      await _tocar(t, _clave('corregir-factura'));
      return e;
    }

    String montoEscrito(WidgetTester t) =>
        t.widget<TextField>(_clave('monto-del-abono')).controller!.text;

    testWidgets('si pasó a otro cliente con el editor abierto, el rechazo también lo dice',
        (WidgetTester t) async {
      final _Escenario e = await conMontoEscrito(t);
      e.documentos.factura =
          _factura(pagado: 5000, clienteId: 'c-2', corregidaEn: DateTime.utc(2026, 12, 20));
      e.cuentas.cuenta = _cuenta(fiado: 15000, clienteId: 'c-2');

      await _rebajar(t, 2000);
      await _alCobro(t);
      await _confirmarTodo(t);

      expect(e.correcciones.veces, 0);
      final String dicho = _textoDe(t, 'error-del-detalle');
      expect(dicho, contains('mientras la corregía'));
      expect(dicho, contains('pasó a nombre de otro cliente'));
      expect(montoEscrito(t), isEmpty);
    });

    testWidgets('si la corrección propia cambia el cliente, borra el monto sin avisar de más',
        (WidgetTester t) async {
      final _Escenario e = await conMontoEscrito(t);
      await _alCobro(t);
      await _pasarABeto(t);
      await _confirmarTodo(t);

      expect(e.correcciones.veces, 1);
      expect(find.textContaining('pasó a nombre de otro cliente'), findsNothing);
      expect(montoEscrito(t), isEmpty);
    });

    testWidgets('si la corrección no cambia el cliente, el monto escrito se conserva',
        (WidgetTester t) async {
      final _Escenario e = await conMontoEscrito(t);
      await _rebajar(t, 2000);
      await _alCobro(t);
      await _confirmarTodo(t);

      expect(e.correcciones.veces, 1);
      expect(montoEscrito(t), '1000');
    });

    testWidgets('anulada antes de abrir, no abre y lo dice', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      _conTamano(t, const Size(600, 2000));
      await _abrirDetalle(t, e);
      e.documentos.factura = _factura(estado: EstadoDeFactura.anulada);

      await _tocar(t, _clave('corregir-factura'));

      expect(find.byType(PantallaDeEmision), findsNothing);
      expect(find.textContaining('fue anulada'), findsOneWidget);
      expect(_clave('corregir-factura'), findsNothing);
    });
  });

  group('el fiado dice lo que se debe, no solo lo que se fió', () {
    Future<void> dice(WidgetTester t, {required int abonado, required String frase}) async {
      final _Escenario e = _Escenario(
        factura: _factura(
          pagado: 5000,
          clienteId: 'c-1',
          estado: abonado == 15000 ? EstadoDeFactura.pagada : EstadoDeFactura.fiada,
        ),
        cuenta: _cuenta(fiado: 15000, abonado: abonado),
      );
      await _abrirEditor(t, e);
      await _alCobro(t);

      expect(find.text(frase), findsOneWidget);
    }

    testWidgets('sin abonos', (WidgetTester t) async {
      await dice(t, abonado: 0, frase: 'Se le debe ${_colones(15000)}');
    });

    testWidgets('con abonos parciales', (WidgetTester t) async {
      await dice(
        t,
        abonado: 6000,
        frase: 'Fiados ${_colones(15000)}, abonados ${_colones(6000)}: debe ${_colones(9000)}',
      );
    });

    testWidgets('saldada', (WidgetTester t) async {
      await dice(
        t,
        abonado: 15000,
        frase: 'Fiados ${_colones(15000)}, ya abonados: no debe nada',
      );
    });

    testWidgets('lo abonado pasa lo que quedaría fiado', (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 5000, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 15000, abonado: 12000),
      );
      await _abrirEditor(t, e);
      await _rebajar(t, 5000);
      await _alCobro(t);

      expect(
        find.text('Fiados ${_colones(10000)}, menos de los ${_colones(12000)} ya abonados'),
        findsOneWidget,
      );
    });
  });

  group('el editor', () {
    testWidgets('abre con la factura puesta y con sus títulos', (WidgetTester t) async {
      final _Escenario e = _Escenario(factura: _factura(clienteId: 'c-1'));

      await _abrirEditor(t, e);

      expect(find.text('Corregir la factura $_numero'), findsOneWidget);
      expect(find.text('Tenis'), findsOneWidget);
      expect(find.text('Revisar la corrección'), findsOneWidget);
    });

    testWidgets('al escribir una línea sugiere lo vendido, igual que al facturar',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);

      await t.enterText(find.widgetWithText(TextField, 'Qué se vendió'), 'bol');
      await t.pumpAndSettle();
      await _tocar(t, _clave('sugerencia-0'));

      expect(
        t.widget<TextField>(find.widgetWithText(TextField, 'Precio unitario')).controller!.text,
        '7000',
      );
      expect(_clave('sugerencia-0'), findsNothing);
    });

    testWidgets('el cobro propone los pagos originales, aunque se haya tocado una línea',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(factura: _factura(clienteId: 'c-1'));
      await _abrirEditor(t, e);
      await _rebajar(t, 5000);

      await _alCobro(t);

      expect(find.text('Cómo le pagan'), findsOneWidget);
      expect(find.text('Ana Ficticia'), findsOneWidget);
      expect(_clave('quitar-pago-0'), findsOneWidget, reason: 'El pago original vuelve.');
      expect(find.text('Guardar la corrección'), findsOneWidget);
    });

    testWidgets('si los pagos no cuadran, no deja seguir hasta corregirlos',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);
      await _rebajar(t, 5000);
      await _alCobro(t);

      expect(_botonDeGuardar(t).onPressed, isNull);

      await _cobrar(t, 15000);

      expect(_botonDeGuardar(t).onPressed, isNotNull);
    });

    testWidgets('quitar el pago a propósito no lo hace volver', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _tocar(t, _clave('quitar-pago-0'));

      await _tocar(t, find.text('Volver a revisar'));
      await _tocar(t, find.text('Continuar al cobro'));

      expect(_clave('quitar-pago-0'), findsNothing);
    });

    testWidgets('una fiada llega marcada como fiada, y no muestra su propia deuda como previa',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 5000, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 15000),
      );
      e.cuentas.saldos['c-1'] = 15000;
      await _abrirEditor(t, e);
      await _rebajar(t, 2000);

      await _alCobro(t);

      expect(t.widget<SwitchListTile>(_clave('fiar-la-venta')).value, isTrue);
      expect(find.text('Se le debe ${_colones(13000)}'), findsOneWidget);
      expect(find.textContaining('Este cliente ya debe'), findsNothing);

      await _tocar(t, _clave('fiar-la-venta'));
      await _tocar(t, _clave('fiar-la-venta'));
      expect(find.textContaining('Este cliente ya debe'), findsNothing);
    });
  });

  group('guardar', () {
    testWidgets('pide motivo, avisa el día y los dos totales, confirma la identidad y vuelve',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);

      await _guardar(t);
      expect(_clave('motivo-de-correccion'), findsOneWidget);
      expect(e.huella.vecesSolicitado, 0);

      await _darMotivo(t);
      expect(
        _textoDe(t, 'aviso-del-cierre'),
        'Va a modificar el cierre del 06/09/2026. Total anterior ${_colones(20000)}, '
        'total nuevo ${_colones(15000)}.',
      );
      expect(e.huella.vecesSolicitado, 0);
      expect(e.correcciones.veces, 0);

      await _tocar(t, _clave('confirmar-cierre'));

      expect(e.huella.vecesSolicitado, 1);
      expect(e.correcciones.veces, 1);
      expect(e.correcciones.corregida!.total, Colones.de(15000));
      expect(find.byType(PantallaDeEmision), findsNothing);
      expect(find.text('Corregida el ${_fecha(_ahora)}'), findsOneWidget);
      expect(find.text(_colones(15000)), findsWidgets, reason: 'El detalle se relee.');
    });

    testWidgets('si el total no cambia, el aviso lo dice y se pide igual',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _tocar(t, _clave('quitar-pago-0'));
      await _tocar(t, find.text('SINPE Móvil'));
      await t.enterText(_clave('monto-pago'), '20000');
      await _tocar(t, _clave('agregar-pago'));

      await _guardar(t);
      await _darMotivo(t);

      expect(
        _textoDe(t, 'aviso-del-cierre'),
        'Va a modificar el cierre del 06/09/2026. El total no cambia: sigue en '
        '${_colones(20000)}.',
      );
    });

    testWidgets('el aviso dice qué cambia en cada forma de pago, y aceptarlo alcanza',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _cobrar(t, 10000);
      await _cobrarPor(t, 'SINPE Móvil', 10000);

      await _guardar(t);
      await _darMotivo(t);

      expect(_cambiosDelCobro(t), <String>[
        'Efectivo: ${_colones(10000)} menos',
        'SINPE Móvil: ${_colones(10000)} más',
      ]);
      expect(_clave('cambio-de-cliente'), findsNothing);

      await _tocar(t, _clave('confirmar-cierre'));
      expect(e.correcciones.veces, 1, reason: 'Lo aceptado es lo que el núcleo calcula.');
    });

    testWidgets('de contado a fiada dice cuánto queda fiado', (WidgetTester t) async {
      final _Escenario e = _Escenario(factura: _factura(clienteId: 'c-1'));
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _cobrar(t, 15000);
      await _tocar(t, _clave('fiar-la-venta'));

      await _guardar(t);
      await _darMotivo(t);

      expect(_cambiosDelCobro(t), <String>[
        'Efectivo: ${_colones(5000)} menos',
        'Fiado: ${_colones(5000)} más',
      ]);

      await _tocar(t, _clave('confirmar-cierre'));
      expect(e.correcciones.veces, 1);
    });

    testWidgets('de fiada a contado dice que deja de estar fiada, sin contar abonos',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000, abonado: 4000),
      );
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _cobrar(t, 16000);

      await _guardar(t);
      await _darMotivo(t);

      expect(_cambiosDelCobro(t), <String>[
        'Efectivo: ${_colones(16000)} más',
        'Fiado: ${_colones(16000)} menos',
      ]);

      await _tocar(t, _clave('confirmar-cierre'));
      expect(e.correcciones.veces, 1);
    });

    testWidgets('si se cobró igual, el aviso no habla de los pagos',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(factura: _factura(clienteId: 'c-1'));
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _tocar(t, _clave('quitar-cliente'));

      await _guardar(t);
      await _darMotivo(t);

      expect(_clave('aviso-del-cierre'), findsOneWidget);
      expect(_clave('cambios-del-cobro'), findsNothing);
      expect(
        _cambioDeCliente(t),
        'Cliente: antes Ana Ficticia, ahora sin cliente',
      );
    });

    testWidgets('pasar una fiada a otro cliente con los mismos montos lo dice',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000),
      );
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _pasarABeto(t);

      await _guardar(t);
      await _darMotivo(t);

      expect(_cambioDeCliente(t), 'Cliente: antes Ana Ficticia, ahora Beto Ficticio');

      await _tocar(t, _clave('confirmar-cierre'));
      expect(e.correcciones.veces, 1, reason: 'Lo aceptado es lo que el núcleo ve.');
    });

    testWidgets('ponerle cliente a una que no tenía lo dice', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _elegirABeto(t);

      await _guardar(t);
      await _darMotivo(t);

      expect(_cambioDeCliente(t), 'Cliente: antes sin cliente, ahora Beto Ficticio');
      await _tocar(t, _clave('confirmar-cierre'));
      expect(e.correcciones.veces, 1);
    });

    testWidgets('dos clientes que se llaman igual se distinguen por su código',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(factura: _factura(clienteId: 'c-1'));
      e.clientes.llamar('c-2', 'Ana Ficticia');
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _tocar(t, _clave('quitar-cliente'));
      await t.enterText(_clave('buscar-cliente'), 'Ana');
      await t.pumpAndSettle();
      await _tocar(t, _clave('cliente-c-2'));

      await _guardar(t);
      await _darMotivo(t);

      expect(
        _cambioDeCliente(t),
        'Cliente: antes Ana Ficticia (0007), ahora Ana Ficticia (0008)',
      );
    });

    testWidgets('si vuelve a preguntar, sigue diciendo el cambio de cliente',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000),
      );
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _pasarABeto(t);
      await _cobrar(t, 5000);
      e.cuentas.cuenta = _cuenta(fiado: 18000);

      await _confirmarTodo(t);

      expect(e.correcciones.veces, 0);
      expect(_cambioDeCliente(t), 'Cliente: antes Ana Ficticia, ahora Beto Ficticio');
    });

    testWidgets('si el núcleo ve otro cambio de cobro que el aceptado, vuelve a preguntar',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000),
      );
      e.cuentas.saldos['c-1'] = 20000;
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _cobrar(t, 5000);
      e.cuentas.cuenta = _cuenta(fiado: 18000);

      await _confirmarTodo(t);

      expect(e.correcciones.veces, 0);
      expect(_cambiosDelCobro(t), <String>[
        'Efectivo: ${_colones(5000)} más',
        'Fiado: ${_colones(3000)} menos',
      ]);

      await _tocar(t, _clave('confirmar-cierre'));
      expect(e.correcciones.veces, 1);
      expect(e.huella.vecesSolicitado, 1);
    });

    testWidgets('un motivo en blanco no cierra el diálogo', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);
      await _guardar(t);

      await _darMotivo(t, '   ');

      expect(_clave('motivo-de-correccion'), findsOneWidget);
      expect(_clave('aviso-del-cierre'), findsNothing);
    });

    testWidgets('cancelar el motivo deja lo escrito y no pide la huella', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);
      await _guardar(t);

      await _tocar(t, _clave('cancelar-motivo'));

      expect(e.huella.vecesSolicitado, 0);
      expect(e.correcciones.veces, 0);
      expect(find.text(_colones(15000)), findsWidgets);
      expect(_botonDeGuardar(t).onPressed, isNotNull);
    });

    testWidgets('cancelar el aviso del cierre no guarda ni pide la huella',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);
      await _guardar(t);
      await _darMotivo(t);

      await _tocar(t, _clave('cancelar-cierre'));

      expect(e.huella.vecesSolicitado, 0);
      expect(e.correcciones.veces, 0);
      expect(_botonDeGuardar(t).onPressed, isNotNull);
    });

    testWidgets('el descuento alto se avisa antes del cierre y de la huella',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);
      await _rebajar(t, 12000);
      await _alCobro(t);
      await _cobrar(t, 8000);

      await _guardar(t);
      await _darMotivo(t);

      expect(find.text('Sí, es correcto'), findsOneWidget);
      expect(find.textContaining('antes de guardar la corrección'), findsOneWidget);
      expect(_clave('aviso-del-cierre'), findsNothing);
      expect(e.huella.vecesSolicitado, 0);

      await _tocar(t, find.text('Sí, es correcto'));
      await _tocar(t, _clave('confirmar-cierre'));

      expect(e.correcciones.veces, 1);
    });

    testWidgets('el cliente con otra deuda se avisa con la cifra sin esta venta',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 5000, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 15000),
      );

      e.cuentas.saldos['c-1'] = 22000;
      await _abrirEditor(t, e);
      await _tocar(t, _clave('descuento-1'));
      await _tocar(t, _clave('confirmar-descuento'));
      await t.enterText(find.widgetWithText(TextField, 'Qué se vendió'), 'Medias');
      await t.enterText(find.widgetWithText(TextField, 'Precio unitario'), '3000');
      await _tocar(t, find.text('Agregar a la factura'));
      await _tocar(t, _clave('confirmar-descuento'));
      await _alCobro(t);

      await _confirmarTodo(t);

      expect(_textoDe(t, 'saldo-que-ya-debe'), 'Debe ${_colones(7000)}');
      expect(e.correcciones.veces, 0);

      await _tocar(t, _clave('fiar-de-todos-modos'));

      expect(e.correcciones.veces, 1);
      expect(e.huella.vecesSolicitado, 1, reason: 'La identidad no se pide dos veces.');
    });

    testWidgets('dos toques guardan una sola vez', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);
      e.correcciones.pausa = Completer<void>();

      await t.tap(_clave('emitir-cobrado'));
      await t.tap(_clave('emitir-cobrado'), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(_clave('motivo-de-correccion'), findsOneWidget);

      await _darMotivo(t);
      await _tocar(t, _clave('confirmar-cierre'));
      expect(_botonDeGuardar(t).onPressed, isNull);

      e.correcciones.pausa!.complete();
      await t.pumpAndSettle();

      expect(e.correcciones.veces, 1);
      expect(e.huella.vecesSolicitado, 1);
    });

    testWidgets('mientras guarda no se puede tocar ni el cobro, ni el cliente, ni el fiado',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(factura: _factura(clienteId: 'c-1'));
      await _listaParaGuardar(t, e);
      e.correcciones.pausa = Completer<void>();
      await _confirmarTodo(t);
      expect(e.correcciones.veces, 1);

      expect(t.widget<IconButton>(_clave('quitar-pago-0')).onPressed, isNull);
      expect(t.widget<OutlinedButton>(_clave('agregar-pago')).onPressed, isNull);
      expect(t.widget<IconButton>(_clave('quitar-cliente')).onPressed, isNull);
      expect(t.widget<SwitchListTile>(_clave('fiar-la-venta')).onChanged, isNull);
      expect(t.widget<TextButton>(find.widgetWithText(TextButton, 'Volver a revisar')).onPressed,
          isNull);

      e.correcciones.pausa!.complete();
      await t.pumpAndSettle();
      expect(e.correcciones.corregida, isNotNull);
    });

    Future<_Escenario> cancelandoLaHuella(WidgetTester t) async {
      final _Escenario e = _Escenario();
      e.huella.respuesta = ResultadoSegundoFactor.negado;
      final Usuario propietario = Usuario(
        id: _rafael.idUsuario,
        nombre: _rafael.nombre,
        rol: Rol.propietario,
        credencial: Credencial(
          parametros: PoliticaContrasena.vigentes,
          sal: const <int>[7],
          hash: await DerivadorFalso().derivar(
              contrasena: _contrasena, sal: const <int>[7], parametros: PoliticaContrasena.vigentes),
        ),
      );
      await EjecutorDeTransacciones(MotorEnMemoria())
          .en((UnidadDeTrabajo uow) => e.usuarios.crear(propietario, uow));
      await _listaParaGuardar(t, e);

      await _confirmarTodo(t);

      expect(find.textContaining('No se confirmó con la huella'), findsOneWidget);
      expect(e.correcciones.veces, 0);
      return e;
    }

    testWidgets('si se cancela la huella, se guarda con la contraseña', (WidgetTester t) async {
      final _Escenario e = await cancelandoLaHuella(t);

      await t.enterText(
          find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), _contrasena);
      await t.tap(find.text('Confirmar'));
      await t.pumpAndSettle();

      expect(e.correcciones.corregida, isNotNull);
    });

    testWidgets('si se cancelan la huella y la contraseña, lo dice y no guarda', (WidgetTester t) async {
      final _Escenario e = await cancelandoLaHuella(t);

      await t.tap(find.text('Cancelar'));
      await t.pumpAndSettle();

      expect(e.correcciones.veces, 0);
      expect(find.byType(PantallaDeEmision), findsOneWidget);
      expect(_botonDeGuardar(t).onPressed, isNotNull);
      expect(find.textContaining('identidad'), findsWidgets);
    });
  });

  group('cuando no se guarda, se dice por qué', () {
    Future<void> niega(WidgetTester t, _Escenario e, String parte) async {
      await _guardar(t);

      expect(_clave('motivo-de-correccion'), findsNothing);
      expect(e.huella.vecesSolicitado, 0);
      expect(e.correcciones.veces, 0);
      expect(find.textContaining(parte), findsOneWidget);
    }

    Future<void> espera(WidgetTester t, _Escenario e, String parte) async {
      await _confirmarTodo(t);
      expect(e.correcciones.corregida, isNull);
      expect(find.textContaining(parte), findsOneWidget);
    }

    testWidgets('sin cambios', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);
      await _alCobro(t);

      await niega(t, e, 'No cambió nada');
    });

    testWidgets('la deuda nueva no cubre lo abonado', (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000, abonado: 18000),
      );
      await _abrirEditor(t, e);
      await _rebajar(t, 5000);
      await _alCobro(t);

      await niega(t, e, 'Esta venta ya tiene ${_colones(18000)} abonados y con este cambio dejaría');
    });

    testWidgets('cambiar el cliente habiendo abonos', (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000, abonado: 2000),
      );
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _tocar(t, _clave('quitar-cliente'));
      await t.enterText(_clave('buscar-cliente'), 'Beto');
      await t.pumpAndSettle();
      await _tocar(t, _clave('cliente-c-2'));

      await niega(
          t, e, 'Esta venta ya tiene ${_colones(2000)} abonados, así que no se le puede cambiar el cliente');
    });

    testWidgets('de contado y sin cliente, con abonos del otro equipo: no lo niega',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(cuenta: _cuenta(fiado: 0, deMas: 2000));
      await _listaParaGuardar(t, e);

      await _guardar(t);

      expect(find.textContaining('no se le puede cambiar el cliente'), findsNothing);
      expect(_clave('motivo-de-correccion'), findsOneWidget);
    });

    testWidgets('fiar sin cliente', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _tocar(t, _clave('quitar-pago-0'));
      await _tocar(t, _clave('fiar-la-venta'));

      await espera(t, e, 'No se puede fiar una venta sin cliente');
    });

    testWidgets('un fallo al guardar no promete nada', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);
      e.correcciones.fallo = StateError('la base no respondió');

      await espera(t, e, 'No se pudo guardar la corrección');
    });

    Future<void> vuelveAlDetalle(
      WidgetTester t,
      _Escenario e,
      void Function() cambiar,
      String parte,
    ) async {
      await _listaParaGuardar(t, e);
      cambiar();

      await _confirmarTodo(t);

      expect(e.correcciones.veces, 0);
      expect(find.byType(PantallaDeEmision), findsNothing);
      expect(find.textContaining(parte), findsOneWidget);
    }

    testWidgets('otra corrección en el medio', (WidgetTester t) async {
      final _Escenario e = _Escenario();

      await vuelveAlDetalle(
        t,
        e,
        () => e.documentos.factura = _factura(corregidaEn: DateTime.utc(2026, 12, 20)),
        'La factura cambió mientras la corregía',
      );

      expect(find.text('Corregida el ${_fecha(DateTime.utc(2026, 12, 20))}'), findsOneWidget);
    });

    testWidgets('un abono en el medio', (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 5000, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 15000),
      );
      await _abrirEditor(t, e);
      await _rebajar(t, 2000);
      await _alCobro(t);
      e.cuentas.cuenta = _cuenta(fiado: 15000, abonado: 1000);

      await _confirmarTodo(t);

      expect(find.byType(PantallaDeEmision), findsNothing);
      expect(find.textContaining('La deuda cambió mientras la corregía'), findsOneWidget);
      expect(find.text('Debe ${_colones(14000)}'), findsOneWidget, reason: 'El saldo se relee.');
    });

    testWidgets('anulada en el medio', (WidgetTester t) async {
      final _Escenario e = _Escenario();

      await vuelveAlDetalle(
        t,
        e,
        () => e.documentos.factura = _factura(estado: EstadoDeFactura.anulada),
        'fue anulada mientras la corregía',
      );
    });
  });

  group('el rechazo se ve sin desplazarse', () {
    for (final Size pantalla in const <Size>[Size(320, 568), Size(411, 891)]) {
      testWidgets('en ${pantalla.width.toInt()}x${pantalla.height.toInt()}',
          (WidgetTester t) async {
        _conTamano(t, pantalla);
        final _Escenario e = _Escenario();
        await _abrirDetalle(t, e);
        await _tocar(t, _clave('corregir-factura'));
        await _rebajar(t, 5000);
        await _alCobro(t);
        await _cobrar(t, 15000);
        e.correcciones.fallo = StateError('la base no respondió');

        await _confirmarTodo(t);

        _seVeEntero(t, find.textContaining('No se pudo guardar la corrección'), pantalla);
      });
    }
  });

  group('el rechazo con el teclado abierto en 320x568', () {
    setUpAll(() async {
      final FontLoader letra = FontLoader('Noto Sans')
        ..addFont(rootBundle.load('assets/tipografias/NotoSans-Regular.ttf'))
        ..addFont(rootBundle.load('assets/tipografias/NotoSans-Bold.ttf'));
      await letra.load();
    });

    /// Deja el cobro en 320x568, con el teclado abierto y un rechazo a la vista.
    Future<void> rechazoConTeclado(
      WidgetTester t,
      double escala,
      double teclado, {
      String? tipografia,
    }) async {
      _conTamano(t, const Size(600, 2000));

      final _Escenario e = _Escenario(
        factura: _factura(pagado: 0, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 20000, abonado: 18000),
      );
      await t.pumpWidget(e.app(escala: TextScaler.linear(escala), tipografia: tipografia));
      await t.pumpAndSettle();
      await _tocar(t, _clave('factura-f-1'));
      await _tocar(t, _clave('corregir-factura'));
      await _rebajar(t, 5000);
      await _alCobro(t);
      await _guardar(t);

      t.view.physicalSize = const Size(320, 568);
      t.view.viewInsets = FakeViewPadding(bottom: teclado);
      await t.pumpAndSettle();
    }

    for (final double escala in const <double>[1.6, 2]) {
      for (final double teclado in const <double>[260, 300]) {
        testWidgets('letra x$escala, teclado de ${teclado.toInt()}', (WidgetTester t) async {
          await rechazoConTeclado(t, escala, teclado, tipografia: 'Noto Sans');

          expect(t.takeException(), isNull);
          final Finder rechazo = find.textContaining('ya tiene ${_colones(18000)} abonados');

          final Finder marco =
              find.ancestor(of: rechazo, matching: find.byType(SingleChildScrollView)).first;
          expect(t.getSize(marco).height, greaterThanOrEqualTo(14 * escala));
          expect(_clave('emitir-cobrado').hitTestable(), findsOneWidget);
          expect(t.getRect(_clave('emitir-cobrado')).bottom, lessThanOrEqualTo(568 - teclado));
        });
      }
    }

    testWidgets('la barra nunca pasa del cuerpo, y el botón se puede tocar', (WidgetTester t) async {
      await rechazoConTeclado(t, 2, 300);

      expect(t.takeException(), isNull);
      expect(_clave('emitir-cobrado').hitTestable(), findsOneWidget);
    });
  });

  group('sin poder releer', () {
    testWidgets('lo guardado se dice guardado', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);

      e.documentos.lecturasRestantes = 1;

      await _confirmarTodo(t);

      expect(e.correcciones.veces, 1);
      expect(
        find.textContaining('La corrección se guardó, pero no se pudo volver a leer'),
        findsOneWidget,
      );
      expect(find.textContaining('no se guardó'), findsNothing);

      expect(t.widget<FilledButton>(_clave('ver-documento')).onPressed, isNull);
    });

    testWidgets('lo que cambió y no se guardó se dice sin guardar', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);
      e.documentos.factura = _factura(corregidaEn: DateTime.utc(2026, 12, 20));
      e.documentos.lecturasRestantes = 1;

      await _confirmarTodo(t);

      expect(e.correcciones.veces, 0);
      expect(find.textContaining('así que no se guardó'), findsOneWidget);
      expect(find.textContaining('Tampoco se pudo volver a leer la factura'), findsOneWidget);
      expect(find.textContaining('se guardó, pero'), findsNothing);
    });
  });

  group('salir sin guardar', () {
    testWidgets('sin cambios sale sin preguntar', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      expect(find.byType(PantallaDeEmision), findsNothing);
    });

    testWidgets('con cambios pregunta, también con el botón atrás de Android',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);
      await _rebajar(t, 5000);

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('¿Salir sin guardar?'), findsOneWidget);

      await _tocar(t, _clave('seguir-corrigiendo'));
      expect(find.byType(PantallaDeEmision), findsOneWidget);

      await _tocar(t, find.byType(BackButton));
      await _tocar(t, _clave('salir-sin-guardar'));
      expect(find.byType(PantallaDeEmision), findsNothing);
      expect(e.correcciones.veces, 0);
    });

    testWidgets('lo escrito en la captura sin agregar también cuenta', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);
      await t.enterText(find.widgetWithText(TextField, 'Qué se vendió'), 'Medias');

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
    });
  });

  group('el listado en 320x568 con la letra al doble', () {
    const Map<String, TextScaler> escalas = <String, TextScaler>{
      'al doble': TextScaler.linear(2),
      'al doble como Android 14': _EscalaDeAndroid14(),
    };

    for (final MapEntry<String, TextScaler> escala in escalas.entries) {
      for (final EstadoDeFactura estado in const <EstadoDeFactura>[
        EstadoDeFactura.fiada,
        EstadoDeFactura.anulada,
      ]) {
        testWidgets('una ${estado.name} grande entra y se toca, ${escala.key}',
            (WidgetTester t) async {
          _conTamano(t, const Size(320, 568));
          final _Escenario e = _Escenario(
            factura: _factura(total: 1250000, pagado: 0, clienteId: 'c-1', estado: estado),
          );

          await t.pumpWidget(e.app(escala: escala.value));
          await t.pumpAndSettle();

          final Finder total = find.text(Colones.de(1250000).toString());
          expect(total.hitTestable(), findsOneWidget);
          expect(t.getRect(total).right, lessThanOrEqualTo(320));
          await t.tap(total);
          await t.pumpAndSettle();
          expect(find.textContaining('Día contable: '), findsOneWidget);
        });
      }
    }
  });

  group('lo que queda igual entre un paso y otro', () {
    testWidgets('mientras guarda, «atrás» no saca del editor', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);
      e.correcciones.pausa = Completer<void>();
      await _confirmarTodo(t);

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      expect(find.text('¿Salir sin guardar?'), findsNothing);
      expect(find.byType(PantallaDeEmision), findsOneWidget);
      e.correcciones.pausa!.complete();
      await t.pumpAndSettle();
      expect(find.byType(PantallaDeEmision), findsNothing);
    });

    for (final (String caso, int pagado) in const <(String, int)>[
      ('marcar', 20000),
      ('desmarcar', 5000),
    ]) {
      testWidgets('$caso el fiado es un cambio al salir', (WidgetTester t) async {
        final _Escenario e = _Escenario(
          factura: _factura(pagado: pagado, clienteId: 'c-1'),
          cuenta: pagado == 20000 ? null : _cuenta(fiado: 15000),
        );
        await _abrirEditor(t, e);
        await _alCobro(t);
        await _tocar(t, _clave('fiar-la-venta'));

        await t.binding.handlePopRoute();
        await t.pumpAndSettle();

        expect(find.text('¿Salir sin guardar?'), findsOneWidget);
      });
    }

    testWidgets('otro intento vuelve a avisar del cierre y a pedir la huella',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);
      e.correcciones.fallo = StateError('la base no respondió');
      await _confirmarTodo(t);
      expect(e.huella.vecesSolicitado, 1);
      e.correcciones.fallo = null;
      await _tocar(t, _clave('quitar-pago-0'));
      await _cobrarPor(t, 'SINPE Móvil', 15000);

      await _guardar(t);
      await _darMotivo(t);

      expect(_clave('aviso-del-cierre'), findsOneWidget);
      expect(e.huella.vecesSolicitado, 1, reason: 'El aviso va antes que la huella.');
      await _tocar(t, _clave('confirmar-cierre'));
      expect(e.huella.vecesSolicitado, 2);
      expect(e.correcciones.veces, 2);
    });

    for (final int pagado in const <int>[0, 5000]) {
      testWidgets('una fiada con ₡$pagado pagados sigue fiada tras tocar una línea',
          (WidgetTester t) async {
        final _Escenario e = _Escenario(
          factura: _factura(pagado: pagado, clienteId: 'c-1'),
          cuenta: _cuenta(fiado: 20000 - pagado),
        );
        await _abrirEditor(t, e);
        await _rebajar(t, 2000);
        await _alCobro(t);

        expect(t.widget<SwitchListTile>(_clave('fiar-la-venta')).value, isTrue);
        expect(_clave('quitar-pago-0'), pagado == 0 ? findsNothing : findsOneWidget);
      });
    }

    testWidgets('el fiado que se marcó se recuerda al volver al cobro', (WidgetTester t) async {
      final _Escenario e = _Escenario(factura: _factura(clienteId: 'c-1'));
      await _abrirEditor(t, e);
      await _alCobro(t);
      await _tocar(t, _clave('quitar-pago-0'));
      await _tocar(t, _clave('fiar-la-venta'));
      await _tocar(t, find.text('Volver a revisar'));
      await _tocar(t, find.text('Volver a editar'));
      await _rebajar(t, 2000);
      await _alCobro(t);

      expect(t.widget<SwitchListTile>(_clave('fiar-la-venta')).value, isTrue);
    });

    testWidgets('al volver al listado se ve el total nuevo', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);
      await _confirmarTodo(t);

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      expect(find.text(Colones.de(15000).toString()), findsOneWidget);
    });

    testWidgets('el rechazo anterior se borra del detalle al volver a corregir',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);
      e.documentos.factura = _factura(corregidaEn: DateTime.utc(2026, 12, 20));
      await _confirmarTodo(t);
      expect(find.textContaining('La factura cambió'), findsOneWidget);

      await _tocar(t, _clave('corregir-factura'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();

      expect(find.textContaining('La factura cambió'), findsNothing);
    });

    testWidgets('el rechazo anterior se borra del editor al intentar de nuevo',
        (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _listaParaGuardar(t, e);
      e.correcciones.fallo = StateError('la base no respondió');
      await _confirmarTodo(t);
      expect(find.textContaining('No se pudo guardar'), findsOneWidget);

      await _guardar(t);

      expect(_clave('motivo-de-correccion'), findsOneWidget);
      expect(find.textContaining('No se pudo guardar'), findsNothing);
    });

    testWidgets('mientras se abre la corrección no se puede anular ni abonar',
        (WidgetTester t) async {
      final _Escenario e = _Escenario(
        factura: _factura(pagado: 5000, clienteId: 'c-1'),
        cuenta: _cuenta(fiado: 15000),
      );
      _conTamano(t, const Size(600, 2000));
      await _abrirDetalle(t, e);
      e.cuentas.pausa = Completer<void>();

      await t.tap(_clave('corregir-factura'));
      await t.pump();

      expect(t.widget<OutlinedButton>(_clave('anular-factura')).onPressed, isNull);
      expect(t.widget<FilledButton>(_clave('registrar-abono')).onPressed, isNull);
      e.cuentas.pausa!.complete();
      await t.pumpAndSettle();
      expect(find.byType(PantallaDeEmision), findsOneWidget);
    });
  });

  group('en 320x568', () {
    const Map<String, TextScaler> escalas = <String, TextScaler>{
      'normal': TextScaler.noScaling,
      'al doble': TextScaler.linear(2),
      'al doble como Android 14': _EscalaDeAndroid14(),
    };

    for (final MapEntry<String, TextScaler> escala in escalas.entries) {
      testWidgets('todo se ve y se puede tocar, letra ${escala.key}', (WidgetTester t) async {
        _conTamano(t, const Size(320, 568));
        final _Escenario e = _Escenario(factura: _factura(corregidaEn: _ahora));

        await _abrirDetalle(t, e, escala: escala.value);

        await t.scrollUntilVisible(
          _clave('corregir-factura'),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        await _tocar(t, _clave('corregir-factura'));
        await _rebajar(t, 5000);

        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(_clave('salir-sin-guardar').hitTestable(), findsOneWidget);
        await _tocar(t, _clave('seguir-corrigiendo'));

        await _alCobro(t);
        await _cobrar(t, 15000);
        await _guardar(t);
        expect(_clave('confirmar-motivo').hitTestable(), findsOneWidget);
        await _darMotivo(t);
        expect(_clave('confirmar-cierre').hitTestable(), findsOneWidget);
        await _tocar(t, _clave('confirmar-cierre'));

        expect(e.correcciones.veces, 1);
      });

      testWidgets('el aviso con las cuatro formas entra entero, letra ${escala.key}',
          (WidgetTester t) async {
        _conTamano(t, const Size(320, 568));
        final _Escenario e =
            _Escenario(factura: _factura(total: 90000, pagado: 90000, clienteId: 'c-1'));
        const String largoDeAntes = 'Ana Maximiliana Valladares de la Trinidad Ficticia';
        const String largoDeAhora = 'Beto Bartolomé Santamaría y Montealegre Ficticio';
        e.clientes
          ..llamar('c-1', largoDeAntes)
          ..llamar('c-2', largoDeAhora);
        await _abrirDetalle(t, e, escala: escala.value);
        await t.scrollUntilVisible(
          _clave('corregir-factura'),
          100,
          scrollable: find.byType(Scrollable).last,
        );
        await _tocar(t, _clave('corregir-factura'));
        await _alCobro(t);
        await _pasarABeto(t);
        await _cobrar(t, 10000);
        await _cobrarPor(t, 'SINPE Móvil', 20000);
        await _cobrarPor(t, 'Transferencia', 30000);
        await _tocar(t, _clave('fiar-la-venta'));
        await _guardar(t);
        await _darMotivo(t);

        final List<String> cambios = _cambiosDelCobro(t);
        expect(cambios, <String>[
          'Efectivo: ${_colones(80000)} menos',
          'SINPE Móvil: ${_colones(20000)} más',
          'Transferencia: ${_colones(30000)} más',
          'Fiado: ${_colones(30000)} más',
        ]);
        const String deCliente = 'Cliente: antes $largoDeAntes, ahora $largoDeAhora';
        expect(_cambioDeCliente(t), deCliente);

        final Finder renglon = find.text(deCliente);
        final Finder visor = find.ancestor(of: renglon, matching: find.byType(Scrollable)).first;
        for (final double punta in <double>[0, 1]) {
          await Scrollable.ensureVisible(t.element(renglon), alignment: punta);
          await t.pumpAndSettle();
          final Rect caja = t.getRect(renglon);
          final Rect ventana = t.getRect(visor);
          expect(
            punta == 0 ? caja.top : caja.bottom,
            inInclusiveRange(ventana.top, ventana.bottom),
          );
          expect(caja.left, greaterThanOrEqualTo(0));
          expect(caja.right, lessThanOrEqualTo(320));
        }
        for (final String cambio in cambios) {
          await t.ensureVisible(find.text(cambio));
          await t.pumpAndSettle();
          expect(find.text(cambio).hitTestable(), findsOneWidget);
          final Rect caja = t.getRect(find.text(cambio));
          expect(caja.left, greaterThanOrEqualTo(0));
          expect(caja.right, lessThanOrEqualTo(320));
        }
        expect(_clave('confirmar-cierre').hitTestable(), findsOneWidget);
        await _tocar(t, _clave('confirmar-cierre'));

        expect(e.correcciones.veces, 1);
      });
    }
  });

  group('un toque doble abre una sola vez', () {
    testWidgets('salir con cambios pregunta una vez', (WidgetTester t) async {
      final _Escenario e = _Escenario();
      await _abrirEditor(t, e);
      await _rebajar(t, 5000);
      final VoidCallback tocar = t.widget<BackButton>(find.byType(BackButton)).onPressed ??
          () => Navigator.of(t.element(find.byType(BackButton))).maybePop();
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(find.byType(AlertDialog, skipOffstage: false), findsOneWidget);
    });
  });
}

/// Una escala no lineal como la de Android 14 al 200 %.
class _EscalaDeAndroid14 extends TextScaler {
  const _EscalaDeAndroid14();

  static const List<(double, double)> _tabla = <(double, double)>[
    (0, 0), (8, 16), (12, 24), (14, 28), (18, 36), (24, 40), (30, 44), (100, 100),
  ];

  @override
  double scale(double fontSize) {
    for (int i = 1; i < _tabla.length; i++) {
      final (double sp, double dp) = _tabla[i];
      if (fontSize <= sp) {
        final (double antes, double dpAntes) = _tabla[i - 1];
        return dpAntes + (fontSize - antes) * (dp - dpAntes) / (sp - antes);
      }
    }
    return fontSize;
  }

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => 2;
}
