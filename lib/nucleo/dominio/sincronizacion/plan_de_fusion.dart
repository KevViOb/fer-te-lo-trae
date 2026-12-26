import '../caja/dia_contable.dart';
import '../cliente/codigo_cliente.dart';
import '../cliente/senas_de_cliente.dart';
import '../numeracion/numero_de_documento.dart';
import '../numeracion/serie_de_numeracion.dart';
import '../valor/colones.dart';
import 'avisos_de_fusion.dart';
import 'coherencia.dart';
import 'conjunto_de_registros.dart';
import 'huella.dart';
import 'juntar.dart';
import 'registro.dart';
import 'registro_de_asiento.dart';
import 'registro_de_cliente.dart';
import 'registro_de_cobro.dart';
import 'registro_de_cotizacion.dart';
import 'registro_de_venta.dart';

/// Un registro que hay que agregar o reemplazar en este equipo.
class Cambio<T extends Registro> {
  const Cambio({required this.antes, required this.despues});

  /// Lo que este equipo tenía, o nulo si no lo tenía.
  final T? antes;

  final T despues;

  bool get esNuevo => antes == null;
}

/// Qué tiene que hacer este equipo con lo que recibió, sin haber tocado nada todavía.
class PlanDeFusion {
  const PlanDeFusion._({
    required this.clientes,
    required this.cotizaciones,
    required this.ventas,
    required this.asientos,
    required this.conflictos,
    required this.avisos,
    required this.diasQueCambian,
    required this.numerosRepetidos,
    required this.quedaria,
    required this.huellaFinal,
  });

  /// [indicePropio] es el de [propio], ya calculado para saber qué pedir.
  factory PlanDeFusion.entre({
    required ConjuntoDeRegistros propio,
    required Indice indicePropio,
    required ConjuntoDeRegistros recibido,
    required ResumenDeBytes resumen,
  }) {
    final List<_Par<RegistroDeCliente>> clientes =
        _pares(propio.clientes, recibido.clientes, juntarClientes, _esElMismoCliente);
    final List<_Par<RegistroDeCotizacion>> cotizaciones = _pares(
        propio.cotizaciones, recibido.cotizaciones, juntarCotizaciones, _esLaMismaCotizacion);
    final List<_Par<RegistroDeVenta>> ventas =
        _pares(propio.ventas, recibido.ventas, juntarVentas, _esLaMismaVenta);
    final List<_Par<RegistroDeAsiento>> asientos = _pares(propio.asientos, recibido.asientos,
        juntarAsientos, (RegistroDeAsiento a, RegistroDeAsiento b) => a == b);

    final ConjuntoDeRegistros quedaria = ConjuntoDeRegistros(
      clientes: _conLosPares(propio.clientes, clientes),
      cotizaciones: _conLosPares(propio.cotizaciones, cotizaciones),
      ventas: _conLosPares(propio.ventas, ventas),
      asientos: _conLosPares(propio.asientos, asientos),
    );
    exigirCoherencia(
      <Registro>[
        for (final _Par<RegistroDeCotizacion> par in cotizaciones) par.junto,
        for (final _Par<RegistroDeVenta> par in ventas) par.junto,
      ],
      en: quedaria,
    );

    final List<Cambio<RegistroDeCliente>> clientesQueCambian = _cambios(clientes);
    final List<Cambio<RegistroDeCotizacion>> cotizacionesQueCambian = _cambios(cotizaciones);
    final List<Cambio<RegistroDeVenta>> ventasQueCambian = _cambios(ventas);
    final List<Cambio<RegistroDeAsiento>> asientosQueCambian = _cambios(asientos);
    return PlanDeFusion._(
      clientes: clientesQueCambian,
      cotizaciones: cotizacionesQueCambian,
      ventas: ventasQueCambian,
      asientos: asientosQueCambian,
      conflictos: <Conflicto>[..._deVentas(ventas), ..._deClientes(clientes)],
      avisos: <AvisoDeFusion>[
        for (final _Par<RegistroDeVenta> par in ventas) ..._avisosDe(par),
        ..._cotizacionesVendidasDeMas(ventasQueCambian, quedaria),
        ..._clientesParecidos(clientesQueCambian, propio),
      ],
      diasQueCambian: _dias(ventasQueCambian),
      numerosRepetidos: _repetidos(quedaria),
      quedaria: quedaria,
      huellaFinal: huellaDelConjunto(
        <ClaveDeRegistro, String>{
          ...indicePropio,
          for (final Registro registro in <Registro>[
            for (final Cambio<RegistroDeCliente> uno in clientesQueCambian) uno.despues,
            for (final Cambio<RegistroDeCotizacion> uno in cotizacionesQueCambian) uno.despues,
            for (final Cambio<RegistroDeVenta> uno in ventasQueCambian) uno.despues,
            for (final Cambio<RegistroDeAsiento> uno in asientosQueCambian) uno.despues,
          ])
            registro.clave: huellaDe(registro, resumen),
        },
        resumen,
      ),
    );
  }

