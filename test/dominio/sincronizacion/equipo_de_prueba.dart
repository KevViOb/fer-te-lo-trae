/// Un equipo que trabaja solo y a veces se sincroniza, sin base de datos ni red.
library;

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/avisos_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/conjunto_de_registros.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/huella.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/plan_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_asiento.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_venta.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/validar_recibido.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

import 'registros_de_prueba.dart';

const LectorDeRegistros _lector = LectorDeRegistros(MarcaDeTiempo.aFechaObligatoria);

/// Lo que pasó de verdad en los tres equipos, visto desde afuera.
class Testigo {
  final Map<String, RegistroDeAbono> abonos = <String, RegistroDeAbono>{};
  final Set<String> ventas = <String>{};
  final Set<String> anuladas = <String>{};
  final Set<String> convertidas = <String>{};
  final Set<String> clientes = <String>{};
  /// Cómo se escribió cada uno.
  final Map<String, String> asientos = <String, String>{};

  /// De qué versión salió cada versión de cada venta.
  final Map<String, VersionDeVenta?> origen = <String, VersionDeVenta?>{};
  final Map<String, List<RegistroDeVenta>> versiones = <String, List<RegistroDeVenta>>{};

  /// Las que un conflicto nombró como descartadas.
  final Map<String, List<VersionDeVenta>> descartadas = <String, List<VersionDeVenta>>{};

  void version(RegistroDeVenta venta, VersionDeVenta? desde) {
    origen['${venta.id} ${venta.version.escritura}'] = desde;
    versiones.putIfAbsent(venta.id, () => <RegistroDeVenta>[]).add(venta);
  }

  /// [desde] y todas las que reemplazó.
  Set<String> linaje(String id, VersionDeVenta? desde) => <String>{
        for (VersionDeVenta? una = desde; una != null; una = origen['$id ${una.escritura}'])
          una.escritura,
      };
}

class Equipo {
  Equipo(this.nombre, this._numero, this._azar, this._testigo, {required this.desfase});

  final String nombre;
  int _numero;
  final Random _azar;
  final Testigo _testigo;

  /// Cuánto adelanta o atrasa su reloj.
  final int desfase;

  ConjuntoDeRegistros tiene = const ConjuntoDeRegistros();
  int _ids = 0;

  String _id(String de) => '$de-$nombre-${_ids++}';

  T _una<T>(Iterable<T> de) => de.elementAt(_azar.nextInt(de.length));

  void poner(Registro registro) => tiene = ConjuntoDeRegistros.de(<Registro>[
        for (final Registro uno in tiene.todos)
          if (uno.clave != registro.clave) uno,
        registro,
      ]);

  void _asentar() {
    final RegistroDeAsiento nuevo = asiento(
      id: _id('asiento'),
      autor: _una(<String?>[null, rafael, gabriela]),
      equipo: _una(<EquipoDelNegocio?>[null, ...EquipoDelNegocio.values]),
    );
    _testigo.asientos[nuevo.id] = nuevo.escritura;
    poner(nuevo);
  }

  /// Una operación cualquiera, si hay sobre qué hacerla.
  void trabajar(int ahora) {
    final int hora = ahora + desfase;
    switch (_azar.nextInt(10)) {
      case 0:
        registrarCliente(hora);
      case 1:
        editarCliente(hora);
      case 2:
        emitir(hora);
      case 3:
        cotizar(hora);
      case 4:
        convertir(hora);
      case 5 || 6:
        abonar(hora);
      case 7 || 8:
        corregir(hora);
      default:
        anular(hora);
    }
  }

  void registrarCliente(int hora) {
    final RegistroDeCliente nuevo = RegistroDeCliente(
      id: _id('cliente'),
      codigo: _numero++,
      nombre: _una(<String>['Ana Mora', 'Berta Solís', 'Carla Rojas']),
      whatsapp: _una(<String?>[null, '8888-8888', '7777-7777']),
      correo: null,
      creadoEn: hora,
    );
    _testigo.clientes.add(nuevo.id);
    poner(nuevo);
  }

