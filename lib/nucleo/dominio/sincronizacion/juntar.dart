/// Cómo queda un registro que los dos equipos tienen distinto.
library;

import 'registro.dart';
import 'registro_de_asiento.dart';
import 'registro_de_cliente.dart';
import 'registro_de_cobro.dart';
import 'registro_de_cotizacion.dart';
import 'registro_de_venta.dart';

/// Gana una versión entera, y los abonos de los dos se suman.
RegistroDeVenta juntarVentas(RegistroDeVenta a, RegistroDeVenta b) {
  final RegistroDeVenta gana = ganaLaPrimeraVenta(a, b) ? a : b;
  return RegistroDeVenta(
    id: gana.id,
    numero: gana.numero,
    fechaHora: gana.fechaHora,
    diaContable: gana.diaContable,
    usuarioId: gana.usuarioId,
    dispositivoId: gana.dispositivoId,
    cotizacionOrigenId: gana.cotizacionOrigenId,
    version: gana.version,
    abonos: _abonosDeLasDos(a, b),
    versionesPrevias: a.conocidas.union(b.conocidas),
  );
}

/// Si la versión que queda es la de [a].
bool ganaLaPrimeraVenta(RegistroDeVenta a, RegistroDeVenta b) {
  if (a.version.estaAnulada != b.version.estaAnulada) {
    return a.version.estaAnulada;
  }
  if (a.marca != b.marca) {
    return a.marca > b.marca;
  }
  final int porVersion = a.version.escritura.compareTo(b.version.escritura);
  return porVersion != 0 ? porVersion > 0 : a.cabecera.compareTo(b.cabecera) >= 0;
}

/// Si los dos la cambiaron sin conocer lo del otro.
bool ventasEnConflicto(RegistroDeVenta a, RegistroDeVenta b) {
  final AnulacionRegistrada? deA = a.version.anulacion;
  final AnulacionRegistrada? deB = b.version.anulacion;
  final bool dicenLoMismo = a.version.contenido == b.version.contenido &&
      (deA == null || deB == null || deA.id == deB.id);
  return !dicenLoMismo && _ningunoConocia(a, b);
}

/// Los abonos nunca se pierden.
Iterable<RegistroDeAbono> _abonosDeLasDos(RegistroDeVenta a, RegistroDeVenta b) {
  final Map<String, RegistroDeAbono> porId = <String, RegistroDeAbono>{
    for (final RegistroDeAbono abono in a.abonos) abono.id: abono,
  };
  for (final RegistroDeAbono abono in b.abonos) {
    final RegistroDeAbono? puesto = porId[abono.id];
    if (puesto == null || abono.escritura.compareTo(puesto.escritura) > 0) {
      porId[abono.id] = abono;
    }
  }
  return porId.values;
}

/// `convertida` le gana a `vigente`.
RegistroDeCotizacion juntarCotizaciones(RegistroDeCotizacion a, RegistroDeCotizacion b) =>
    a.convertida == b.convertida ? _laQueSeEscribeDespues(a, b) : (a.convertida ? a : b);

RegistroDeCliente juntarClientes(RegistroDeCliente a, RegistroDeCliente b) {
  final bool ganaA =
      a.marca == b.marca ? a.datos.compareTo(b.datos) >= 0 : a.marca > b.marca;
  final RegistroDeCliente gana = ganaA ? a : b;
  return RegistroDeCliente(
    id: gana.id,
    codigo: gana.codigo,
    nombre: gana.nombre,
    whatsapp: gana.whatsapp,
    correo: gana.correo,
    creadoEn: gana.creadoEn,
    modificadoEn: gana.modificadoEn,
    versionesPrevias: a.conocidas.union(b.conocidas),
  );
}

bool clientesEnConflicto(RegistroDeCliente a, RegistroDeCliente b) =>
    camposDistintos(a, b).isNotEmpty && _ningunoConocia(a, b);

List<CampoDeCliente> camposDistintos(RegistroDeCliente a, RegistroDeCliente b) => <CampoDeCliente>[
      if (a.nombre != b.nombre) CampoDeCliente.nombre,
      if (a.whatsapp != b.whatsapp) CampoDeCliente.whatsapp,
      if (a.correo != b.correo) CampoDeCliente.correo,
    ];

/// Un asiento no cambia.
RegistroDeAsiento juntarAsientos(RegistroDeAsiento a, RegistroDeAsiento b) =>
    _laQueSeEscribeDespues(a, b);

/// Con la misma marca y distinto contenido, ninguno conocía lo del otro.
bool _ningunoConocia(RegistroConVersiones a, RegistroConVersiones b) =>
    a.marca == b.marca || (!a.conocidas.contains(b.marca) && !b.conocidas.contains(a.marca));

T _laQueSeEscribeDespues<T extends Registro>(T a, T b) =>
    a.escritura.compareTo(b.escritura) >= 0 ? a : b;