  final List<Cambio<RegistroDeCliente>> clientes;
  final List<Cambio<RegistroDeCotizacion>> cotizaciones;
  final List<Cambio<RegistroDeVenta>> ventas;
  final List<Cambio<RegistroDeAsiento>> asientos;

  final List<Conflicto> conflictos;
  final List<AvisoDeFusion> avisos;

  final List<DiaContable> diasQueCambian;

  /// Si hay alguno, no se guarda nada.
  final List<NumeroRepetido> numerosRepetidos;

  /// Todo lo que este equipo tendría después.
  final ConjuntoDeRegistros quedaria;

  /// La huella de [quedaria].
  final String huellaFinal;
}

/// Lo de este equipo, lo del otro, y cómo queda.
typedef _Par<T extends Registro> = ({T? propio, T recibido, T junto});

/// Por identificador, para que lo que digan los dos equipos salga en el mismo orden.
List<_Par<T>> _pares<T extends Registro>(
  Map<String, T> propios,
  Map<String, T> recibidos,
  T Function(T, T) juntar,
  bool Function(T, T) esElMismo,
) =>
    <_Par<T>>[
      for (final String id in recibidos.keys.toList()..sort())
        _par(propios[id], recibidos[id]!, juntar, esElMismo),
    ];

_Par<T> _par<T extends Registro>(
  T? propio,
  T recibido,
  T Function(T, T) juntar,
  bool Function(T, T) esElMismo,
) {
  if (propio == null) {
    return (propio: null, recibido: recibido, junto: recibido);
  }
  if (!esElMismo(propio, recibido)) {
    throw RegistroIlegible(recibido.tipo);
  }
  final T junto = juntar(propio, recibido);

  if (!junto.cabe) {
    throw RegistroIlegible(junto.tipo);
  }
  return (propio: propio, recibido: recibido, junto: junto);
}

bool _esElMismoCliente(RegistroDeCliente a, RegistroDeCliente b) =>
    a.codigo == b.codigo && a.creadoEn == b.creadoEn;

bool _esLaMismaCotizacion(RegistroDeCotizacion a, RegistroDeCotizacion b) =>
    a.contenido == b.contenido;

bool _esLaMismaVenta(RegistroDeVenta a, RegistroDeVenta b) {
  final Map<String, String> deA = <String, String>{
    for (final RegistroDeAbono abono in a.abonos) abono.id: abono.escritura,
  };
  return a.cabecera == b.cabecera &&
      b.abonos.every(
          (RegistroDeAbono abono) => (deA[abono.id] ?? abono.escritura) == abono.escritura);
}

Map<String, T> _conLosPares<T extends Registro>(Map<String, T> propios, List<_Par<T>> pares) =>
    <String, T>{...propios, for (final _Par<T> par in pares) par.junto.id: par.junto};

List<Cambio<T>> _cambios<T extends Registro>(List<_Par<T>> pares) => <Cambio<T>>[
      for (final _Par<T> par in pares)
        if (par.junto != par.propio) Cambio<T>(antes: par.propio, despues: par.junto),
    ];