  void editarCliente(int hora) {
    if (tiene.clientes.isEmpty) {
      return;
    }
    final RegistroDeCliente antes = _una(tiene.clientes.values);
    final RegistroDeCliente despues = RegistroDeCliente(
      id: antes.id,
      codigo: antes.codigo,
      nombre: _una(<String>['Ana Mora', 'Ana María Mora', 'Berta Solís']),
      whatsapp: _una(<String?>[null, '8888-8888', '6666-6666']),
      correo: _una(<String?>[null, 'correo@casa.cr']),
      creadoEn: antes.creadoEn,
      modificadoEn: _siguiente(hora, antes.marca),
      versionesPrevias: antes.conocidas,
    );
    if (<Object?>[antes.nombre, antes.whatsapp, antes.correo].toString() ==
        <Object?>[despues.nombre, despues.whatsapp, despues.correo].toString()) {
      return;
    }
    poner(despues);
    _asentar();
  }

  /// Cobrada, fiada entera o fiada en parte.
  VersionDeVenta _venta(int hora, {String? cliente, int minimoFiado = 0, int? corregidaEn}) {
    final int total = minimoFiado + 1000 * (1 + _azar.nextInt(9));
    final int fiado = cliente == null
        ? 0
        : _una(<int>[if (minimoFiado == 0) 0, max(minimoFiado, total ~/ 2), total]);
    return VersionDeVenta(
      clienteId: cliente,
      lineas: <LineaDocumento>[producto(total, id: _id('linea'))],
      descuentoTotal: const SinDescuento(),
      pagos: <CobroRegistrado>[
        if (total > fiado)
          cobro(total - fiado, id: _id('pago'), en: hora, forma: _una(FormaDePago.values)),
      ],
      fiado: Colones.de(fiado),
      corregidaEn: corregidaEn,
    );
  }

  String? _algunCliente() => tiene.clientes.isEmpty || _azar.nextInt(4) == 0
      ? null
      : _una(tiene.clientes.keys);

  void emitir(int hora, {String? cotizacionId}) {
    final RegistroDeVenta nueva = RegistroDeVenta(
      id: _id('venta'),
      numero: _numero++,
      fechaHora: hora,
      diaContable: diaDe(hora),
      usuarioId: _una(<String>[rafael, gabriela]),
      dispositivoId: nombre,
      cotizacionOrigenId: cotizacionId,
      version: _venta(hora, cliente: _algunCliente()),
      abonos: const <RegistroDeAbono>[],
    );
    _testigo.ventas.add(nueva.id);
    _testigo.version(nueva, null);
    poner(nueva);
  }

  void cotizar(int hora) => poner(cotizacion(id: _id('cotizacion'), numero: _numero++));

  void convertir(int hora) {
    final Iterable<RegistroDeCotizacion> vigentes =
        tiene.cotizaciones.values.where((RegistroDeCotizacion c) => !c.convertida);
    if (vigentes.isEmpty) {
      return;
    }
    final RegistroDeCotizacion una = _una(vigentes);
    poner(cotizacion(id: una.id, numero: una.numero, convertida: true));
    _testigo.convertidas.add(una.id);
    emitir(hora, cotizacionId: una.id);
  }

  Iterable<RegistroDeVenta> get _vivas =>
      tiene.ventas.values.where((RegistroDeVenta v) => !v.version.estaAnulada);

  void abonar(int hora) {
    final Iterable<RegistroDeVenta> conSaldo =
        _vivas.where((RegistroDeVenta v) => v.saldo != Colones.cero);
    if (conSaldo.isEmpty) {
      return;
    }
    final RegistroDeVenta una = _una(conSaldo);
    final int saldo = una.saldo.monto;
    final RegistroDeAbono nuevo = abono(
      _azar.nextBool() ? saldo : 1 + _azar.nextInt(saldo),
      id: _id('abono'),
      en: hora,
      cliente: una.clienteDeLaCuenta!,
    );
    _testigo.abonos[nuevo.id] = nuevo;
    poner(_con(una, abonos: <RegistroDeAbono>[...una.abonos, nuevo]));
  }

