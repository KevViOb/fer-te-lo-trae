import '../linea/linea_documento.dart';
import 'conjunto_de_registros.dart';
import 'registro.dart';
import 'registro_de_cobro.dart';
import 'registro_de_cotizacion.dart';
import 'registro_de_venta.dart';

/// Que lo recibido encaje con lo que hay.
void exigirCoherencia(Iterable<Registro> recibidos, {required ConjuntoDeRegistros en}) {
  final Set<String?> vendidas = <String?>{
    for (final RegistroDeVenta venta in en.ventas.values) venta.cotizacionOrigenId,
  };
  for (final Registro registro in recibidos) {
    final bool leFaltaSuVenta = registro is RegistroDeCotizacion &&
        registro.convertida &&
        !vendidas.contains(registro.id);
    if (leFaltaSuVenta || !_nombraLoQueExiste(registro, en)) {
      throw RegistroIlegible(registro.tipo);
    }
  }
  final Set<String> documentos = <String>{};
  final Set<String> lineas = <String>{};
  final Set<String> pagos = <String>{};
  final Set<String> abonos = <String>{};
  final Set<String> anulaciones = <String>{};
  void unaVez(Set<String> vistos, String id, Registro de) {
    if (!vistos.add(id)) {
      throw RegistroIlegible(de.tipo);
    }
  }

  void contenido(Registro documento, List<LineaDocumento> lineasDe) {
    unaVez(documentos, documento.id, documento);
    for (final LineaDocumento linea in lineasDe) {
      unaVez(lineas, linea.id, documento);
    }
  }

  for (final RegistroDeCotizacion cotizacion in en.cotizaciones.values) {
    contenido(cotizacion, cotizacion.lineas);
  }
  for (final RegistroDeVenta venta in en.ventas.values) {
    contenido(venta, venta.version.lineas);
    for (final CobroRegistrado pago in venta.version.pagos) {
      unaVez(pagos, pago.id, venta);
    }
    for (final RegistroDeAbono abono in venta.abonos) {
      unaVez(abonos, abono.id, venta);
    }
    if (venta.version.anulacion case final AnulacionRegistrada anulacion) {
      unaVez(anulaciones, anulacion.id, venta);
    }
  }
}

bool _nombraLoQueExiste(Registro registro, ConjuntoDeRegistros en) {
  bool hayCliente(String? id) => id == null || en.clientes.containsKey(id);
  return switch (registro) {
    RegistroDeCotizacion() => hayCliente(registro.clienteId),
    RegistroDeVenta() => hayCliente(registro.version.clienteId) &&
        registro.abonos.every((RegistroDeAbono abono) => hayCliente(abono.clienteId)) &&
        (registro.cotizacionOrigenId == null ||
            en.cotizaciones.containsKey(registro.cotizacionOrigenId)),
    _ => true,
  };
}