Iterable<Conflicto> _deVentas(List<_Par<RegistroDeVenta>> pares) sync* {
  for (final (:RegistroDeVenta? propio, :RegistroDeVenta recibido, junto: _) in pares) {
    if (propio == null || !ventasEnConflicto(propio, recibido)) {
      continue;
    }
    yield ganaLaPrimeraVenta(propio, recibido)
        ? ConflictoDeVenta(gana: propio, pierde: recibido)
        : ConflictoDeVenta(gana: recibido, pierde: propio);
  }
}

Iterable<Conflicto> _deClientes(List<_Par<RegistroDeCliente>> pares) sync* {
  for (final (:RegistroDeCliente? propio, :RegistroDeCliente recibido, junto: _) in pares) {
    if (propio != null && clientesEnConflicto(propio, recibido)) {
      yield ConflictoDeCliente(
        id: propio.id,
        codigo: propio.codigo,
        campos: camposDistintos(propio, recibido),
      );
    }
  }
}

/// Lo que hay que saber de una venta.
Iterable<AvisoDeFusion> _avisosDe(_Par<RegistroDeVenta> par) sync* {
  final (:RegistroDeVenta? propio, :RegistroDeVenta recibido, :RegistroDeVenta junto) = par;
  if (junto.version.estaAnulada) {
    if (propio != null &&
        (_anuloSinSaber(propio, recibido) || _anuloSinSaber(recibido, propio))) {
      yield VentaQuedoAnulada(junto);
    }
    return;
  }
  final List<RegistroDeVenta?> lados = <RegistroDeVenta?>[propio, recibido];
  if (lados.any((RegistroDeVenta? lado) =>
      (lado?.cobradoDeMas ?? Colones.cero).monto < junto.cobradoDeMas.monto)) {
    yield SeCobroDeMas(
      junto,
      porCorreccion: lados.any((RegistroDeVenta? lado) =>
          lado != null && lado.version.fiado.monto > junto.version.fiado.monto),
    );
  } else if (junto.abonaronOtros &&
      lados.any((RegistroDeVenta? lado) => !(lado?.abonaronOtros ?? false))) {
    yield AbonoDeOtroCliente(junto);
  }
}

/// Si quien tiene [anulada] no sabía de un abono o de una corrección que tiene [otra].
bool _anuloSinSaber(RegistroDeVenta anulada, RegistroDeVenta otra) {
  if (!anulada.version.estaAnulada) {
    return false;
  }
  final Set<String> conocidos = <String>{
    for (final RegistroDeAbono abono in anulada.abonos) abono.id,
  };
  return !otra.abonos.every((RegistroDeAbono abono) => conocidos.contains(abono.id)) ||
      (!otra.version.estaAnulada && ventasEnConflicto(anulada, otra));
}

/// Solo si una de las ventas acaba de entrar.
Iterable<AvisoDeFusion> _cotizacionesVendidasDeMas(
  List<Cambio<RegistroDeVenta>> cambios,
  ConjuntoDeRegistros quedaria,
) sync* {
  final Set<String> conVentaNueva = <String>{
    for (final Cambio<RegistroDeVenta> cambio in cambios)
      if (cambio.esNuevo && !cambio.despues.version.estaAnulada) ?cambio.despues.cotizacionOrigenId,
  };
  if (conVentaNueva.isEmpty) {
    return;
  }
  final Map<String, List<RegistroDeVenta>> ventas = <String, List<RegistroDeVenta>>{};
  for (final RegistroDeVenta venta in quedaria.ventas.values) {
    if (!venta.version.estaAnulada && conVentaNueva.contains(venta.cotizacionOrigenId)) {
      ventas.putIfAbsent(venta.cotizacionOrigenId!, () => <RegistroDeVenta>[]).add(venta);
    }
  }
  for (final String id in ventas.keys.toList()..sort()) {
    if (ventas[id]!.length > 1) {
      yield CotizacionVendidaDeMas(
        quedaria.cotizaciones[id]!,
        ventas[id]!..sort((RegistroDeVenta a, RegistroDeVenta b) => a.numero - b.numero),
      );
    }
  }
}