  void corregir(int hora) {
    if (_vivas.isEmpty) {
      return;
    }
    final RegistroDeVenta una = _una(_vivas);
    final bool abonada = una.abonos.isNotEmpty;
    final RegistroDeVenta corregida = _con(
      una,
      version: _venta(
        hora,
        cliente: abonada ? una.clienteDeLaCuenta : _algunCliente(),
        minimoFiado: una.abonado.monto,
        corregidaEn: _siguiente(hora, una.marca),
      ),
    );
    _testigo.version(corregida, una.version);
    poner(corregida);
    _asentar();
  }

  void anular(int hora) {
    if (_vivas.isEmpty) {
      return;
    }
    final RegistroDeVenta una = _una(_vivas);
    final VersionDeVenta v = una.version;
    final RegistroDeVenta quedo = _con(
      una,
      version: VersionDeVenta(
        clienteId: v.clienteId,
        lineas: v.lineas,
        descuentoTotal: v.descuentoTotal,
        pagos: v.pagos,
        fiado: v.fiado,
        corregidaEn: v.corregidaEn,
        anulacion: anulada(_siguiente(hora, una.marca), id: _id('anulacion')),
      ),
    );
    _testigo.anuladas.add(una.id);
    _testigo.version(quedo, una.version);
    poner(quedo);
    _asentar();
  }

  static int _siguiente(int hora, int anterior) => max(hora, anterior + 1);

  RegistroDeVenta _con(
    RegistroDeVenta venta, {
    VersionDeVenta? version,
    List<RegistroDeAbono>? abonos,
  }) =>
      RegistroDeVenta(
        id: venta.id,
        numero: venta.numero,
        fechaHora: venta.fechaHora,
        diaContable: venta.diaContable,
        usuarioId: venta.usuarioId,
        dispositivoId: venta.dispositivoId,
        cotizacionOrigenId: venta.cotizacionOrigenId,
        version: version ?? venta.version,
        abonos: abonos ?? venta.abonos,
        versionesPrevias: venta.conocidas,
      );

  /// Los dos comparan huellas, se mandan lo que difiere, y cada uno arma su plan.
  (PlanDeFusion, PlanDeFusion) sincronizarCon(Equipo otro) {
    final Indice mio = tiene.indice(resumen);
    final Indice suyo = otro.tiene.indice(resumen);
    ConjuntoDeRegistros mandar(ConjuntoDeRegistros de, Indice propio, Indice ajeno) =>
        ConjuntoDeRegistros.de(<Registro>[
          for (final MapEntry<ClaveDeRegistro, String> uno in propio.entries)
            if (ajeno[uno.key] != uno.value)
              _lector.leer(comoLlega(de.buscar(uno.key)!.aMapa())),
        ]);
    final PlanDeFusion aca = PlanDeFusion.entre(
      propio: tiene,
      indicePropio: mio,
      recibido: mandar(otro.tiene, suyo, mio),
      resumen: resumen,
    );
    final PlanDeFusion alla = PlanDeFusion.entre(
      propio: otro.tiene,
      indicePropio: suyo,
      recibido: mandar(tiene, mio, suyo),
      resumen: resumen,
    );
    expect(aca.numerosRepetidos, isEmpty);
    expect(aca.huellaFinal, alla.huellaFinal);
    expect(aca.huellaFinal, huellaDelConjunto(aca.quedaria.indice(resumen), resumen));
    for (final ConflictoDeVenta conflicto in aca.conflictos.whereType<ConflictoDeVenta>()) {
      _testigo.descartadas
          .putIfAbsent(conflicto.gana.id, () => <VersionDeVenta>[])
          .add(conflicto.pierde.version);
    }
    tiene = aca.quedaria;
    otro.tiene = alla.quedaria;
    return (aca, alla);
  }
}
