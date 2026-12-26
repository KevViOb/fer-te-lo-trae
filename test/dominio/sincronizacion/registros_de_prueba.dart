/// Los registros con que se arman las pruebas de juntar.
library;

import 'dart:convert';

import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/huella_sha256.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/plan_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_asiento.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_venta.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

final String rafael = PersonaDelNegocio.propietario.id;
final String gabriela = PersonaDelNegocio.colaboradora.id;

const List<int> Function(List<int>) resumen = _resumen;
List<int> _resumen(List<int> bytes) => const HuellaSha256().sha256(bytes);

/// El martes 1 de diciembre de 2026 al mediodía de Costa Rica.
final int t0 = MarcaDeTiempo.aEnteroObligatorio(DateTime.utc(2026, 12, 1, 18));

DiaContable diaDe(int marca) => DiaContable.deTexto(
      MarcaDeTiempo.aFechaObligatoria(marca - 6 * 60 * 60 * 1000)
          .toIso8601String()
          .substring(0, 10),
    );

LineaDocumento producto(int precio, {String id = 'linea-1', int cantidad = 1, int orden = 1}) =>
    LineaProducto(
      id: id,
      orden: orden,
      descripcion: 'Camisa',
      cantidad: cantidad,
      precioUnitario: Colones.de(precio),
      descuento: const SinDescuento(),
      talla: 'M',
    );

CobroRegistrado cobro(int monto, {String id = 'pago-1', int? en, FormaDePago? forma}) {
  final FormaDePago como = forma ?? FormaDePago.efectivo;
  return CobroRegistrado(
    id: id,
    forma: como,
    monto: Colones.de(monto),
    efectivoEntregado: como == FormaDePago.efectivo ? Colones.de(monto) : null,
    referencia: null,
    fechaHora: en ?? t0,
  );
}

RegistroDeAbono abono(int monto, {required String id, int? en, String cliente = 'ana', String? de}) =>
    RegistroDeAbono(
      cobro: cobro(monto, id: id, en: en ?? t0 + 1000),
      clienteId: cliente,
      diaContable: diaDe(en ?? t0 + 1000),
      usuarioId: de ?? rafael,
    );

AnulacionRegistrada anulada(int en, {String id = 'anulacion-1', String motivo = 'Se devolvió'}) =>
    AnulacionRegistrada(id: id, usuarioId: rafael, motivo: motivo, fechaHora: en);

/// Una venta de [total] con [fiado] a deber y el resto en efectivo.
VersionDeVenta version({
  int total = 10000,
  int fiado = 0,
  String? cliente = 'ana',
  int? corregidaEn,
  AnulacionRegistrada? anulacion,
  List<LineaDocumento>? lineas,
}) =>
    VersionDeVenta(
      clienteId: cliente,
      lineas: lineas ?? <LineaDocumento>[producto(total)],
      descuentoTotal: const SinDescuento(),
      pagos: <CobroRegistrado>[if (total > fiado) cobro(total - fiado)],
      fiado: Colones.de(fiado),
      corregidaEn: corregidaEn,
      anulacion: anulacion,
    );

RegistroDeVenta venta({
  String id = 'venta-1',
  int numero = 1,
  int? en,
  VersionDeVenta? con,
  List<RegistroDeAbono> abonos = const <RegistroDeAbono>[],
  List<int> previas = const <int>[],
  String? cotizacion,
}) =>
    RegistroDeVenta(
      id: id,
      numero: numero,
      fechaHora: en ?? t0,
      diaContable: diaDe(en ?? t0),
      usuarioId: rafael,
      dispositivoId: 'celular-de-rafael',
      cotizacionOrigenId: cotizacion,
      version: con ?? version(),
      abonos: abonos,
      versionesPrevias: previas,
    );

/// Una segunda venta que no comparte ningún identificador con la primera.
RegistroDeVenta otraVenta({
  String id = 'venta-2',
  int numero = 5000,
  int total = 10000,
  String? cliente = 'ana',
  String? cotizacion,
  int? en,
}) =>
    venta(
      id: id,
      numero: numero,
      en: en,
      cotizacion: cotizacion,
      con: VersionDeVenta(
        clienteId: cliente,
        lineas: <LineaDocumento>[producto(total, id: 'linea-de-$id')],
        descuentoTotal: const SinDescuento(),
        pagos: <CobroRegistrado>[cobro(total, id: 'pago-de-$id', en: en)],
        fiado: Colones.cero,
      ),
    );

RegistroDeCotizacion cotizacion({
  String id = 'cotizacion-1',
  int numero = 1,
  bool convertida = false,
  String? cliente,
}) =>
    RegistroDeCotizacion(
      id: id,
      numero: numero,
      fechaHora: t0,
      clienteId: cliente,
      usuarioId: gabriela,
      dispositivoId: 'celular-de-gabriela',
      lineas: <LineaDocumento>[producto(10000, id: 'linea-de-$id')],
      descuentoTotal: const SinDescuento(),
      venceEl: t0 + 3 * 24 * 60 * 60 * 1000,
      convertida: convertida,
    );

RegistroDeCliente cliente({
  String id = 'ana',
  int codigo = 1,
  String nombre = 'Ana Mora',
  String? whatsapp,
  String? correo,
  int? modificadoEn,
  List<int> previas = const <int>[],
}) =>
    RegistroDeCliente(
      id: id,
      codigo: codigo,
      nombre: nombre,
      whatsapp: whatsapp,
      correo: correo,
      creadoEn: t0,
      modificadoEn: modificadoEn,
      versionesPrevias: previas,
    );

RegistroDeAsiento asiento({
  String id = 'asiento-1',
  String tipo = 'cliente.corregido',
  String detalle = '0001',
  String? autor,
  String? antes,
  String? despues,
  EquipoDelNegocio? equipo,
}) =>
    RegistroDeAsiento(
      id: id,
      momento: t0,
      tipoDeAsiento: tipo,
      detalle: detalle,
      idAutor: autor,
      valorAnterior: antes,
      valorNuevo: despues,
      equipo: equipo,
    );

/// Si guardarlo no cambiaría nada.
bool sinCambios(PlanDeFusion plan) =>
    plan.clientes.isEmpty &&
    plan.cotizaciones.isEmpty &&
    plan.ventas.isEmpty &&
    plan.asientos.isEmpty;

/// Lo mismo, después de escribirlo, mandarlo y leerlo como JSON.
Map<String, Object?> comoLlega(Map<String, Object?> mapa) =>
    jsonDecode(jsonEncode(mapa)) as Map<String, Object?>;