/// El que entra contra los que ya estaban.
Iterable<AvisoDeFusion> _clientesParecidos(
  List<Cambio<RegistroDeCliente>> cambios,
  ConjuntoDeRegistros propio,
) sync* {
  final Map<String, List<RegistroDeCliente>> porSena = <String, List<RegistroDeCliente>>{};
  for (final RegistroDeCliente cliente in propio.clientes.values) {
    for (final String sena in _senas(cliente)) {
      porSena.putIfAbsent(sena, () => <RegistroDeCliente>[]).add(cliente);
    }
  }
  for (final Cambio<RegistroDeCliente> cambio in cambios) {
    if (!cambio.esNuevo) {
      continue;
    }
    final Set<RegistroDeCliente> parecidos = <RegistroDeCliente>{
      for (final String sena in _senas(cambio.despues)) ...?porSena[sena],
    };
    for (final RegistroDeCliente otro in parecidos) {
      yield cambio.despues.codigo < otro.codigo
          ? ClienteTalVezRepetido(cambio.despues, otro)
          : ClienteTalVezRepetido(otro, cambio.despues);
    }
  }
}

List<String> _senas(RegistroDeCliente cliente) =>
    senasDeCliente(nombre: cliente.nombre, whatsapp: cliente.whatsapp);

/// Los días en que lo que suma alguna venta cambió, comparado día por día y no venta por venta.
List<DiaContable> _dias(List<Cambio<RegistroDeVenta>> cambios) {
  final Map<(DiaContable, String), int> diferencia = <(DiaContable, String), int>{};
  for (final Cambio<RegistroDeVenta> cambio in cambios) {
    for (final (RegistroDeVenta? venta, int signo) in <(RegistroDeVenta?, int)>[
      (cambio.antes, -1),
      (cambio.despues, 1),
    ]) {
      if (venta == null || !venta.estado.cuentaComoVenta) {
        continue;
      }
      void sumar(DiaContable dia, String que, int cuanto) =>
          diferencia[(dia, que)] = (diferencia[(dia, que)] ?? 0) + signo * cuanto;
      sumar(venta.diaContable, 'facturas', 1);
      sumar(venta.diaContable, 'vendido', venta.version.total.monto);
      for (final CobroRegistrado pago in venta.version.pagos) {
        sumar(venta.diaContable, pago.forma.clave, pago.monto.monto);
      }
      for (final RegistroDeAbono abono in venta.abonos) {
        sumar(abono.diaContable, abono.cobro.forma.clave, abono.monto.monto);
      }
    }
  }
  final Set<DiaContable> dias = <DiaContable>{
    for (final MapEntry<(DiaContable, String), int> una in diferencia.entries)
      if (una.value != 0) una.key.$1,
  };
  return dias.toList()..sort((DiaContable a, DiaContable b) => a.texto.compareTo(b.texto));
}

List<NumeroRepetido> _repetidos(ConjuntoDeRegistros quedaria) {
  final List<NumeroRepetido> repetidos = <NumeroRepetido>[];
  void revisar(TipoDeRegistro tipo, Iterable<int> numeros, String Function(int) presentar) {
    final Set<int> vistos = <int>{};
    final Set<int> dobles = numeros.where((int numero) => !vistos.add(numero)).toSet();
    for (final int numero in dobles.toList()..sort()) {
      repetidos.add(NumeroRepetido(tipo, presentar(numero)));
    }
  }

  revisar(
    TipoDeRegistro.cliente,
    quedaria.clientes.values.map((RegistroDeCliente c) => c.codigo),
    (int codigo) => CodigoCliente(codigo).presentado,
  );
  revisar(
    TipoDeRegistro.cotizacion,
    quedaria.cotizaciones.values.map((RegistroDeCotizacion c) => c.numero),
    (int valor) =>
        NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: valor).presentado,
  );
  revisar(
    TipoDeRegistro.venta,
    quedaria.ventas.values.map((RegistroDeVenta v) => v.numero),
    (int valor) => NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: valor).presentado,
  );
  return repetidos;
}
