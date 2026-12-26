import 'dart:typed_data';

import '../../dominio/cliente/cliente.dart';
import '../../dominio/documento/abonos_impresos.dart';
import '../../dominio/documento/cliente_impreso.dart';
import '../../dominio/documento/cotizacion.dart';
import '../../dominio/documento/documento.dart';
import '../../dominio/documento/factura.dart';
import '../puertos/salida/generador_pdf.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_clientes.dart';
import '../puertos/salida/repositorio_cuentas_por_cobrar.dart';

/// El documento nombra un cliente que este equipo no tiene, y sin él el papel no se produce.
class ClienteAusente implements Exception {
  const ClienteAusente(this.clienteId);

  /// El identificador que el documento guarda y este equipo no tiene.
  final String clienteId;

  @override
  String toString() => 'ClienteAusente: el cliente $clienteId no está en este equipo';
}

/// El papel de una factura, y de cuál de sus abonos es la prueba.
class PapelDeFactura {
  const PapelDeFactura({required this.pdf, required this.factura, required this.numeroDeAbono});

  final Uint8List pdf;
  final Factura factura;

  /// Nulo si no destaca ninguno.
  final int? numeroDeAbono;
}

/// Producir el papel de una factura, con su cliente y sus abonos resueltos.
class ProducirPapelDeFactura {
  const ProducirPapelDeFactura({
    required GeneradorPDF pdf,
    required RepositorioClientes clientes,
    required RepositorioCuentasPorCobrar cuentas,
    required Reloj reloj,
  })  : _pdf = pdf,
        _clientes = clientes,
        _cuentas = cuentas,
        _reloj = reloj;

  final GeneradorPDF _pdf;
  final RepositorioClientes _clientes;
  final RepositorioCuentasPorCobrar _cuentas;
  final Reloj _reloj;

  /// El papel de [factura].
  Future<PapelDeFactura> de(Factura factura, {String? abonoId}) async {
    final ClienteImpreso? cliente = await _clienteDe(factura, _clientes);

    final DateTime al = _reloj.momentoActual;
    final AbonosImpresos? abonos = AbonosImpresos.de(
      factura,
      abonos: await _cuentas.abonosDe(factura.id),
      al: al,
      abonoId: abonoId,
    );

    return PapelDeFactura(
      pdf: await _pdf.generar(factura, cliente, abonos),
      factura: factura,
      numeroDeAbono: abonos?.este?.numero,
    );
  }
}

/// Producir el papel de una cotización, con su cliente resuelto.
class ProducirPapelDeCotizacion {
  const ProducirPapelDeCotizacion(this._pdf, this._clientes);

  final GeneradorPDF _pdf;
  final RepositorioClientes _clientes;

  /// El papel de [cotizacion].
  Future<Uint8List> de(Cotizacion cotizacion) async =>
      _pdf.generar(cotizacion, await _clienteDe(cotizacion, _clientes), null);
}

/// El cliente de [documento], o nulo si no lleva.
Future<ClienteImpreso?> _clienteDe(Documento documento, RepositorioClientes clientes) async {
  final String? clienteId = documento.clienteId;
  if (clienteId == null) {
    return null;
  }
  final Cliente? cliente = await clientes.porId(clienteId);
  if (cliente == null) {
    throw ClienteAusente(clienteId);
  }
  return ClienteImpreso.de(cliente);
}
