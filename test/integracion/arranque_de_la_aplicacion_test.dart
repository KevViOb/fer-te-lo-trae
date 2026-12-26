import 'dart:math' as math;
import 'dart:async';

import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/adaptadores/entrada/tarjeta_de_fila.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/apertura_de_la_base.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/comprobar_contrasena.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/estado_de_ingreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/entrar_con_el_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/apagar_ingreso_con_el_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/activar_ingreso_con_el_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/recuperar_base_danada.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/base_apartada.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/propietario_en_la_copia.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import '../aplicacion/dobles_de_respaldos.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/ajustar_numeracion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_estado_de_respaldos.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/marcar_equipo_nuevo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/restaurar_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/sacar_respaldo.dart';
import 'package:flutter/material.dart';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/bitacora.dart';
import 'package:fertelotrae/adaptadores/entrada/logotipo.dart';
import 'package:fertelotrae/adaptadores/entrada/pantallas_de_base_sin_abrir.dart';
import 'package:fertelotrae/adaptadores/entrada/campo_secreto.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_numeracion.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_respaldos.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_dispositivo_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/registro_de_hechos_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_registro.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/activar_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/apagar_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_diagnostico.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/estado_de_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/guardia_de_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/estado_del_equipo.dart';
import 'package:fertelotrae/adaptadores/salida/sistema/sistema_del_equipo_io.dart';
import 'package:fertelotrae/nucleo/seguridad/creador_de_credenciales.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/registro_de_hechos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/hecho_asentado.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/buscar_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_saldo_del_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_abono.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/caja/ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/dominio/caja/lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/dominio/documento/tasa_de_conversion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/suma_de_pagos.dart';
import 'package:fertelotrae/nucleo/dominio/caja/cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/resumen_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_conversion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_cierre_de_caja.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_ingresos_por_forma.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_lo_mas_vendido.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_totales_de_periodo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_cotizaciones.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_facturas.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/compartir_documento.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_cotizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/compartidor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/emisor_comprobante.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/anular_factura.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_de_correcciones_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/corregir_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fertelotrae/nucleo/dominio/caja/total_del_periodo.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/entrada/aplicacion_fer_te_lo_trae.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_inicio.dart';
import 'package:fertelotrae/adaptadores/entrada/modulos_de_inicio.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autorizacion.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:fertelotrae/adaptadores/entrada/dependencias.dart';
import 'package:fertelotrae/adaptadores/entrada/flujo_de_instalacion.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_ingreso.dart';
import 'package:fertelotrae/composicion/arranque.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/convertir_cotizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/iniciar_sesion.dart';
import 'package:fertelotrae/adaptadores/entrada/formulario_de_cliente.dart';
import 'package:fertelotrae/composicion/componer.dart' show equiposPosiblesEn;
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_cambiar_contrasena.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_primera_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario_inicial.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_sincronizacion.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_recuperacion.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_usuarios.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/preparar_recuperacion.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_cotizaciones.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_cierre_de_caja.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_deudores.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_reporte_de_cotizaciones.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_facturas.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_emision.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_clientes.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_compras.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_historial_de_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/historial_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/compras_de_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/editar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_dispositivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_articulos_escritos.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_padron.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/articulos_escritos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/trabajo_aparte.dart';
import 'package:fertelotrae/nucleo/dominio/linea/articulo_escrito.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_dispositivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/resultado_de_codigo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/dispositivo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/exportar_ventas.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/hoja_de_ventas.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/registro_de_ventas.dart';
import 'package:fertelotrae/nucleo/dominio/caja/venta_exportada.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/equipo_de_prueba.dart';

import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/padron_de_clientes.dart';
import 'deshacer.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/guardar_documento.dart';

const String _contrasena = 'la de Rafael';

class _MotorDirecto implements MotorTransaccional {
  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) =>
      trabajo('sin base');
}

class _DispositivosEnMemoria implements RepositorioDispositivo {
  _DispositivosEnMemoria(this._actual);

  Dispositivo? _actual;

  /// Con esto puesto, la lectura queda esperando.
  Completer<void>? espera;

  @override
  Future<Dispositivo?> registrado() async {
    await espera?.future;
    return _actual;
  }

  @override
  Future<void> registrar(Dispositivo dispositivo, UnidadDeTrabajo uow) async {
    _actual = dispositivo;
  }
}

class _AlMomento implements TrabajoAparte {
  @override
  Future<T> hacer<T>(T Function() trabajo) async => trabajo();
}

/// Sale de las facturas guardadas, para que se note si la pantalla no quedó conectada.
class _ArticulosEnMemoria implements ArticulosEscritos {
  @override
  Future<List<ArticuloEscrito>> vendidos() async => <ArticuloEscrito>[
        for (final Factura f in _documentos.guardadas.whereType<Factura>())
          for (final LineaDocumento l in f.lineas)
            if (l.tipoPersistido != 'ENVIO')
              ArticuloEscrito(
                clase: ClaseDeArticulo.desdeClave(l.tipoPersistido),
                descripcion: l.descripcion,
                precioUnitario: l.precioUnitario,
                vendidoEn: f.fechaHora,
                documentoId: f.id,
                orden: l.orden,
              ),
      ];
}

class _ClientesEnMemoria implements RepositorioClientes, PadronDeClientes {
  final Map<String, Cliente> _porId = <String, Cliente>{};

  @override
  Future<void> guardar(Cliente cliente, UnidadDeTrabajo uow) async {
    _porId[cliente.id] = cliente;
  }

  @override
  Future<void> actualizarDatos(Cliente cliente,
          {required Cliente leido, required UnidadDeTrabajo uow}) async {
    _porId[cliente.id] = cliente;
  }

  @override

  Future<List<Cliente>> buscar(String texto) =>

      throw UnimplementedError('este doble no busca clientes');

  @override
  Future<Cliente?> porId(String id) async => _porId[id];

  @override
  Future<List<Cliente>> todos() async => _porId.values.toList();
}

class _ComprasEnMemoria implements HistorialDeCliente {
  @override
  Future<List<CompraDeCliente>> de(String clienteId) async => <CompraDeCliente>[
        for (final Factura f in _documentos.guardadas.whereType<Factura>())
          if (f.clienteId == clienteId)
            CompraDeCliente(
              factura: ResumenDeFactura(
                id: f.id,
                numero: f.numero,
                fechaHora: f.fechaHora,
                diaContable: f.diaContable,
                cliente: null,
                estado: f.estado,
                total: f.total,
              ),
              debe: Colones.cero,
            ),
      ];
}

class _SecuenciasEnMemoria implements SecuenciaDeDocumentos {
  BloqueDeNumeracion? iniciadas;

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {
    iniciadas = bloque;
  }

  @override
  Future<EstadoDeTramo> estado(SerieDeNumeracion serie, {UnidadDeTrabajo? uow}) async => const Holgado(100);

  int entregados = 0;

  /// Entrega números del tramo de la computadora (8000-9999), como en la instalación que este
  /// archivo simula.
  @override
  Future<ResultadoDeNumeracion> siguiente(
    SerieDeNumeracion serie,
    UnidadDeTrabajo uow,
  ) async =>
      NumeroAsignado(
        numero: NumeroDeDocumento(serie: serie, valor: 8000 + entregados++),
        estado: const Holgado(100),
      );

  @override
  Future<void> adelantarHasta(SerieDeNumeracion serie, int numero, UnidadDeTrabajo uow) async {}
}

/// Los documentos emitidos, en memoria.
class _DocumentosEnMemoria implements RepositorioDocumentos {
  /// Este doble SI desglosa, y la razon es que este archivo conduce la pantalla de verdad.
  @override
  Future<IngresosPorForma> ingresosPorFormaDe(Periodo periodo) async {
    final Iterable<Factura> enRango = guardadas.whereType<Factura>().where(
          (Factura f) =>
              f.diaContable.texto.compareTo(periodo.desde.texto) >= 0 &&
              f.diaContable.texto.compareTo(periodo.hasta.texto) <= 0,
        );

    return IngresosPorForma(
      periodo: periodo,
      montos: <FormaDePago, Colones>{
        FormaDePago.efectivo: enRango.fold(
          Colones.cero,
          (Colones suma, Factura f) => suma + f.total,
        ),
      },
    );
  }

  /// El reporte de lo más vendido, con comportamiento real por el mismo motivo que el de arriba.
  @override
  Future<LoMasVendido> loMasVendidoDe(Periodo periodo) async {
    final Iterable<Factura> enRango = guardadas.whereType<Factura>().where(
          (Factura f) =>
              f.diaContable.texto.compareTo(periodo.desde.texto) >= 0 &&
              f.diaContable.texto.compareTo(periodo.hasta.texto) <= 0,
        );

    return LoMasVendido.de(
      periodo,
      <ArticuloVendido>[
        for (final Factura f in enRango)
          for (final LineaDocumento l in f.lineas)
            if (l.tipoPersistido != 'ENVIO')
              ArticuloVendido(
                descripcion: l.descripcion,
                tipo: TipoDeArticulo.desdeClave(l.tipoPersistido),
                cantidad: l.cantidad,
              ),
      ],
    );
  }

  @override
  Future<TotalDelPeriodo> totalDe(Periodo periodo) =>
      throw UnimplementedError('este doble no calcula el total de un periodo');

  @override
  Future<List<TotalDelPeriodo>> serieMensualDe(int anio) =>
      throw UnimplementedError('este doble no calcula la serie mensual');

  /// Este doble SÍ calcula el cierre, por lo mismo que sí lista y sí cuenta.
  @override
  Future<CierreCaja> cierreDe(DiaContable dia) async {
    final List<Factura> delDia = guardadas
        .whereType<Factura>()
        .where((Factura f) => f.diaContable.texto == dia.texto)
        .toList();

    return CierreCaja(
      dia: dia,
      facturas: delDia.length,
      vendido: delDia.fold<Colones>(Colones.cero, (Colones s, Factura f) => s + f.total),
      recibido:
          delDia.fold<Colones>(Colones.cero, (Colones s, Factura f) => s + f.pagos.montoPagado),
    );
  }

  @override
  Future<void> marcarPagada(String facturaId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca facturas como pagadas');

  @override
  Future<void> anular(Anulacion anulacion, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula facturas');
  @override
  Future<List<ResumenDeFactura>> facturasDe(Periodo periodo) async => <ResumenDeFactura>[
        for (final Factura f in guardadas.whereType<Factura>())
          ResumenDeFactura(
            id: f.id,
            numero: f.numero,
            fechaHora: f.fechaHora,
            diaContable: f.diaContable,
            cliente: null,
            estado: f.estado,
            total: f.total,
          ),
      ];

  final List<Documento> guardadas = <Documento>[];

  @override
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow) async =>
      guardadas.add(documento);

  /// Este doble sí lista, y los otros no.
  @override
  Future<List<ResumenDeCotizacion>> cotizacionesDe(Periodo periodo) async {
    final (int desde, int hastaExclusivo) =
        MarcaDeTiempo.rangoLocalDe(periodo.desde, periodo.hasta);

    return guardadas.whereType<Cotizacion>().where((Cotizacion c) {
      final int instante = MarcaDeTiempo.aEnteroObligatorio(c.fechaHora);
      return instante >= desde && instante < hastaExclusivo;
    }).map(
      (Cotizacion c) => ResumenDeCotizacion(
        id: c.id,
        numero: c.numero,
        fechaHora: c.fechaHora,
        cliente: null,
        venceEl: c.venceEl,
        total: c.total,
      ),
    ).toList();
  }

  @override
  Future<Cotizacion?> cotizacionPorId(String id) async =>
      guardadas.whereType<Cotizacion>().where((Cotizacion c) => c.id == id).firstOrNull;

  @override
  Future<Factura?> porId(String id) async =>
      guardadas.whereType<Factura>().where((Factura f) => f.id == id).firstOrNull;

  @override
  Future<List<Factura>> facturasDeCotizacion(String cotizacionId) =>
      throw UnimplementedError('este doble no busca la factura de una cotizacion');

  /// Este doble sí cuenta, por lo mismo que sí lista.
  @override
  Future<TasaDeConversion> conversionDe(Periodo periodo) async {
    final (int desde, int hastaExclusivo) =
        MarcaDeTiempo.rangoLocalDe(periodo.desde, periodo.hasta);

    final List<Cotizacion> delPeriodo =
        guardadas.whereType<Cotizacion>().where((Cotizacion c) {
      final int instante = MarcaDeTiempo.aEnteroObligatorio(c.fechaHora);
      return instante >= desde && instante < hastaExclusivo;
    }).toList();

    return TasaDeConversion(
      entregadas: delPeriodo.length,
      convertidas: delPeriodo.where((Cotizacion c) => c.fueConvertida).length,
    );
  }

  @override
  Future<void> marcarConvertida(String cotizacionId, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no marca cotizaciones convertidas');
}

/// Un PDF de mentira.
class _ExportacionEnMemoria implements RegistroDeVentas, HojaDeVentas, GuardadorDeArchivo {
  final List<String> nombres = <String>[];

  @override
  Future<List<VentaExportada>> del(Periodo periodo) async => const <VentaExportada>[];

  @override
  Future<Uint8List> armar(List<VentaExportada> ventas) async => Uint8List(3);

  @override
  Future<ResultadoDeGuardado> guardar(Uint8List bytes, String nombre) async {
    nombres.add(nombre);
    return ResultadoDeGuardado.guardado;
  }
}

final _ExportacionEnMemoria _exportacion = _ExportacionEnMemoria();

class _PdfDeMentira implements GeneradorPDF {
  @override
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) async =>
      Uint8List.fromList(<int>[37, 80, 68, 70]);
}

class _EmisorDeMentira implements EmisorComprobante {
  @override
  Future<void> darPorEmitida(Factura factura) async {}
}

class _CompartidorDeMentira implements CompartidorDeArchivo {
  final List<String> compartidos = <String>[];

  @override
  Future<bool> compartirPdf(Uint8List bytes, String nombre) async {
    compartidos.add(nombre);
    return true;
  }
}

class _CodigosDeClienteEnMemoria implements SecuenciaDeClientes {
  BloqueDeNumeracion? iniciadas;
  int _ultimo = 0;

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {
    iniciadas = bloque;
    _ultimo = bloque.desde - 1;
  }

  @override
  Future<ResultadoDeCodigo> siguiente(UnidadDeTrabajo uow) async =>
      CodigoAsignado(CodigoCliente(++_ultimo));
}

late _DispositivosEnMemoria _dispositivos;
late _SecuenciasEnMemoria _secuencias;
late _DocumentosEnMemoria _documentos;
late _CompartidorDeMentira _compartidor;
late _CodigosDeClienteEnMemoria _codigosDeCliente;
late _ClientesEnMemoria _clientes;

/// Las cuentas por cobrar, compartidas entre el caso de uso de emisión y el de la consulta del
/// saldo.
late _CuentasEnMemoria _cuentas;

List<int> _salFija(int bytes) => List<int>.filled(bytes, 5);

/// Cuántas veces se armó lo de sincronizar, que es cuando empieza a existir la red.
int _vecesQueSeArmo = 0;

/// Los usuarios, con la base que puede dejar de contestar.
class _UsuariosDelIngreso extends RepositorioUsuariosEnMemoria {
  _UsuariosDelIngreso(super.iniciales);

  bool sinBase = false;

  @override
  Future<Usuario?> porNombre(String nombre) {
    if (sinBase) {
      throw StateError('database is locked');
    }
    return super.porNombre(nombre);
  }
}

late _UsuariosDelIngreso _usuarios;
late EstadoFijo _estado;
late AbridorFijo _abridor;
late RestauradorFalso _restaurador;
late CierreFalso _cierre;
late Bitacora _asientos;

Future<Dependencias> _dependencias({
  bool conUsuarios = true,
  bool conDispositivo = true,
  bool equipoVacio = true,
  List<EquipoDelNegocio> equiposPosibles = EquipoDelNegocio.values,
  Database? registro,
}) async {
  const List<int> sal = <int>[7, 7, 7, 7];
  final List<int> hash = await DerivadorFalso().derivar(
      contrasena: _contrasena, sal: sal, parametros: PoliticaContrasena.vigentes);

  final _UsuariosDelIngreso repositorio = _UsuariosDelIngreso(<Usuario>[
    if (conUsuarios)
      Usuario(
        id: 'id-rafael',
        nombre: 'rafael',
        rol: Rol.propietario,
        credencial:
            Credencial(parametros: PoliticaContrasena.vigentes, sal: sal, hash: hash),
      ),
  ]);

  final Bitacora bitacora =
      registro == null ? BitacoraEnMemoria() : BitacoraSqlite(registro);
  _asientos = bitacora;

  final GeneradorEnSecuencia idsDeAsientos = GeneradorEnSecuencia();
  _dispositivos = _DispositivosEnMemoria(
    conDispositivo
        ? Dispositivo.recienInstalado(
            id: 'uuid-equipo', equipo: EquipoDelNegocio.computadora)
        : null,
  );
  _secuencias = _SecuenciasEnMemoria();
  _documentos = _DocumentosEnMemoria();
  _compartidor = _CompartidorDeMentira();
  _codigosDeCliente = _CodigosDeClienteEnMemoria();
  _clientes = _ClientesEnMemoria();
  _cuentas = _CuentasEnMemoria();
  final RelojFijo reloj = RelojFijo(DateTime.utc(2026, 8, 21, 20));
  final Autenticacion autenticacion = Autenticacion(DerivadorFalso());
  final RepositorioModoSoporteEnMemoria soporte = RepositorioModoSoporteEnMemoria();
  final GuardiaDeSoporte guardia = GuardiaDeSoporte(
    repositorio: soporte,
    bitacora: bitacora,
    ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
    reloj: reloj,
    identificadores: GeneradorEnSecuencia(),
  );

  _usuarios = repositorio;
  final RepositorioIngresoEnMemoria ingreso = RepositorioIngresoEnMemoria();
  final SegundoFactorFalso factorDeIngreso = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
  final ComprobarContrasena comprobar = ComprobarContrasena(
    usuarios: repositorio,
    bitacora: bitacora,
    reloj: reloj,
    identificadores: idsDeAsientos,
    autenticacion: autenticacion,
    derivador: DerivadorFalso(),
    generarSal: _salFija,
  );

  final EquipoDePrueba equipo = EquipoDePrueba(
    usuarios: repositorio,
    recuperaciones: RepositorioRecuperacionEnMemoria(),
    bitacora: bitacora,
    motor: _MotorDirecto(),
    derivador: DerivadorFalso(),
  );

  _estado = EstadoFijo();
  _abridor = AbridorFijo();
  _restaurador = RestauradorFalso();
  _cierre = CierreFalso(<String>[]);
  final RestaurarRespaldo restaurarRespaldo = RestaurarRespaldo(
    abridor: _abridor,
    cierre: _cierre,
    restaurador: _restaurador,
    usuarios: repositorio,
    reloj: reloj,
    identificadores: idsDeAsientos,
  );

  return Dependencias(
    reloj: reloj,
    sacarRespaldo: SacarRespaldo(
      usuarios: repositorio,
      autenticacion: autenticacion,
      lector: LectorFijo(<String>[]),
      cierre: _cierre,
      restaurador: _restaurador,
      guardador: GuardadorFalso(<String>[]),
      bitacora: bitacora,
      reloj: reloj,
      identificadores: idsDeAsientos,
    ),
    restaurarRespaldo: restaurarRespaldo,
    consultarEstadoDeRespaldos: ConsultarEstadoDeRespaldos(_estado),
    marcarEquipoNuevo: MarcarEquipoNuevo(
        bitacora: bitacora, reloj: reloj, identificadores: idsDeAsientos),
    ajustarNumeracion: AjustarNumeracion(
      dispositivos: _dispositivos,
      secuencias: _secuencias,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      bitacora: bitacora,
      reloj: reloj,
      identificadores: idsDeAsientos,
    ),
    equipoVacio: equipoVacio,
    bloquearCapturas: (bool _) async {},
    mantenerPantallaEncendida: (bool _) async {},
    armarSincronizacion: () {
      _vecesQueSeArmo++;
      throw StateError('estas pruebas no sincronizan');
    },
    prepararRecuperacion: equipo.preparar,
    crearPropietario: equipo.crearPropietario,
    revisarUsuarioInicial: equipo.revisarInicial,
    estrenarColaboradora: equipo.estrenar,
    cambiarMiContrasena: equipo.cambiarLaMia,
    equiposPosibles: equiposPosibles,
    crearColaboradora: equipo.crearColaboradora,
    cambiarContrasenaDeColaboradora: equipo.cambiarContrasena,
    renovarRecuperacion: equipo.renovar,
    verificarRecuperacion: equipo.verificar,
    recuperarAcceso: equipo.recuperar,
    nombreDeLaColaboradora: () async =>
        (await repositorio.porId(PersonaDelNegocio.colaboradora.id))?.nombre,
    buscarClientes: BuscarClientes(_clientes),
    consultarPadron: ConsultarPadron(_clientes),
    consultarHistorialDeCliente: ConsultarHistorialDeCliente(
      historial: _ComprasEnMemoria(),
      padron: _clientes,
    ),
    consultarArticulos: ConsultarArticulosEscritos(_ArticulosEnMemoria(), _AlMomento()),
    consultarSaldo: ConsultarSaldoDelCliente(_cuentas),
    cuentas: _cuentas,
    consultarCuentasPorCobrar: ConsultarCuentasPorCobrar(_cuentas),
    consultarCierreDeCaja: ConsultarCierreDeCaja(_documentos),
    consultarTotalesDePeriodo: ConsultarTotalesDePeriodo(_documentos),
    consultarIngresosPorForma: ConsultarIngresosPorForma(_documentos),
    consultarLoMasVendido: ConsultarLoMasVendido(_documentos),
    exportarVentas: ExportarVentas(
      registro: _exportacion,
      hoja: _exportacion,
      guardador: _exportacion,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    ),
    registrarAbono: RegistrarAbono(
      cuentas: _cuentas,
      documentos: _documentos,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      reloj: reloj,
    ),
    corregirFactura: CorregirFactura(
      documentos: _documentos,
      cuentas: _cuentas,
      correcciones: const RepositorioDeCorreccionesSqlite(),
      clientes: _clientes,
      bitacora: bitacora,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    ),
    anularFactura: AnularFactura(
      documentos: _documentos,
      cuentas: _cuentas,
      bitacora: bitacora,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    ),
    convertirCotizacion: ConvertirCotizacion(
      documentos: _documentos,
      clientes: _clientes,
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    ),
    consultarConversion: ConsultarConversion(repositorio: _documentos),
    iniciarSesion: IniciarSesion(
      repositorioUsuarios: repositorio,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: idsDeAsientos,
      comprobar: comprobar,
      ingreso: ingreso,
      derivador: DerivadorFalso(),
      generarSal: _salFija,
    ),
    estadoDeIngreso: EstadoDeIngreso(
      ingreso: ingreso,
      usuarios: repositorio,
      segundoFactor: factorDeIngreso,
    ),
    entrarConElEquipo: EntrarConElEquipo(
      ingreso: ingreso,
      usuarios: repositorio,
      segundoFactor: factorDeIngreso,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: idsDeAsientos,
    ),
    activarIngresoConElEquipo: ActivarIngresoConElEquipo(
      ingreso: ingreso,
      usuarios: repositorio,
      comprobar: comprobar,
      segundoFactor: factorDeIngreso,
      bitacora: bitacora,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      reloj: reloj,
      identificadores: idsDeAsientos,
    ),
    apagarIngresoConElEquipo: ApagarIngresoConElEquipo(
      ingreso: ingreso,
      bitacora: bitacora,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      reloj: reloj,
      identificadores: idsDeAsientos,
    ),
    controlDeAcceso: ControlDeAcceso(
      repositorioUsuarios: repositorio,
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: bitacora,
      reloj: reloj,
      identificadores: idsDeAsientos,
      autenticacion: autenticacion,
    ),
    registrarDispositivo: RegistrarDispositivo(
      repositorio: _dispositivos,
      secuencias: _secuencias,
      secuenciaDeClientes: _codigosDeCliente,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      bitacora: bitacora,
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    ),

    registrarCliente: RegistrarCliente(
      repositorio: _clientes,
      secuencia: _codigosDeCliente,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    ),
    editarCliente: EditarCliente(
      repositorio: _clientes,
      bitacora: bitacora,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    ),
    emitirFactura: EmitirFactura(
      documentos: _documentos,
      cuentas: _cuentas,
      secuencias: _secuencias,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      pdf: _PdfDeMentira(),
      clientes: _clientes,
      emisor: _EmisorDeMentira(),
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    ),
    emitirCotizacion: EmitirCotizacion(
      documentos: _documentos,
      secuencias: _secuencias,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      pdf: _PdfDeMentira(),
      clientes: _clientes,
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    ),
    compartirDocumento: CompartirDocumento(_compartidor),
    guardarDocumento: GuardarDocumento(GuardadorFalso(<String>[])),
    consultarFacturas: ConsultarFacturas(
      repositorio: _documentos,
      pdf: _PdfDeMentira(),
      clientes: _clientes,
      cuentas: _cuentas,
      reloj: reloj,
      compartidor: _compartidor,
      guardador: GuardadorFalso(<String>[]),
    ),
    consultarCotizaciones: ConsultarCotizaciones(
      repositorio: _documentos,
      pdf: _PdfDeMentira(),
      clientes: _clientes,
      compartidor: _compartidor,
      guardador: GuardadorFalso(<String>[]),
    ),
    consultarBitacora: consultarLaBitacora(
      registro == null ? _SinHechos() : RegistroDeHechosSqlite(registro),
    ),
    activarSoporte: ActivarSoporte(
      guardia: guardia,
      repositorio: soporte,
      credenciales: CreadorDeCredenciales(
        derivador: DerivadorFalso(),
        generarSal: (int bytes) => List<int>.filled(bytes, 3),
      ),
      generarAzar: (int bytes) => List<int>.filled(bytes, 3),
      bitacora: bitacora,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    ),
    apagarSoporte: ApagarSoporte(
      guardia: guardia,
      repositorio: soporte,
      bitacora: bitacora,
      ejecutor: EjecutorDeTransacciones(_MotorDirecto()),
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    ),
    entrarComoSoporte: EntrarComoSoporte(guardia: guardia, autenticacion: autenticacion),
    estadoDeSoporte: EstadoDeSoporte(guardia),
    consultarDiagnostico: ConsultarDiagnostico(
      guardia: guardia,
      base: _SinEstado(),
      sistema: const SistemaDelEquipoIo(),
      copias: CopiasEnMemoria(),
      respaldos: _estado,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
    ),
    secuencias: _secuencias,
    identificadores: GeneradorEnSecuencia(),
    dispositivoRegistrado: _dispositivos.registrado,
    hayDispositivo: conDispositivo,
    hayUsuarios: conUsuarios,
  );
}

class _SinEstado implements EstadoDeLaBase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SinHechos implements RegistroDeHechos {
  @override
  Future<List<HechoAsentado>> entre(
    DiaContable desde,
    DiaContable hasta, {
    required bool soloCambios,
  }) async =>
      <HechoAsentado>[];

  @override
  Future<ValoresDelHecho?> valoresDe(String id) async => null;

  @override
  Future<Map<String, String>> nombresDePersonas(Set<String> ids) async => <String, String>{};

  @override
  Future<Map<String, String>> nombresDeClientes(Set<String> codigos) async => <String, String>{};
}

Future<void> _sumarColaboradora() async {
  final Usuario rafael = (await _usuarios.propietario())!;
  await EjecutorDeTransacciones(_MotorDirecto()).en(
    (UnidadDeTrabajo uow) => _usuarios.crear(
      Usuario(
        id: PersonaDelNegocio.colaboradora.id,
        nombre: 'gabriela',
        rol: Rol.colaboradora,
        credencial: rafael.credencial,
      ),
      uow,
    ),
  );
}

Future<void> _tocar(WidgetTester t, String texto) async {
  expect(find.text(texto), findsOneWidget);
  await t.ensureVisible(find.text(texto));
  await t.pumpAndSettle();
  await t.tap(find.text(texto));
  await t.pumpAndSettle();
}

Future<void> _ingresar(WidgetTester t, String nombre, String contrasena) async {
  await t.enterText(find.byType(TextField).first, nombre);
  await t.enterText(find.byType(TextField).last, contrasena);
  await _tocar(t, 'Entrar');
}

/// Las mismas dependencias, como las armaría el arranque siguiente de un equipo que ya tiene
/// usuario.
Future<Dependencias> _conUsuariosYa(Dependencias d, {bool hayUsuarios = true}) async =>
    Dependencias(
      reloj: d.reloj,
      sacarRespaldo: d.sacarRespaldo,
      restaurarRespaldo: d.restaurarRespaldo,
      consultarEstadoDeRespaldos: d.consultarEstadoDeRespaldos,
      marcarEquipoNuevo: d.marcarEquipoNuevo,
      ajustarNumeracion: d.ajustarNumeracion,
      equipoVacio: d.equipoVacio,
      bloquearCapturas: d.bloquearCapturas,
      mantenerPantallaEncendida: d.mantenerPantallaEncendida,
      armarSincronizacion: d.armarSincronizacion,
      iniciarSesion: d.iniciarSesion,
      estadoDeIngreso: d.estadoDeIngreso,
      entrarConElEquipo: d.entrarConElEquipo,
      activarIngresoConElEquipo: d.activarIngresoConElEquipo,
      apagarIngresoConElEquipo: d.apagarIngresoConElEquipo,
      controlDeAcceso: d.controlDeAcceso,
      prepararRecuperacion: d.prepararRecuperacion,
      crearPropietario: d.crearPropietario,
      revisarUsuarioInicial: d.revisarUsuarioInicial,
      estrenarColaboradora: d.estrenarColaboradora,
      cambiarMiContrasena: d.cambiarMiContrasena,
      equiposPosibles: d.equiposPosibles,
      crearColaboradora: d.crearColaboradora,
      cambiarContrasenaDeColaboradora: d.cambiarContrasenaDeColaboradora,
      renovarRecuperacion: d.renovarRecuperacion,
      verificarRecuperacion: d.verificarRecuperacion,
      recuperarAcceso: d.recuperarAcceso,
      nombreDeLaColaboradora: d.nombreDeLaColaboradora,
      registrarDispositivo: d.registrarDispositivo,
      registrarCliente: d.registrarCliente,
      editarCliente: d.editarCliente,
      emitirFactura: d.emitirFactura,
      emitirCotizacion: d.emitirCotizacion,
      compartirDocumento: d.compartirDocumento,
      guardarDocumento: d.guardarDocumento,
      buscarClientes: d.buscarClientes,
      consultarPadron: d.consultarPadron,
      consultarHistorialDeCliente: d.consultarHistorialDeCliente,
      consultarArticulos: d.consultarArticulos,
      consultarSaldo: d.consultarSaldo,
      registrarAbono: d.registrarAbono,
      anularFactura: d.anularFactura,
      corregirFactura: d.corregirFactura,
      consultarCuentasPorCobrar: d.consultarCuentasPorCobrar,
      consultarCierreDeCaja: d.consultarCierreDeCaja,
      consultarTotalesDePeriodo: d.consultarTotalesDePeriodo,
      consultarIngresosPorForma: d.consultarIngresosPorForma,
      consultarLoMasVendido: d.consultarLoMasVendido,
      exportarVentas: d.exportarVentas,
      cuentas: d.cuentas,
      consultarFacturas: d.consultarFacturas,
      consultarCotizaciones: d.consultarCotizaciones,
      consultarBitacora: d.consultarBitacora,
      activarSoporte: d.activarSoporte,
      apagarSoporte: d.apagarSoporte,
      entrarComoSoporte: d.entrarComoSoporte,
      estadoDeSoporte: d.estadoDeSoporte,
      consultarDiagnostico: d.consultarDiagnostico,
      convertirCotizacion: d.convertirCotizacion,
      consultarConversion: d.consultarConversion,
      secuencias: d.secuencias,
      identificadores: d.identificadores,
      dispositivoRegistrado: d.dispositivoRegistrado,
      hayDispositivo: d.hayDispositivo,
      hayUsuarios: hayUsuarios,
    );

void main() {
  testWidgets('la aplicación levanta y usa Noto Sans en el tema', (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    expect(find.text('Fer Te Lo Trae'), findsOneWidget);

    final MaterialApp app = t.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme?.textTheme.bodyMedium?.fontFamily, 'Noto Sans');
  });

  testWidgets('con la contraseña correcta se llega al inicio',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    await t.enterText(find.byType(TextField).first, 'rafael');
    await t.enterText(find.byType(TextField).last, _contrasena);
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();

    expect(find.byType(PantallaDeInicio), findsOneWidget);
    expect(find.text('Hola, Rafael'), findsOneWidget);
    expect(find.text('21/08/2026'), findsOneWidget);
  });

  testWidgets('tras cinco fallos, el ingreso dice cuánto hay que esperar',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    for (int i = 0; i < 6; i++) {
      await _ingresar(t, 'rafael', 'no es esa clave');
    }

    expect(find.text('Demasiados intentos. Espere 30 segundos'), findsOneWidget);
    expect(find.byType(PantallaDeInicio), findsNothing);
  });

  testWidgets('desde el inicio se llega a los clientes, al alta y a la edición',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    await t.enterText(find.byType(TextField).first, 'rafael');
    await t.enterText(find.byType(TextField).last, _contrasena);
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();

    await t.tap(find.text('Clientes'));
    await t.pumpAndSettle();
    expect(find.byType(PantallaDeClientes), findsOneWidget);
    await t.tap(find.text('Registrar cliente'));
    await t.pumpAndSettle();

    expect(find.byType(FormularioDeCliente), findsOneWidget);
    expect(find.text('Nuevo cliente'), findsOneWidget);

    await t.enterText(find.widgetWithText(TextField, 'Nombre'), 'Ana Mora');
    await t.tap(find.widgetWithText(FilledButton, 'Registrar cliente'));
    await t.pumpAndSettle();

    await t.tap(find.text('Ana Mora'));
    await t.pumpAndSettle();

    expect(find.text('Editar cliente'), findsOneWidget);

    await t.tap(find.text('Ver lo que compró'));
    await t.pumpAndSettle();

    expect(find.byType(PantallaDeCompras), findsOneWidget);
    expect(find.text('Todavía no registra compras.'), findsOneWidget);
  });

  testWidgets('desde el inicio se llega al listado de facturas',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    await t.enterText(find.byType(TextField).first, 'rafael');
    await t.enterText(find.byType(TextField).last, _contrasena);
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();

    await t.tap(find.text('Ver facturas'));
    await t.pumpAndSettle();

    expect(find.byType(PantallaDeFacturas), findsOneWidget);

    expect(find.text('Facturas'), findsOneWidget);
  });

  testWidgets('desde el inicio se emite una factura de punta a punta',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    await t.enterText(find.byType(TextField).first, 'rafael');
    await t.enterText(find.byType(TextField).last, _contrasena);
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();

    await t.tap(find.text('Facturar'));
    await t.pumpAndSettle();

    expect(find.byType(PantallaDeEmision), findsOneWidget);

    await t.enterText(find.widgetWithText(TextField, 'Qué se vendió'), 'Tenis');
    await t.enterText(find.widgetWithText(TextField, 'Precio unitario'), '30000');
    await t.tap(find.text('Agregar a la factura'));
    await t.pumpAndSettle();

    await t.tap(find.text('Sí, un porcentaje'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('valor-descuento')), '10');
    await t.tap(find.byKey(const Key('confirmar-descuento')));
    await t.pumpAndSettle();

    await t.tap(find.text('Revisar y emitir'));
    await t.pumpAndSettle();

    await t.tap(find.text('Sí, se entrega a domicilio'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('monto-envio')), '3000');
    await t.tap(find.byKey(const Key('confirmar-envio')));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('confirmar-descuento')));
    await t.pumpAndSettle();

    await t.tap(find.text('Sí, un porcentaje'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('valor-descuento')), '10');
    await t.tap(find.byKey(const Key('confirmar-descuento')));
    await t.pumpAndSettle();

    await t.tap(find.text('Continuar al cobro'));
    await t.pumpAndSettle();

    await t.ensureVisible(find.byKey(const Key('monto-pago')));
    await t.enterText(find.byKey(const Key('monto-pago')), '17000');
    await t.enterText(find.byKey(const Key('efectivo-entregado')), '20000');
    await t.ensureVisible(find.byKey(const Key('agregar-pago')));
    await t.tap(find.byKey(const Key('agregar-pago')));
    await t.pumpAndSettle();

    await t.ensureVisible(find.text('SINPE Móvil'));
    await t.tap(find.text('SINPE Móvil'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('monto-pago')), '10000');
    await t.ensureVisible(find.byKey(const Key('agregar-pago')));
    await t.tap(find.byKey(const Key('agregar-pago')));
    await t.pumpAndSettle();

    await t.ensureVisible(find.text('Emitir factura'));
    await t.tap(find.text('Emitir factura'));
    await t.pumpAndSettle();

    expect(_documentos.guardadas, hasLength(1));
    expect(_documentos.guardadas.single.numero.presentado, 'F-8000');

    expect(_documentos.guardadas.single.lineas.first.montoDescuento.monto, 3000);
    expect(_documentos.guardadas.single.subtotal.monto, 30000);
    expect(_documentos.guardadas.single.montoDescuentoTotal.monto, 3000);
    expect(_documentos.guardadas.single.total.monto, 27000);

    final Factura emitida = _documentos.guardadas.single as Factura;
    expect(emitida.pagos, hasLength(2));
    expect(emitida.vuelto.monto, 3000);
    expect(emitida.estado, EstadoDeFactura.pagada);

    expect(_documentos.guardadas.single.lineas, hasLength(2));
    expect(_documentos.guardadas.single.lineas.last.lineaImpresa(), 'Envío a domicilio');
    expect(_documentos.guardadas.single.lineas.last.subtotal.monto, 3000);
  });

  testWidgets('desde el inicio se llega a corregir una factura',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
    _documentos.guardadas.add(Factura(
      id: 'f-1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 1),
      fechaHora: DateTime.utc(2026, 8, 21, 18),
      diaContable: DiaContable.deTexto('2026-08-21'),
      clienteId: null,
      usuarioId: 'id-rafael',
      dispositivoId: 'uuid-equipo',
      lineas: <LineaDocumento>[
        LineaProducto(
          id: 'l-1',
          orden: 1,
          descripcion: 'Tenis',
          cantidad: 1,
          precioUnitario: Colones.de(20000),
          descuento: const SinDescuento(),
        ),
      ],
      descuentoTotal: const SinDescuento(),
      estado: EstadoDeFactura.pagada,
      pagos: <Pago>[
        PagoEfectivo(
          id: 'p-1',
          monto: Colones.de(20000),
          fechaHora: DateTime.utc(2026, 8, 21, 18),
          efectivoEntregado: Colones.de(20000),
        ),
      ],
    ));

    await _ingresar(t, 'rafael', _contrasena);
    await _tocar(t, 'Ver facturas');
    await t.tap(find.byKey(const Key('factura-f-1')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('corregir-factura')));
    await t.tap(find.byKey(const Key('corregir-factura')));
    await t.pumpAndSettle();

    expect(find.byType(PantallaDeEmision), findsOneWidget);
    expect(find.text('Corregir la factura F-0001'), findsOneWidget);
  });

  testWidgets('desde los datos de un cliente se llega a corregir lo que compró',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
    await EjecutorDeTransacciones(_MotorDirecto()).en(
      (UnidadDeTrabajo uow) => _clientes.guardar(
        Cliente(
          id: 'c-1',
          codigo: const CodigoCliente(1),
          nombre: 'Ana Mora',
          creadoEn: DateTime.utc(2026, 8, 20),
        ),
        uow,
      ),
    );
    _documentos.guardadas.add(Factura(
      id: 'f-1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 1),
      fechaHora: DateTime.utc(2026, 8, 21, 18),
      diaContable: DiaContable.deTexto('2026-08-21'),
      clienteId: 'c-1',
      usuarioId: 'id-rafael',
      dispositivoId: 'uuid-equipo',
      lineas: <LineaDocumento>[
        LineaProducto(
          id: 'l-1',
          orden: 1,
          descripcion: 'Tenis',
          cantidad: 1,
          precioUnitario: Colones.de(20000),
          descuento: const SinDescuento(),
        ),
      ],
      descuentoTotal: const SinDescuento(),
      estado: EstadoDeFactura.pagada,
      pagos: <Pago>[
        PagoEfectivo(
          id: 'p-1',
          monto: Colones.de(20000),
          fechaHora: DateTime.utc(2026, 8, 21, 18),
          efectivoEntregado: Colones.de(20000),
        ),
      ],
    ));

    await _ingresar(t, 'rafael', _contrasena);
    await _tocar(t, 'Clientes');
    await _tocar(t, 'Ana Mora');
    await _tocar(t, 'Ver lo que compró');
    await t.tap(find.byKey(const Key('factura-f-1')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('corregir-factura')));
    await t.tap(find.byKey(const Key('corregir-factura')));
    await t.pumpAndSettle();

    expect(find.byType(PantallaDeEmision), findsOneWidget);
    expect(find.text('Corregir la factura F-0001'), findsOneWidget);

    await t.enterText(find.widgetWithText(TextField, 'Qué se vendió'), 'ten');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('sugerencia-0')), findsOneWidget);
  });

  testWidgets('desde el inicio se entrega una cotización de punta a punta',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    await t.enterText(find.byType(TextField).first, 'rafael');
    await t.enterText(find.byType(TextField).last, _contrasena);
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();

    await t.tap(find.text('Cotizar'));
    await t.pumpAndSettle();

    expect(find.byType(PantallaDeEmision), findsOneWidget);

    await t.enterText(find.widgetWithText(TextField, 'Qué se cotiza'), 'Tenis');
    await t.enterText(find.widgetWithText(TextField, 'Precio unitario'), '30000');
    await t.tap(find.text('Agregar a la cotización'));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('confirmar-descuento')));
    await t.pumpAndSettle();
    await t.tap(find.text('Revisar y emitir'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('confirmar-envio')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('confirmar-descuento')));
    await t.pumpAndSettle();

    await t.tap(find.text('Continuar al vencimiento'));
    await t.pumpAndSettle();

    await t.tap(find.text('Entregar la cotización'));
    await t.pumpAndSettle();

    expect(_documentos.guardadas, hasLength(1));

    final Cotizacion guardada = _documentos.guardadas.single as Cotizacion;

    expect(guardada.numero.presentado, 'C-8000');
    expect(guardada.estado, EstadoDeCotizacion.vigente);

    expect(guardada.venceEl.cuando, DateTime.utc(2026, 8, 24, 20));
    expect(guardada.estaVencidaA(DateTime.utc(2026, 8, 25)), isTrue);
  });

  testWidgets('desde el inicio se encuentra una cotización entregada',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    await t.enterText(find.byType(TextField).first, 'rafael');
    await t.enterText(find.byType(TextField).last, _contrasena);
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();

    await t.tap(find.text('Cotizar'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Qué se cotiza'), 'Tenis');
    await t.enterText(find.widgetWithText(TextField, 'Precio unitario'), '30000');
    await t.tap(find.text('Agregar a la cotización'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('confirmar-descuento')));
    await t.pumpAndSettle();
    await t.tap(find.text('Revisar y emitir'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('confirmar-envio')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('confirmar-descuento')));
    await t.pumpAndSettle();
    await t.tap(find.text('Continuar al vencimiento'));
    await t.pumpAndSettle();
    await t.tap(find.text('Entregar la cotización'));
    await t.pumpAndSettle();

    await t.tap(find.text('Terminar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ver cotizaciones'));
    await t.pumpAndSettle();

    expect(find.byType(PantallaDeCotizaciones), findsOneWidget);

    expect(find.text('C-8000'), findsOneWidget);
    expect(find.textContaining('Vale hasta el'), findsOneWidget);

    await t.tap(find.text('C-8000'));
    await t.pumpAndSettle();

    expect(find.textContaining('Tenis'), findsOneWidget);
  });

  testWidgets('desde el inicio se llega al reporte de conversión',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    await t.enterText(find.byType(TextField).first, 'rafael');
    await t.enterText(find.byType(TextField).last, _contrasena);
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();

    await _tocar(t, 'Cierre y reportes');
    await _tocar(t, 'Cuántas cotizaciones se concretan');

    expect(find.byType(PantallaDeReporteDeCotizaciones), findsOneWidget);

    expect(find.text('0 %'), findsOneWidget);
    expect(find.textContaining('No se entregó ninguna cotización'), findsOneWidget);
  });

  testWidgets('desde el inicio se llega a la lista de deudores',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    await t.enterText(find.byType(TextField).first, 'rafael');
    await t.enterText(find.byType(TextField).last, _contrasena);
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();

    await t.tap(find.text('Cuentas por cobrar'));
    await t.pumpAndSettle();

    expect(find.byType(PantallaDeDeudores), findsOneWidget);

    expect(find.textContaining('No hay cuentas pendientes'), findsOneWidget);
  });

  testWidgets('desde el inicio se llega al cierre de caja', (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    await t.enterText(find.byType(TextField).first, 'rafael');
    await t.enterText(find.byType(TextField).last, _contrasena);
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();

    await _tocar(t, 'Cierre y reportes');

    expect(find.byType(PantallaDeCierreDeCaja), findsOneWidget);

    expect(find.byKey(const Key('facturas')), findsOneWidget);
    expect(find.textContaining('No hubo ventas'), findsOneWidget);

    final int antes = _exportacion.nombres.length;
    await t.tap(find.byKey(const Key('exportar-ventas')));
    await t.pumpAndSettle();
    await t.tap(find.text('Seguir'));
    await t.pumpAndSettle();
    expect(_exportacion.nombres, hasLength(antes + 1));
  });

  testWidgets('desde el inicio se llega a quién hizo qué', (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
    await _ingresar(t, 'rafael', _contrasena);

    await _tocar(t, 'Bitácora');

    expect(find.byType(PantallaDeRegistro), findsOneWidget);
    expect(find.textContaining('No hubo cambios'), findsOneWidget);
  });

  testWidgets('el rechazo a ver lo que compró un cliente le queda al propietario en «Todo»',
      (WidgetTester t) async {
    sqfliteFfiInit();
    final Database base = await databaseFactoryFfiNoIsolate.openDatabase(
      inMemoryDatabasePath,
      options: Esquema.opciones,
    );
    addTearDown(base.close);
    await EjecutorDeTransacciones(MotorTransaccionalSqlite(base)).en(
      (UnidadDeTrabajo uow) => RepositorioDispositivoSqlite(base).registrar(
        Dispositivo.recienInstalado(
            id: 'uuid-equipo', equipo: EquipoDelNegocio.computadora),
        uow,
      ),
    );
    final Dependencias dependencias = await _dependencias(registro: base);
    await _sumarColaboradora();
    await EjecutorDeTransacciones(_MotorDirecto()).en(
      (UnidadDeTrabajo uow) => _clientes.guardar(
        Cliente(
          id: 'c-1',
          codigo: const CodigoCliente(1),
          nombre: 'Ana Mora',
          creadoEn: DateTime.utc(2026, 8, 20),
        ),
        uow,
      ),
    );

    await t.pumpWidget(AplicacionFerTeLoTrae(dependencias));
    await _ingresar(t, 'gabriela', _contrasena);
    await _tocar(t, 'Clientes');
    await _tocar(t, 'Ana Mora');
    await _tocar(t, 'Ver lo que compró');
    expect(find.textContaining('Su rol no permite'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(AplicacionFerTeLoTrae(dependencias));
    await _ingresar(t, 'rafael', _contrasena);
    await _tocar(t, 'Bitácora');
    await _tocar(t, 'Todo');

    final Finder renglon = find.ancestor(
      of: find.textContaining('no puede ver todo lo que compró un cliente'),
      matching: find.byType(ListTile),
    );
    expect(renglon, findsOneWidget);
    expect(
      find.descendant(of: renglon, matching: find.text('Computadora')),
      findsOneWidget,
    );
  });

  testWidgets('el inicio cabe en 320x568 con la letra al doble y todo se puede tocar',
      (WidgetTester t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final Dependencias dependencias = await _dependencias();
    _estado.pendiente = true;
    await t.pumpWidget(AplicacionFerTeLoTrae(dependencias));
    await _ingresar(t, 'rafael', _contrasena);
    expect(find.textContaining('Conviene sincronizar primero'), findsOneWidget);

    await _todoSeToca(t);
    expect(t.takeException(), isNull);
  });

  for (final String quien in <String>['rafael', 'gabriela']) {
    testWidgets('desde el inicio se llega a sincronizar entrando como $quien',
        (WidgetTester t) async {
      _vecesQueSeArmo = 0;
      final Dependencias dependencias = await _dependencias();
      await _sumarColaboradora();
      await t.pumpWidget(AplicacionFerTeLoTrae(dependencias));
      await _ingresar(t, quien, _contrasena);

      await _tocar(t, 'Sincronizar');

      expect(find.byType(PantallaDeSincronizacion), findsOneWidget);
      expect(find.text('Mostrar un código'), findsOneWidget);
      expect(_vecesQueSeArmo, 0);

      expect(
          t.widget<PantallaDeSincronizacion>(find.byType(PantallaDeSincronizacion))
              .mantenerEncendida,
          dependencias.mantenerPantallaEncendida);
    });
  }

  testWidgets('sin equipo registrado, emitir avisa en vez de abrir la pantalla',
      (WidgetTester t) async {
    await t.pumpWidget(
      AplicacionFerTeLoTrae(await _dependencias(conDispositivo: false)),
    );
    await t.pumpAndSettle();

    expect(find.text('Facturar'), findsNothing);
    expect(find.byType(PantallaDeEmision), findsNothing);
  });

  testWidgets('con la contraseña equivocada el mensaje no dice qué falló',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    await t.enterText(find.byType(TextField).first, 'rafael');
    await t.enterText(find.byType(TextField).last, 'otra cosa');
    await t.tap(find.text('Entrar'));
    await t.pumpAndSettle();

    expect(find.text('El usuario o la contraseña no son correctos'), findsOneWidget);
    expect(find.byType(PantallaDeInicio), findsNothing);
  });

  testWidgets('una instalación sin usuarios va al ingreso y dice con qué se entra',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias(conUsuarios: false)));

    expect(find.byType(PantallaDeIngreso), findsOneWidget);
    expect(find.textContaining('el usuario y la contraseña inicial del manual'), findsOneWidget);
    expect(find.text('Olvidé mi contraseña'), findsNothing, reason: 'todavía no hay ninguna');
  });

  testWidgets('con usuarios no se habla de la inicial ni de restaurar', (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    expect(find.textContaining('contraseña inicial'), findsNothing);
    expect(find.text('Tengo un respaldo'), findsNothing);
    expect(find.text('Olvidé mi contraseña'), findsOneWidget);
  });

  testWidgets('de la instalación al armazón de inicio sin reiniciar',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(
        await _dependencias(
            conDispositivo: false,
            conUsuarios: false,
            equiposPosibles: <EquipoDelNegocio>[EquipoDelNegocio.computadora])));
    await t.pumpAndSettle();

    expect((await _dispositivos.registrado())!.equipo, EquipoDelNegocio.computadora);

    await _ingresar(t, 'Rafael', UsuarioInicial.propietario.contrasena);
    expect(find.byType(PantallaDePrimeraContrasena), findsOneWidget);
    expect(find.byType(PantallaDeInicio), findsNothing);
    await t.enterText(find.byKey(const Key('contrasena')), _contrasena);
    await t.enterText(find.byKey(const Key('repetida')), _contrasena);
    await _tocar(t, 'Continuar');
    final String recuperacion =
        t.widget<Text>(find.byKey(const Key('contrasena-de-recuperacion'))).data!;
    await t.enterText(find.byKey(const Key('ultimo-grupo')), recuperacion.split('-').last);
    await _tocar(t, 'Ya la anoté');
    await _tocar(t, 'Después');

    expect(find.byType(PantallaDeInicio), findsOneWidget);
    expect(find.text('Hola, Rafael'), findsOneWidget);

    await _abrirMenu(t);
    await _tocar(t, 'Cerrar sesión');
    expect(find.textContaining('contraseña inicial'), findsNothing);
    expect(find.text('Tengo un respaldo'), findsNothing);
    expect(find.text('Olvidé mi contraseña'), findsOneWidget);
  });

  testWidgets('salir sin poner la propia vuelve al ingreso, y no abre nada',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias(conUsuarios: false)));
    await _ingresar(t, 'Rafael', UsuarioInicial.propietario.contrasena);

    await t.binding.handlePopRoute();
    await t.pumpAndSettle();

    expect(find.byType(PantallaDeIngreso), findsOneWidget);
    expect(find.byType(PantallaDeInicio), findsNothing);
    expect(t.widget<TextField>(find.byType(TextField).last).controller!.text, isEmpty);
    await _ingresar(t, 'Rafael', UsuarioInicial.propietario.contrasena);
    expect(find.byType(PantallaDePrimeraContrasena), findsOneWidget, reason: 'sigue sirviendo');
  });

  testWidgets('Gabriela no entra antes que Rafael, y se le dice', (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias(conUsuarios: false)));
    await _ingresar(t, 'Gabriela', UsuarioInicial.colaboradora.contrasena);

    expect(find.text('Primero tiene que entrar Rafael en este equipo.'), findsOneWidget);
    expect(find.byType(PantallaDePrimeraContrasena), findsNothing);
  });

  testWidgets('Gabriela pone la suya y entra con su rol', (WidgetTester t) async {
    final Dependencias dependencias = await _dependencias();
    _usuarios.altaDelPropietarioEn = momentoDePrueba;
    await t.pumpWidget(AplicacionFerTeLoTrae(dependencias));
    await _ingresar(t, 'Gabriela', UsuarioInicial.colaboradora.contrasena);
    await t.enterText(find.byKey(const Key('contrasena')), 'cartera roja');
    await t.enterText(find.byKey(const Key('repetida')), 'cartera roja');
    await _tocar(t, 'Continuar');
    await _tocar(t, 'Después');

    expect(find.text('Hola, Gabriela'), findsOneWidget);
    expect((await _usuarios.porNombre('Gabriela'))!.rol, Rol.colaboradora);
  });

  testWidgets('a Gabriela se le venció la inicial, y se le dice qué hacer',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
    await _ingresar(t, 'Gabriela', UsuarioInicial.colaboradora.contrasena);

    expect(find.textContaining('Su contraseña inicial ya no sirve en este equipo.'), findsOneWidget);
    expect(find.byType(PantallaDePrimeraContrasena), findsNothing);
  });

  testWidgets('«Cambiar mi contraseña» está en el menú de las dos personas',
      (WidgetTester t) async {
    for (final String quien in <String>['rafael', 'gabriela']) {
      final Dependencias dependencias = await _dependencias();
      await _sumarColaboradora();
      await t.pumpWidget(AplicacionFerTeLoTrae(dependencias));
      await _ingresar(t, quien, _contrasena);
      await t.tap(find.byKey(const Key('menu-de-la-persona')));
      await t.pumpAndSettle();
      await _tocar(t, 'Cambiar mi contraseña');

      expect(find.byType(PantallaDeCambiarContrasena), findsOneWidget, reason: quien);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('«Olvidé mi contraseña» desde el ingreso, y se entra con la nueva',
      (WidgetTester t) async {
    final Dependencias dependencias = await _dependencias(conUsuarios: false);
    final RecuperacionPreparada preparada = await dependencias.prepararRecuperacion.ejecutar();
    await dependencias.crearPropietario.ejecutar(
      nombre: 'Rafael',
      contrasena: _contrasena,
      recuperacion: preparada,
    );
    await t.pumpWidget(AplicacionFerTeLoTrae(await _conUsuariosYa(dependencias)));

    await _tocar(t, 'Olvidé mi contraseña');
    expect(find.byType(PantallaDeRecuperacion), findsOneWidget);
    await t.enterText(find.byKey(const Key('recuperacion')), preparada.contrasena.presentada);
    await _tocar(t, 'Verificar');
    await t.enterText(find.byKey(const Key('contrasena')), 'la nueva de Rafael');
    await t.enterText(find.byKey(const Key('repetida')), 'la nueva de Rafael');
    await _tocar(t, 'Continuar');
    final String nueva =
        t.widget<Text>(find.byKey(const Key('contrasena-de-recuperacion'))).data!;
    await t.enterText(find.byKey(const Key('ultimo-grupo')), nueva.split('-').last);
    await _tocar(t, 'Ya la anoté');

    expect(find.byType(PantallaDeRecuperacion), findsNothing);
    expect(find.text('Listo. Entre con su contraseña nueva.'), findsOneWidget);
    await _ingresar(t, 'Rafael', 'la nueva de Rafael');
    expect(find.byType(PantallaDeInicio), findsOneWidget);
  });

  testWidgets('si mientras tanto apareció un usuario, el ingreso dice que el papel no sirve',
      (WidgetTester t) async {
    final Dependencias dependencias = await _dependencias(conUsuarios: false);
    await t.pumpWidget(AplicacionFerTeLoTrae(dependencias));
    await _ingresar(t, 'Rafael', UsuarioInicial.propietario.contrasena);
    await dependencias.crearPropietario.ejecutar(
      nombre: 'Rafael',
      contrasena: 'la de otra ventana',
      recuperacion: await dependencias.prepararRecuperacion.ejecutar(),
    );

    await t.enterText(find.byKey(const Key('contrasena')), _contrasena);
    await t.enterText(find.byKey(const Key('repetida')), _contrasena);
    await _tocar(t, 'Continuar');
    final String recuperacion =
        t.widget<Text>(find.byKey(const Key('contrasena-de-recuperacion'))).data!;
    await t.enterText(find.byKey(const Key('ultimo-grupo')), recuperacion.split('-').last);
    await _tocar(t, 'Ya la anoté');

    expect(find.byType(PantallaDeIngreso), findsOneWidget);
    expect(
      find.text('Este equipo ya tenía un usuario, así que no se guardó nada. La contraseña de '
          'recuperación que acaba de anotar no sirve: rompa ese papel.'),
      findsOneWidget,
    );
  });

  testWidgets('dos Enter seguidos entran una sola vez', (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
    await t.enterText(find.byType(TextField).first, 'rafael');
    await t.enterText(find.byType(TextField).last, _contrasena);

    final TextField contrasena = t.widget<TextField>(find.byType(TextField).last);
    contrasena.onSubmitted!(_contrasena);
    contrasena.onSubmitted!(_contrasena);
    await t.pumpAndSettle();

    expect(find.byType(PantallaDeInicio, skipOffstage: false), findsOneWidget);
  });

  testWidgets('si la base falla al entrar, lo dice y se puede reintentar',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
    _usuarios.sinBase = true;

    await _ingresar(t, 'rafael', _contrasena);

    expect(find.text('No se pudo revisar su contraseña. Intente de nuevo.'), findsOneWidget);
    expect(t.takeException(), isNull);
    expect(find.textContaining('locked'), findsNothing);
    expect(t.widget<TextField>(find.byType(TextField).last).controller!.text, isEmpty);

    _usuarios.sinBase = false;
    await _ingresar(t, 'rafael', _contrasena);
    expect(find.byType(PantallaDeInicio), findsOneWidget);
  });

  for (final (String caso, String contrasena) in <(String, String)>[
    ('tras una equivocada', 'no-es-esa-contrasena'),
    ('al cerrar la sesión', _contrasena),
  ]) {
    testWidgets('$caso, deshacer no devuelve la contraseña al ingreso', (WidgetTester t) async {
      await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
      final Finder campo = find.byType(CampoSecreto);
      await t.enterText(find.byType(TextField).first, 'rafael');
      await escribirSecreto(t, campo, contrasena);
      await _tocar(t, 'Entrar');
      if (contrasena == _contrasena) {
        await _abrirMenu(t);
        await _tocar(t, 'Cerrar sesión');
      }

      await sinNadaQueDeshacer(t, campo);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }

  testWidgets('la contraseña del ingreso no se le avisa al autocompletar',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));

    expect(t.widget<TextField>(find.byType(TextField).last).autofillHints, isNull);
  });

  testWidgets('desde el inicio se llega a la pantalla de usuarios',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
    await _ingresar(t, 'rafael', _contrasena);

    await _abrirMenu(t);
    await _tocar(t, 'Usuarios');

    expect(find.byType(PantallaDeUsuarios), findsOneWidget);
    expect(find.textContaining('Gabriela todavía no ha entrado'), findsOneWidget);
  });

  testWidgets('desde el inicio se llega a los respaldos', (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
    await _ingresar(t, 'rafael', _contrasena);

    await _tocar(t, 'Respaldos');

    final PantallaDeRespaldos respaldos = t.widget(find.byType(PantallaDeRespaldos));
    expect(respaldos.mantenerEncendida,
        same(t.widget<PantallaDeInicio>(find.byType(PantallaDeInicio, skipOffstage: false))
            .dependencias
            .mantenerPantallaEncendida),
        reason: 'sacar y restaurar no dejan que el teléfono se apague');
    expect(find.text('Sacar un respaldo'), findsOneWidget);
  });

  testWidgets('el aviso del inicio lleva a sincronizar, y se apaga al volver',
      (WidgetTester t) async {
    final Dependencias dependencias = await _dependencias();
    _estado.pendiente = true;
    await t.pumpWidget(AplicacionFerTeLoTrae(dependencias));
    await _ingresar(t, 'rafael', _contrasena);

    await _tocar(t, 'Ir a sincronizar');
    expect(find.byType(PantallaDeSincronizacion), findsOneWidget);
    _estado.pendiente = false;
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();

    expect(find.textContaining('Conviene sincronizar primero'), findsNothing);
  });

  testWidgets('en la instalación se restaura, Rafael pone su contraseña y se ofrece el último número',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias(conUsuarios: false)));
    _abridor.bytes = (await _cierre.cerrar(contenidoFicticio(), _contrasena)).archivo;

    await _tocar(t, 'Tengo un respaldo');
    await _tocar(t, 'Elegir el archivo');
    await t.enterText(find.byKey(const Key('contrasenaDelRespaldo')), _contrasena);
    await _tocar(t, 'Abrir el respaldo');
    await _tocar(t, 'Sí, restaurar');

    _estado.faltaElNumero = true;
    await _tocar(t, 'Continuar');
    expect(_restaurador.puestos, hasLength(1));
    expect(find.text('Tengo un respaldo'), findsNothing, reason: 'ya no está vacío');

    await _ingresar(t, 'Rafael', UsuarioInicial.propietario.contrasena);
    await t.enterText(find.byKey(const Key('contrasena')), _contrasena);
    await t.enterText(find.byKey(const Key('repetida')), _contrasena);
    await _tocar(t, 'Continuar');
    final String recuperacion =
        t.widget<Text>(find.byKey(const Key('contrasena-de-recuperacion'))).data!;
    await t.enterText(find.byKey(const Key('ultimo-grupo')), recuperacion.split('-').last);
    await _tocar(t, 'Ya la anoté');
    await _tocar(t, 'Después');

    expect(find.byType(PantallaDeNumeracion), findsOneWidget);
    await _tocar(t, 'Terminar');
    expect(find.byType(PantallaDeInicio), findsOneWidget);
  });

  testWidgets('si falta el último número, el propietario lo recibe al entrar',
      (WidgetTester t) async {
    final Dependencias dependencias = await _dependencias();
    _estado.faltaElNumero = true;
    await t.pumpWidget(AplicacionFerTeLoTrae(dependencias));
    await _ingresar(t, 'rafael', _contrasena);

    expect(find.byType(PantallaDeNumeracion), findsOneWidget);
  });

  for (final (String caso, bool falta, String quien) in <(String, bool, String)>[
    ('un equipo que vendió y todavía no sincronizó', false, 'rafael'),
    ('la colaboradora', true, 'gabriela'),
  ]) {
    testWidgets('no se ofrece el último número a $caso', (WidgetTester t) async {
      final Dependencias dependencias = await _dependencias();
      await _sumarColaboradora();
      _estado.pendiente = true;
      _estado.faltaElNumero = falta;
      _restaurador.vacia = false;
      await t.pumpWidget(AplicacionFerTeLoTrae(dependencias));
      await _ingresar(t, quien, _contrasena);

      expect(find.byType(PantallaDeInicio), findsOneWidget);
      expect(find.byType(PantallaDeNumeracion), findsNothing);
    });
  }

  testWidgets('volver del archivo en la instalación lleva otra vez al ingreso', (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias(conUsuarios: false)));
    await _tocar(t, 'Tengo un respaldo');
    await _tocar(t, 'Volver');

    expect(find.byType(PantallaDeIngreso), findsOneWidget);
  });

  testWidgets('sin usuarios pero ya restaurado, no se ofrece otro respaldo',
      (WidgetTester t) async {
    await t.pumpWidget(AplicacionFerTeLoTrae(
        await _dependencias(conUsuarios: false, equipoVacio: false)));

    expect(find.byType(PantallaDeIngreso), findsOneWidget);
    expect(find.text('Tengo un respaldo'), findsNothing);
  });

  _pruebasDelInicio();

  group('cuando la base no abre', () {
    /// Devuelve en orden lo de [resultados], repitiendo el último, y anota cómo se le pidió.
    Future<ArranqueFerTeLoTrae> arranque(
      List<ResultadoDeApertura> resultados,
      List<bool> pedidos, {
      Object? alComponer,
    }) async {
      final Dependencias dependencias = await _dependencias();
      final CopiasEnMemoria copias = CopiasEnMemoria()
        ..lista = <CopiaGuardada>[
          CopiaGuardada(
              id: 'c', momento: DateTime(2026, 12, 23, 10, 30), equipo: null, esquema: 18),
        ]
        ..alLeer = contenidoFicticio(conAcceso: true);
      final RelojFijo reloj = RelojFijo(DateTime.utc(2026, 12, 24));
      return ArranqueFerTeLoTrae(
        abrir: ({bool comoInstalacionNueva = false}) async {
          pedidos.add(comoInstalacionNueva);
          return resultados.length > 1 ? resultados.removeAt(0) : resultados.single;
        },
        componer: (_) async {
          if (alComponer != null) {
            throw alComponer;
          }
          return dependencias;
        },
        recuperar: RecuperarBaseDanada(
          copias: copias,
          recuperacion: _RecuperacionSinBase(),
          propietario: _DuenoDeLaCopia((await _usuarios.propietario())!),
          autenticacion: Autenticacion(DerivadorFalso()),
          reloj: reloj,
          identificadores: GeneradorEnSecuencia(),
        ),
        reloj: reloj,
        bloquearCapturas: (_) async {},
      );
    }

    Future<void> montar(WidgetTester t, ArranqueFerTeLoTrae app) async {
      await t.pumpWidget(app);
      await t.pumpAndSettle();
    }

    testWidgets('también habla español con el equipo en inglés', (WidgetTester t) async {
      t.platformDispatcher.localesTestValue = const <Locale>[Locale('en', 'US')];
      addTearDown(t.platformDispatcher.clearLocalesTestValue);

      await montar(t, await arranque(<ResultadoDeApertura>[const BaseMasNueva()], <bool>[]));

      final BuildContext contexto = t.element(find.byType(PantallaDeBaseMasNueva));
      expect(Localizations.localeOf(contexto), const Locale('es', 'CR'));
      expect(MaterialLocalizations.of(contexto).okButtonLabel, 'ACEPTAR');
    });

    testWidgets('dañada: se recupera con una copia y se llega al ingreso',
        (WidgetTester t) async {
      final List<bool> pedidos = <bool>[];
      await montar(t,
          await arranque(<ResultadoDeApertura>[const BaseDanada(), BaseAbierta(_SinBase())], pedidos));
      expect(find.text('La información de este equipo está dañada'), findsOneWidget);

      await _tocar(t, 'Copia del 23/12/2026 a las 10:30');
      await t.enterText(find.byKey(const Key('contrasenaDeLaCopia')), _contrasena);

      await t.tap(find.byTooltip('Mostrar'));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(find.byType(TextField)).obscureText, isFalse);
      await _tocar(t, 'Recuperar con esta copia');

      expect(find.byType(PantallaDeIngreso), findsOneWidget);
      expect(pedidos, <bool>[false, false]);
    });

    testWidgets('que falta: al seguir con un archivo se abre como instalación nueva',
        (WidgetTester t) async {
      final List<bool> pedidos = <bool>[];
      await montar(
          t,
          await arranque(
              <ResultadoDeApertura>[const BaseQueFalta(), BaseAbierta(_SinBase())], pedidos));
      expect(find.text('No se encontró la información de este equipo'), findsOneWidget);

      await _tocar(t, 'Seguir con un archivo');
      await _tocar(t, 'Seguir');

      expect(pedidos, <bool>[false, true]);
      expect(find.byType(PantallaDeIngreso), findsOneWidget);
    });

    testWidgets('más nueva: dice que instale la versión más reciente', (WidgetTester t) async {
      await montar(t, await arranque(<ResultadoDeApertura>[const BaseMasNueva()], <bool>[]));

      expect(find.text('Instale la versión más reciente'), findsOneWidget);
    });

    testWidgets('sin copia previa: reintentar abre cuando se puede', (WidgetTester t) async {
      await montar(
          t,
          await arranque(<ResultadoDeApertura>[
            const SinCopiaPrevia(),
            const SinCopiaPrevia(),
            BaseAbierta(_SinBase()),
          ], <bool>[]));

      await _tocar(t, 'Reintentar');
      expect(find.text('Tampoco se pudo esta vez.'), findsOneWidget);
      await _tocar(t, 'Reintentar');
      expect(find.byType(PantallaDeIngreso), findsOneWidget);
    });

    testWidgets('si el disco no deja leer, ofrece además recuperar, y se puede volver',
        (WidgetTester t) async {
      await montar(t, await arranque(<ResultadoDeApertura>[const AperturaFallida(266)], <bool>[]));
      expect(find.text('Reintentar'), findsOneWidget);
      expect(find.textContaining('se aparta y no se borra'), findsOneWidget);

      await _tocar(t, 'Recuperar desde una copia o un archivo');
      expect(find.text('Recuperar la información'), findsOneWidget);
      expect(find.textContaining('se aparta y queda guardada'), findsOneWidget);
      await _tocar(t, 'Volver');
      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets('sin código, que es lo que da un archivo que no se deja leer, ofrece recuperar',
        (WidgetTester t) async {
      await montar(t, await arranque(<ResultadoDeApertura>[const AperturaFallida()], <bool>[]));

      await _tocar(t, 'Recuperar desde una copia o un archivo');
      expect(find.text('Recuperar la información'), findsOneWidget);
    });

    testWidgets('otro fallo al abrir solo deja reintentar', (WidgetTester t) async {
      await montar(t, await arranque(<ResultadoDeApertura>[const AperturaFallida(14)], <bool>[]));

      expect(find.text('No se pudo abrir la información'), findsOneWidget);
      expect(find.text('Recuperar desde una copia o un archivo'), findsNothing);
    });

    testWidgets('si armar la aplicación falla, no queda en blanco ni muestra el error',
        (WidgetTester t) async {
      final _SinBase base = _SinBase();
      await montar(
          t,
          await arranque(<ResultadoDeApertura>[BaseAbierta(base)], <bool>[],
              alComponer: StateError('C:/ruta/secreta')));

      expect(find.text('No se pudo abrir la información'), findsOneWidget);
      expect(find.textContaining('secreta'), findsNothing);
      expect(base.cierres, 1, reason: 'antes de ofrecer reintentar');
    });
  });

  group('el flujo de primera ejecución', () {
    testWidgets('sin dispositivo, pide elegir el equipo antes que nada',
        (WidgetTester t) async {
      await t.pumpWidget(
          AplicacionFerTeLoTrae(await _dependencias(conDispositivo: false)));

      expect(find.byType(FlujoDeInstalacion), findsOneWidget);

      expect(find.textContaining('Cuál de estos equipos'), findsOneWidget);
      for (final EquipoDelNegocio equipo in EquipoDelNegocio.values) {
        expect(find.text(equipo.nombre), findsOneWidget);
      }
      expect(find.byType(PantallaDeIngreso), findsNothing);
    });

    testWidgets('el bloque se resuelve antes que los usuarios, y son independientes',
        (WidgetTester t) async {
      await t.pumpWidget(AplicacionFerTeLoTrae(
          await _dependencias(conDispositivo: false, conUsuarios: false)));

      expect(find.byType(FlujoDeInstalacion), findsOneWidget);
      expect(find.byType(PantallaDeIngreso), findsNothing);
    });

    testWidgets('en un celular se ofrecen solo los celulares', (WidgetTester t) async {
      await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias(
          conDispositivo: false, equiposPosibles: equiposPosiblesEn(TargetPlatform.android))));

      expect(find.text('Celular de Rafael'), findsOneWidget);
      expect(find.text('Celular de Gabriela'), findsOneWidget);
      expect(find.text('Computadora'), findsNothing);
      expect(equiposPosiblesEn(TargetPlatform.windows),
          <EquipoDelNegocio>[EquipoDelNegocio.computadora]);
    });

    testWidgets('elegir no alcanza: hay que confirmar, y se avisa del riesgo',
        (WidgetTester t) async {
      await t.pumpWidget(
          AplicacionFerTeLoTrae(await _dependencias(conDispositivo: false)));

      await t.tap(find.text('Celular de Gabriela'));
      await t.pumpAndSettle();

      expect(find.textContaining('Este equipo es: Celular de Gabriela'), findsOneWidget);
      expect(find.textContaining('5000'), findsWidgets);
      expect(find.textContaining('no se puede cambiar después'), findsOneWidget);
      expect(find.textContaining('mismo número'), findsOneWidget);

      expect(_secuencias.iniciadas, isNull);
    });

    testWidgets('se puede volver atrás y elegir otro equipo', (WidgetTester t) async {
      await t.pumpWidget(
          AplicacionFerTeLoTrae(await _dependencias(conDispositivo: false)));

      await t.tap(find.text('Celular de Rafael'));
      await t.pumpAndSettle();
      await t.tap(find.text('Elegir otro equipo'));
      await t.pumpAndSettle();

      expect(find.textContaining('Cuál de estos equipos'), findsOneWidget);
      expect(_secuencias.iniciadas, isNull);
    });

    testWidgets('al confirmar se registra el equipo y el arranque sigue de largo',
        (WidgetTester t) async {
      await t.pumpWidget(AplicacionFerTeLoTrae(
          await _dependencias(conDispositivo: false, conUsuarios: false)));

      await t.tap(find.text('Computadora'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilledButton, 'Confirmar'));
      await t.pumpAndSettle();

      final Dispositivo? guardado = await _dispositivos.registrado();
      expect(guardado, isNotNull);
      expect(guardado!.equipo, EquipoDelNegocio.computadora);
      expect(_secuencias.iniciadas, const BloqueDeNumeracion(desde: 8000, hasta: 9999));

      expect(find.byType(FlujoDeInstalacion), findsNothing);
      expect(find.byType(PantallaDeIngreso), findsOneWidget);
    });
  });

  group('un toque doble en el inicio abre una sola vez', () {
    Future<void> alInicio(WidgetTester t) async {
      await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
      await _ingresar(t, 'rafael', _contrasena);
    }

    /// Lo que corre al tocar el primer botón de adentro de [de].
    VoidCallback alTocar(WidgetTester t, Finder de) =>
        t.widget<InkWell>(find.descendant(of: de, matching: find.byType(InkWell)).first).onTap!;

    for (final (String puerta, Finder donde, Type pantalla) in <(String, Finder, Type)>[
      ('Facturar', _bloque(Modulo.facturar), PantallaDeEmision),
      ('Cotizar', _bloque(Modulo.cotizar), PantallaDeEmision),
      ('Clientes', _bloque(Modulo.clientes), PantallaDeClientes),
      ('Ver facturas', _consulta(Modulo.facturar), PantallaDeFacturas),
      ('Ver cotizaciones', _consulta(Modulo.cotizar), PantallaDeCotizaciones),
      ('Cuentas por cobrar', _bloque(Modulo.cuentas), PantallaDeDeudores),
      ('Cierre y reportes', _bloque(Modulo.cierre), PantallaDeCierreDeCaja),
      ('Bitácora', _bloque(Modulo.bitacora), PantallaDeRegistro),
      ('Sincronizar', _bloque(Modulo.sincronizar), PantallaDeSincronizacion),
      ('Respaldos', _bloque(Modulo.respaldos), PantallaDeRespaldos),
    ]) {
      testWidgets(puerta, (WidgetTester t) async {
        await alInicio(t);
        final VoidCallback tocar = alTocar(t, donde);

        tocar();
        tocar();
        await t.pumpAndSettle();

        expect(find.byType(pantalla, skipOffstage: false), findsOneWidget);
      });
    }

    testWidgets('Usuarios, en el menú de la persona', (WidgetTester t) async {
      await alInicio(t);
      await _abrirMenu(t);

      await t.tap(find.text('Usuarios'));
      await t.pump();
      await t.tap(find.text('Usuarios'), warnIfMissed: false);
      await t.pumpAndSettle();

      expect(find.byType(PantallaDeUsuarios, skipOffstage: false), findsOneWidget);
    });

    testWidgets('el reporte de conversión, desde el cierre', (WidgetTester t) async {
      await alInicio(t);
      await _tocar(t, 'Cierre y reportes');
      final VoidCallback tocar = t.widget<ButtonStyleButton>(find.ancestor(
          of: find.text('Cuántas cotizaciones se concretan'),
          matching: find.bySubtype<ButtonStyleButton>())).onPressed!;

      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(find.byType(PantallaDeReporteDeCotizaciones, skipOffstage: false), findsOneWidget);
    });

    testWidgets('el segundo toque mientras se resuelve no abre otra, ni otra puerta',
        (WidgetTester t) async {
      await alInicio(t);
      final Completer<void> espera = _dispositivos.espera = Completer<void>();
      final VoidCallback facturar = alTocar(t, _bloque(Modulo.facturar));
      final VoidCallback clientes = alTocar(t, _bloque(Modulo.clientes));

      facturar();
      await t.pump();
      facturar();
      clientes();
      await t.pump();
      espera.complete();
      await t.pumpAndSettle();

      expect(find.byType(PantallaDeEmision, skipOffstage: false), findsOneWidget);
      expect(find.byType(PantallaDeClientes, skipOffstage: false), findsNothing);
    });

    testWidgets('«Olvidé mi contraseña», en el ingreso', (WidgetTester t) async {
      await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
      final VoidCallback tocar = t.widget<ButtonStyleButton>(find.ancestor(
          of: find.text('Olvidé mi contraseña'), matching: find.bySubtype<ButtonStyleButton>())).onPressed!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(find.byType(PantallaDeRecuperacion, skipOffstage: false), findsOneWidget);
    });

    testWidgets('al volver, la puerta vuelve a responder', (WidgetTester t) async {
      await alInicio(t);
      for (int vez = 0; vez < 2; vez++) {
        await _tocar(t, 'Clientes');
        expect(find.byType(PantallaDeClientes), findsOneWidget);
        await t.tap(find.byType(BackButton));
        await t.pumpAndSettle();
      }
    });
  });

  group('el idioma es español de Costa Rica', () {
    Future<void> alInicioEnIngles(WidgetTester t) async {
      t.platformDispatcher.localesTestValue = const <Locale>[Locale('en', 'US')];
      addTearDown(t.platformDispatcher.clearLocalesTestValue);
      await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
      await _ingresar(t, 'rafael', _contrasena);
    }

    testWidgets('el botón de volver y los menús de editar', (WidgetTester t) async {
      await alInicioEnIngles(t);
      await _tocar(t, 'Clientes');

      expect(find.byTooltip('Atrás'), findsOneWidget);
      final MaterialLocalizations textos =
          MaterialLocalizations.of(t.element(find.byType(PantallaDeClientes)));
      expect(<String>[textos.copyButtonLabel, textos.pasteButtonLabel], <String>['Copiar', 'Pegar']);
    });

    testWidgets('la fecha escrita a mano en el calendario va en día, mes y año',
        (WidgetTester t) async {
      await alInicioEnIngles(t);
      await t.tap(_consulta(Modulo.facturar));
      await t.pumpAndSettle();
      await _tocar(t, 'Filtro');
      await _tocar(t, '21/08/2026');
      await t.tap(find.byIcon(Icons.edit_outlined));
      await t.pumpAndSettle();

      await t.enterText(
          find.descendant(of: find.byType(DatePickerDialog), matching: find.byType(TextField)),
          '05/03/2026');
      await _tocar(t, 'Aceptar');

      expect(find.byType(DatePickerDialog), findsNothing);
      expect(find.text('05/03/2026'), findsOneWidget);
    });
  });

  group('el botón de inicio', () {
    final Finder inicio = find.byTooltip('Ir al inicio');
    final Finder aviso = find.text('¿Salir sin guardar?');
    final Finder descripcion = find.widgetWithText(TextField, 'Qué se vendió');
    final Finder nombre = find.widgetWithText(TextField, 'Nombre');

    Future<void> entrar(WidgetTester t) async {
      await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
      await _ingresar(t, 'rafael', _contrasena);
    }

    Future<void> tocarInicio(WidgetTester t) async {
      await t.tap(inicio);
      await t.pumpAndSettle();
    }

    void enElInicio() {
      expect(find.byType(PantallaDeInicio), findsOneWidget);
      expect(find.byType(PantallaDeIngreso), findsNothing);
    }

    testWidgets('desde un módulo vuelve al inicio con la sesión puesta',
        (WidgetTester t) async {
      await entrar(t);
      await _tocar(t, 'Clientes');

      await tocarInicio(t);

      expect(find.byType(PantallaDeClientes), findsNothing);
      enElInicio();
      await _tocar(t, 'Clientes');
      expect(find.byType(PantallaDeClientes), findsOneWidget);
    });

    for (final (String documento, Modulo modulo, String campo) in <(String, Modulo, String)>[
      ('la factura', Modulo.facturar, 'Qué se vendió'),
      ('la cotización', Modulo.cotizar, 'Qué se cotiza'),
    ]) {
      final Finder escrito = find.widgetWithText(TextField, campo);
      testWidgets('$documento vacía: sale sin preguntar', (WidgetTester t) async {
        await entrar(t);
        await t.tap(_bloque(modulo));
        await t.pumpAndSettle();

        await tocarInicio(t);

        expect(aviso, findsNothing);
        enElInicio();
      });

      testWidgets('$documento con algo escrito: avisa, y seguir lo deja como estaba',
          (WidgetTester t) async {
        await entrar(t);
        await t.tap(_bloque(modulo));
        await t.pumpAndSettle();
        await t.enterText(escrito, 'Blusa');

        await tocarInicio(t);
        expect(aviso, findsOneWidget);
        await _tocar(t, 'Seguir aquí');
        expect(find.text('Blusa'), findsOneWidget);
        expect(find.byType(PantallaDeEmision), findsOneWidget);

        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(aviso, findsOneWidget);
        await _tocar(t, 'Seguir aquí');

        await tocarInicio(t);
        await _tocar(t, 'Salir');
        enElInicio();
      });
    }

    testWidgets('el formulario de cliente vacío sale sin preguntar', (WidgetTester t) async {
      await entrar(t);
      await _tocar(t, 'Clientes');
      await _tocar(t, 'Registrar cliente');

      await tocarInicio(t);

      expect(aviso, findsNothing);
      enElInicio();
    });

    testWidgets('el formulario de cliente con algo escrito avisa, también con «volver»',
        (WidgetTester t) async {
      await entrar(t);
      await _tocar(t, 'Clientes');
      await _tocar(t, 'Registrar cliente');
      await t.enterText(nombre, 'Ana Pérez');

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(aviso, findsOneWidget);
      await _tocar(t, 'Seguir aquí');
      expect(find.text('Ana Pérez'), findsOneWidget);

      await tocarInicio(t);
      await _tocar(t, 'Salir');
      enElInicio();
      expect(find.byType(PantallaDeClientes), findsNothing);
    });

    testWidgets('dos toques no muestran dos avisos', (WidgetTester t) async {
      await entrar(t);
      await t.tap(_bloque(Modulo.facturar));
      await t.pumpAndSettle();
      await t.enterText(descripcion, 'Blusa');

      await t.tap(inicio);
      await t.tap(inicio, warnIfMissed: false);
      await t.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      await _tocar(t, 'Salir');
      enElInicio();
    });

    testWidgets('mide 48 px en la computadora y cabe con la letra al doble',
        (WidgetTester t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await entrar(t);

      await t.ensureVisible(_bloque(Modulo.cierre));
      await t.tap(_bloque(Modulo.cierre));
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
      final Size medida = t.getSize(find.ancestor(of: inicio, matching: find.byType(IconButton)).first);
      expect(medida.width, greaterThanOrEqualTo(48));
      expect(medida.height, greaterThanOrEqualTo(48));
      expect(inicio.hitTestable(), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  });
}

/// El doble de las cuentas por cobrar.
class _CuentasEnMemoria implements RepositorioCuentasPorCobrar {
  @override
  Future<List<Abono>> abonosDe(String documentoId) async =>
      const <Abono>[];

  @override
  Future<List<CuentaDeLaDeuda>> deudaDe(String clienteId) =>
      throw UnimplementedError('este doble no detalla la deuda de un cliente');

  @override
  Future<List<DeudaDeCliente>> quienesDeben() async {
    final Map<String, List<CuentaPorCobrar>> porCliente = <String, List<CuentaPorCobrar>>{};
    for (final CuentaPorCobrar c in abiertas) {
      porCliente.putIfAbsent(c.clienteId, () => <CuentaPorCobrar>[]).add(c);
    }
    return <DeudaDeCliente>[
      for (final MapEntry<String, List<CuentaPorCobrar>> e in porCliente.entries)
        DeudaDeCliente(
          clienteId: e.key,
          codigo: const CodigoCliente(8000),
          nombre: e.key,
          saldo: e.value.fold<Colones>(
              Colones.cero, (Colones suma, CuentaPorCobrar c) => suma + c.saldo),
          cuentas: e.value.length,
        ),
    ]..sort((DeudaDeCliente a, DeudaDeCliente b) => b.saldo.monto.compareTo(a.saldo.monto));
  }

  @override
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId) async =>
      abiertas.where((CuentaPorCobrar c) => c.documentoId == documentoId).firstOrNull;

  @override
  Future<void> registrarAbono(Abono abono, CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no registra abonos');
  final List<CuentaPorCobrar> abiertas = <CuentaPorCobrar>[];

  @override
  Future<void> anular(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula cuentas');

  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async {
    abiertas.add(cuenta);
  }

  @override
  Future<Colones> saldoDe(String clienteId) async =>
      abiertas.where((CuentaPorCobrar c) => c.clienteId == clienteId).fold<Colones>(
            Colones.cero,
            (Colones suma, CuentaPorCobrar c) => suma + c.saldo,
          );
}

/// Estas pruebas arman la aplicación sobre dobles.
class _SinBase implements Database {
  int cierres = 0;

  @override
  Future<void> close() async => cierres++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecuperacionSinBase implements RecuperacionDeLaBase {
  @override
  Future<void> reemplazarPor(ContenidoDeRespaldo contenido,
      {required AsientoBitacora asiento}) async {}

  @override
  Future<void> apartar() async {}
}

class _DuenoDeLaCopia implements PropietarioEnLaCopia {
  _DuenoDeLaCopia(this.usuario);

  final Usuario usuario;

  @override
  Usuario? de(ContenidoDeRespaldo contenido) => usuario;
}

Future<void> _abrirMenu(WidgetTester t) async {
  await t.tap(find.byKey(const Key('menu-de-la-persona')));
  await t.pumpAndSettle();
}

Finder _bloque(Modulo m) => find.byKey(Key('bloque-${m.clave}'));
Finder _consulta(Modulo m) => find.byKey(Key('ver-${m.clave}'));

/// Lo que se toca en el inicio.
List<Finder> _tocables() => <Finder>[
      for (final Modulo m in Modulo.values) ...<Finder>[
        _bloque(m),
        if (m.consulta != null) _consulta(m),
      ],
      find.byKey(const Key('menu-de-la-persona')),
    ];

Future<void> _todoSeToca(WidgetTester t) async {
  for (final Finder boton in _tocables()) {
    await t.ensureVisible(boton);
    await t.pumpAndSettle();
    final Size talla = t.getSize(boton);
    expect(talla.shortestSide, greaterThanOrEqualTo(48), reason: '$boton');

    final Rect r = t.getRect(boton);
    expect(
      <Offset>[r.center, r.topLeft + const Offset(20, 20), r.topRight + const Offset(-20, 20)]
          .any((Offset p) => boton.hitTestable(at: Alignment((p.dx - r.center.dx) * 2 / r.width,
              (p.dy - r.center.dy) * 2 / r.height)).evaluate().isNotEmpty),
      isTrue,
      reason: 'no se puede tocar $boton',
    );
  }
}

/// Ninguna palabra partida a la mitad y ningún texto recortado.
void _nadaCortado(WidgetTester t) {
  final Finder textos = find.descendant(
      of: find.byType(PantallaDeInicio), matching: find.byType(RichText));
  expect(textos, findsWidgets);
  for (final Element e in textos.evaluate()) {
    final RenderParagraph p = e.renderObject! as RenderParagraph;
    final String texto = p.text.toPlainText();
    expect(p.didExceedMaxLines, isFalse, reason: 'recortado: $texto');
    expect(p.getMinIntrinsicWidth(double.infinity), lessThanOrEqualTo(p.size.width + 0.5),
        reason: 'palabra partida: $texto');
  }
}

Future<void> _ventana(WidgetTester t, Size talla, [double letra = 1]) async {
  t.view.physicalSize = talla;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = letra;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _cargarLetra() async {
  final FontLoader letra = FontLoader('Noto Sans')
    ..addFont(rootBundle.load('assets/tipografias/NotoSans-Regular.ttf'))
    ..addFont(rootBundle.load('assets/tipografias/NotoSans-Bold.ttf'));
  await letra.load();
}

Future<void> _entrarAlInicio(WidgetTester t, {String quien = 'rafael', bool aviso = false}) async {
  await _cargarLetra();
  final Dependencias dependencias = await _dependencias();
  await _sumarColaboradora();
  _estado.pendiente = aviso;
  await t.pumpWidget(AplicacionFerTeLoTrae(dependencias));
  await _ingresar(t, quien, _contrasena);
}

void _pruebasDelInicio() {
  group('el inicio', () {
    Future<void> ventanaAncha(WidgetTester t, double ancho) async {
      await _ventana(t, Size(ancho, 853));
      await _cargarLetra();
      final Dependencias dependencias = await _dependencias();
      await EjecutorDeTransacciones(_MotorDirecto()).en((UnidadDeTrabajo uow) => _clientes.guardar(
          Cliente(
              id: 'c-1',
              codigo: const CodigoCliente(1),
              nombre: 'Ana Mora',
              creadoEn: DateTime.utc(2026, 8, 20)),
          uow));
      final List<LineaDocumento> lineas = <LineaDocumento>[
        LineaProducto(
            id: 'l-1',
            orden: 1,
            descripcion: 'Tenis',
            cantidad: 1,
            precioUnitario: Colones.de(20000),
            descuento: const SinDescuento()),
      ];
      _documentos.guardadas.addAll(<Documento>[
        Factura(
          id: 'f-1',
          numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 1),
          fechaHora: DateTime.utc(2026, 8, 21, 18),
          diaContable: DiaContable.deTexto('2026-08-21'),
          clienteId: 'c-1',
          usuarioId: 'id-rafael',
          dispositivoId: 'uuid-equipo',
          lineas: lineas,
          descuentoTotal: const SinDescuento(),
          estado: EstadoDeFactura.fiada,
          pagos: const <Pago>[],
        ),
        Cotizacion(
          id: 'c-5000',
          numero: const NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: 5000),
          fechaHora: DateTime.utc(2026, 8, 21, 18),
          clienteId: null,
          usuarioId: 'id-rafael',
          dispositivoId: 'uuid-equipo',
          lineas: lineas,
          descuentoTotal: const SinDescuento(),
          venceEl: Vencimiento.leido(DateTime.utc(2026, 8, 24, 18)),
          estado: EstadoDeCotizacion.vigente,
        ),
      ]);
      _cuentas.abiertas.add(CuentaPorCobrar(
          id: 'cu-1', documentoId: 'f-1', clienteId: 'c-1', montoOriginal: Colones.de(20000)));
      await t.pumpWidget(AplicacionFerTeLoTrae(dependencias));
      await _ingresar(t, 'rafael', _contrasena);
    }

    /// Lo que se ve del cuerpo cae en la columna del medio y arranca en su borde.
    void enLaColumna(WidgetTester t, double ancho, String pantalla) {
      final double izquierda = (ancho - 880) / 2 + 16;
      final Finder cuerpo = find.byWidgetPredicate((Widget w) =>
          w is RichText || w is TextField || w is ButtonStyleButton || w is ListTile);
      final Set<Element> fuera = <Element>{
        ...find.descendant(of: find.byType(AppBar), matching: cuerpo).evaluate(),
        ...find.descendant(of: find.byType(FloatingActionButton), matching: cuerpo).evaluate(),
      };
      double minimo = ancho;
      for (final Element e in cuerpo.evaluate()) {
        if (fuera.contains(e)) continue;
        final RenderBox caja = e.renderObject! as RenderBox;
        final Rect r = caja.localToGlobal(Offset.zero) & caja.size;
        expect(r.left, greaterThanOrEqualTo(izquierda - 0.5), reason: '$pantalla a $ancho');
        expect(r.right, lessThanOrEqualTo(ancho - izquierda + 0.5), reason: '$pantalla a $ancho');
        minimo = math.min(minimo, r.left);
      }
      expect(minimo, closeTo(izquierda, 0.5), reason: 'el borde de $pantalla a $ancho');
    }

    Future<void> ir(WidgetTester t, Finder donde) async {
      await t.ensureVisible(donde);
      await t.pumpAndSettle();
      await t.tap(donde);
      await t.pumpAndSettle();
    }

    for (final double ancho in <double>[1280, 1582]) {
      testWidgets('a $ancho todas las pantallas comparten ancho y borde', (WidgetTester t) async {
        await ventanaAncha(t, ancho);
        Future<void> alInicio() => ir(t, find.byTooltip('Ir al inicio'));

        await ir(t, _bloque(Modulo.clientes));
        enLaColumna(t, ancho, 'clientes');
        await ir(t, find.text('Ana Mora'));
        await ir(t, find.text('Ver lo que compró'));
        enLaColumna(t, ancho, 'compras');
        await ir(t, find.byKey(const Key('factura-f-1')));
        enLaColumna(t, ancho, 'detalle');
        await alInicio();

        await ir(t, _bloque(Modulo.cuentas));
        enLaColumna(t, ancho, 'cuentas');
        await ir(t, find.byKey(const Key('deudor-c-1')));
        enLaColumna(t, ancho, 'la deuda');
        await alInicio();

        await ir(t, _bloque(Modulo.cierre));
        enLaColumna(t, ancho, 'cierre');
        await ir(t, find.byKey(const Key('abrir-filtro')));
        enLaColumna(t, ancho, 'cierre con filtro');
        await ir(t, find.text('Cuántas cotizaciones se concretan'));
        enLaColumna(t, ancho, 'conversión');
        await alInicio();

        await ir(t, _bloque(Modulo.bitacora));
        await ir(t, find.text('Todo'));
        enLaColumna(t, ancho, 'bitácora');
        await alInicio();

        await ir(t, _consulta(Modulo.facturar));
        enLaColumna(t, ancho, 'facturas');
        await alInicio();
        await ir(t, _consulta(Modulo.cotizar));
        enLaColumna(t, ancho, 'cotizaciones');
        await ir(t, find.byType(TarjetaDeFila).first);
        enLaColumna(t, ancho, 'la cotización');
      }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    }

    testWidgets('en la computadora los botones de arriba del cierre no van pegados',
        (WidgetTester t) async {
      await ventanaAncha(t, 1280);
      await ir(t, _bloque(Modulo.cierre));

      Rect boton(String texto) => t.getRect(find
          .ancestor(
              of: find.text(texto),
              matching: find.byWidgetPredicate((Widget w) => w is ButtonStyleButton))
          .first);
      final Rect conversion = boton('Cuántas cotizaciones se concretan');
      final Rect exportar = t.getRect(find.byKey(const Key('exportar-ventas')));
      final Rect dia = t.getRect(find.byKey(const Key('elegir-dia')));
      expect(exportar.top - conversion.bottom, greaterThanOrEqualTo(8));
      expect(dia.top - exportar.bottom, greaterThanOrEqualTo(8));
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    Future<void> alInicioChico(WidgetTester t) async {
      await _entrarAlInicio(t);
      await _ventana(t, const Size(320, 568), 2);
      await t.pumpAndSettle();
    }

    Future<void> abrir(WidgetTester t, Finder puerta) async {
      await t.ensureVisible(puerta);
      await t.pumpAndSettle();
      await t.tap(puerta);
      await t.pumpAndSettle();
    }

    bool entero(WidgetTester t, Finder texto) {
      final RenderParagraph p = t.renderObject<RenderParagraph>(
          find.descendant(of: texto, matching: find.byType(RichText), matchRoot: true));
      return !p.didExceedMaxLines && p.getMaxIntrinsicWidth(double.infinity) <= p.size.width + 0.5;
    }

    void elTituloSeLee(WidgetTester t, String titulo) {
      final Widget puesto = t.widget<AppBar>(find.byType(AppBar)).title!;
      final Finder texto = find.descendant(
          of: find.byWidget(puesto), matching: find.byType(RichText), matchRoot: true);
      expect(t.widget<RichText>(texto).text.toPlainText(), titulo);
      expect(entero(t, texto), isTrue, reason: '«$titulo» sale cortado');
      final Finder casa = find.byTooltip('Ir al inicio');
      if (casa.evaluate().isNotEmpty) {
        expect(t.getRect(texto).right, lessThanOrEqualTo(t.getRect(casa).left + 0.5),
            reason: '«$titulo» se mete bajo el botón de inicio');
      }
    }

    testWidgets('a 320 con la letra al doble ningún título se corta', (WidgetTester t) async {
      await alInicioChico(t);

      for (final (Finder puerta, String titulo) in <(Finder, String)>[
        (_bloque(Modulo.clientes), 'Clientes'),
        (_bloque(Modulo.cuentas), 'Cuentas por cobrar'),
        (_bloque(Modulo.cierre), 'Cierre de caja'),
        (_bloque(Modulo.sincronizar), 'Sincronizar'),
        (_bloque(Modulo.respaldos), 'Respaldos'),
        (_bloque(Modulo.facturar), 'Nueva factura'),
        (_bloque(Modulo.cotizar), 'Nueva cotización'),
        (_consulta(Modulo.facturar), 'Facturas'),
        (_consulta(Modulo.cotizar), 'Cotizaciones'),
      ]) {
        await abrir(t, puerta);
        elTituloSeLee(t, titulo);
        await abrir(t, find.byType(BackButton));
      }

      await abrir(t, _bloque(Modulo.clientes));
      await abrir(t, find.text('Registrar cliente'));
      elTituloSeLee(t, 'Nuevo cliente');
      await abrir(t, find.byTooltip('Ir al inicio'));

      await abrir(t, _bloque(Modulo.cierre));
      await abrir(t, find.text('Cuántas cotizaciones se concretan'));
      elTituloSeLee(t, 'Conversión');
    });

    testWidgets('con la letra grande, en la factura cantidad y precio van de a uno y nada se parte',
        (WidgetTester t) async {
      await alInicioChico(t);
      await abrir(t, _bloque(Modulo.facturar));

      for (final String palabra in <String>['Producto', 'Servicio', 'Cantidad', 'Precio unitario']) {
        expect(entero(t, find.text(palabra)), isTrue, reason: '«$palabra» sale partido o cortado');
      }
      expect(t.getTopLeft(find.text('Precio unitario')).dy,
          greaterThan(t.getTopLeft(find.text('Cantidad')).dy + 20));
    });

    testWidgets('en usuarios, con la letra al doble, se lee todo entero', (WidgetTester t) async {
      await _cargarLetra();
      await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
      await _ingresar(t, 'rafael', _contrasena);
      await _ventana(t, const Size(320, 568), 2);
      await t.pumpAndSettle();
      await abrir(t, find.byKey(const Key('menu-de-la-persona')));
      await abrir(t, find.text('Usuarios'));
      elTituloSeLee(t, 'Usuarios');

      for (final String texto in <String>[
        'Colaboradora',
        'Nombre de usuario',
        'Repita la contraseña',
      ]) {
        await t.scrollUntilVisible(find.text(texto), 100, scrollable: find.byType(Scrollable).first);
        expect(entero(t, find.text(texto)), isTrue, reason: '«$texto» sale partido o cortado');
      }
      await t.scrollUntilVisible(find.text('Al menos 8 caracteres'), -100,
          scrollable: find.byType(Scrollable).first);
      final RenderParagraph ayuda = t.renderObject<RenderParagraph>(find.descendant(
          of: find.text('Al menos 8 caracteres'), matching: find.byType(RichText)));
      expect(ayuda.didExceedMaxLines, isFalse);
    });

    testWidgets('en 320x568 con la letra al doble el título del cierre se lee entero',
        (WidgetTester t) async {
      await _entrarAlInicio(t);
      await _ventana(t, const Size(320, 568), 2);
      await t.pumpAndSettle();
      await t.ensureVisible(_bloque(Modulo.cierre));
      await t.tap(_bloque(Modulo.cierre));
      await t.pumpAndSettle();

      final RenderParagraph titulo = t.renderObject<RenderParagraph>(find.descendant(
          of: find.text('Cierre de caja'), matching: find.byType(RichText)));
      expect(titulo.getMaxIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(titulo.size.width + 0.5));
      expect(find.byKey(const Key('abrir-filtro')).hitTestable(), findsOneWidget);
    });

    testWidgets('el ingreso lleva el logotipo si cabe; con teclado o sin lugar, solo el nombre',
        (WidgetTester t) async {
      await _ventana(t, const Size(360, 800));
      await t.pumpWidget(AplicacionFerTeLoTrae(await _dependencias()));
      await t.pumpAndSettle();
      expect(find.byType(LogotipoRedondo), findsOneWidget);
      expect(find.text('Fer Te Lo Trae'), findsOneWidget);
      expect(t.getRect(find.byType(LogotipoRedondo)).bottom,
          lessThanOrEqualTo(t.getRect(find.text('Fer Te Lo Trae')).top));

      t.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      expect(find.byType(LogotipoRedondo), findsNothing);
      expect(find.text('Fer Te Lo Trae'), findsOneWidget);

      t.view.resetViewInsets();
      await _ventana(t, const Size(320, 568), 2);
      await t.pumpAndSettle();
      expect(find.byType(LogotipoRedondo), findsNothing);
      expect(find.text('Fer Te Lo Trae'), findsOneWidget);
    });

    testWidgets('la instalación lleva el mismo logotipo', (WidgetTester t) async {
      await _ventana(t, const Size(360, 800));
      await t.pumpWidget(AplicacionFerTeLoTrae(
          await _dependencias(conDispositivo: false, conUsuarios: false)));
      await t.pumpAndSettle();

      expect(find.byType(LogotipoRedondo), findsOneWidget);
    });

    testWidgets('en la factura, a 360 las etiquetas opcionales se leen enteras y de a dos',
        (WidgetTester t) async {
      await _ventana(t, const Size(360, 800));
      await _entrarAlInicio(t);
      await t.tap(_bloque(Modulo.facturar));
      await t.pumpAndSettle();

      for (final String cual in <String>['Talla', 'Color', 'Marca', 'Detalle']) {
        final RenderParagraph etiqueta = t.renderObject<RenderParagraph>(find.descendant(
            of: find.text('$cual (opcional)'), matching: find.byType(RichText)));
        expect(etiqueta.getMaxIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(etiqueta.size.width + 0.5),
            reason: '«$cual (opcional)» sale cortada');
      }
      expect(t.getTopLeft(find.text('Marca (opcional)')).dy,
          t.getTopLeft(find.text('Detalle (opcional)')).dy);
    });

    test('los bloques son los ocho del criterio de aceptación, cada uno con la acción que exige', () {
      expect(<(String, Accion)>[for (final Modulo m in Modulo.values) (m.nombre, m.accion)],
          <(String, Accion)>[
            ('Clientes', Accion.administrarClientes),
            ('Cuentas por cobrar', Accion.consultarCuentasPorCobrar),
            ('Cierre y reportes', Accion.consultarCierreYReportes),
            ('Bitácora', Accion.consultarBitacora),
            ('Sincronizar', Accion.sincronizarDispositivos),
            ('Respaldos', Accion.exportarRespaldo),
            ('Cotizar', Accion.emitirFacturaYCotizacion),
            ('Facturar', Accion.emitirFacturaYCotizacion),
          ]);
    });

    for (final (String quien, Rol rol) in <(String, Rol)>[
      ('rafael', Rol.propietario),
      ('gabriela', Rol.colaboradora),
    ]) {
      testWidgets('el candado de $quien es el de la matriz', (WidgetTester t) async {
        await _entrarAlInicio(t, quien: quien);

        for (final Modulo m in Modulo.values) {
          final bool cerrado = !const Autorizacion().puede(rol, m.accion);
          expect(
            find.descendant(of: _bloque(m), matching: find.byIcon(Icons.lock_outline)),
            cerrado ? findsOneWidget : findsNothing,
            reason: m.nombre,
          );
          expect(
            find.descendant(of: _bloque(m), matching: find.text('Del propietario')),
            cerrado ? findsOneWidget : findsNothing,
            reason: m.nombre,
          );
        }
      });
    }

    testWidgets('tocar un bloque cerrado lo dice, no abre y queda asentado',
        (WidgetTester t) async {
      await _entrarAlInicio(t, quien: 'gabriela');
      final BitacoraEnMemoria bitacora = _asientos as BitacoraEnMemoria;

      for (final Modulo m in <Modulo>[
        Modulo.cuentas,
        Modulo.cierre,
        Modulo.bitacora,
        Modulo.respaldos,
      ]) {
        final int antes = bitacora.asientos.length;
        await t.tap(_bloque(m));
        await t.pumpAndSettle();

        expect(find.text('«${m.nombre}» es del propietario.'), findsOneWidget);
        expect(find.byType(PantallaDeInicio), findsOneWidget);
        expect(bitacora.asientos, hasLength(antes + 1), reason: m.nombre);
      }
      expect(find.byType(PantallaDeRegistro), findsNothing);
      expect(find.byType(PantallaDeRespaldos), findsNothing);
      expect(find.byType(PantallaDeDeudores), findsNothing);
      expect(find.byType(PantallaDeCierreDeCaja), findsNothing);
    });

    testWidgets('el menú de la colaboradora muestra «Usuarios» con candado',
        (WidgetTester t) async {
      await _entrarAlInicio(t, quien: 'gabriela');
      await _abrirMenu(t);

      expect(find.text('Cerrar sesión'), findsOneWidget);
      for (final String opcion in <String>['Usuarios', 'Modo soporte']) {
        expect(
            find.descendant(
                of: find.ancestor(
                    of: find.text(opcion), matching: find.bySubtype<PopupMenuItem<Object>>()),
                matching: find.byIcon(Icons.lock_outline)),
            findsOneWidget,
            reason: opcion);
      }
      await _tocar(t, 'Usuarios');

      expect(find.byType(PantallaDeUsuarios), findsNothing);
      expect(find.text('«Usuarios» es del propietario.'), findsOneWidget);
    });

    testWidgets('en un teléfono, «Facturar» queda abajo y a la vista',
        (WidgetTester t) async {
      await _ventana(t, const Size(360, 776));
      await _entrarAlInicio(t);

      final Rect facturar = t.getRect(_bloque(Modulo.facturar));
      expect(facturar.top, greaterThan(776 * 0.65));
      expect(facturar.bottom, lessThanOrEqualTo(776));
      expect(find.bySemanticsLabel('Fer Te Lo Trae'), findsOneWidget);

      expect(t.getCenter(find.byKey(const Key('logotipo'))).dy,
          inInclusiveRange(t.getRect(_bloque(Modulo.clientes)).bottom - 10,
              t.getRect(_bloque(Modulo.cierre)).top + 10));
      _nadaCortado(t);
      await _todoSeToca(t);
    });

    for (final double ancho in <double>[600, 800, 1024, 1280]) {
      testWidgets('a $ancho de ancho se acomoda sin cortarse', (WidgetTester t) async {
        await _ventana(t, Size(ancho, 720));
        await _entrarAlInicio(t);

        _nadaCortado(t);
        await _todoSeToca(t);
        expect(t.takeException(), isNull);
        final bool cuatroColumnas =
            t.getRect(_bloque(Modulo.sincronizar)).top ==
                t.getRect(_bloque(Modulo.clientes)).top &&
            t.getRect(_bloque(Modulo.facturar)).top == t.getRect(_bloque(Modulo.clientes)).top;
        expect(cuatroColumnas, ancho >= 720);
        if (cuatroColumnas) {
          expect(t.getCenter(find.byKey(const Key('logotipo'))).dx, closeTo(ancho / 2, 1));

          expect(t.getRect(_bloque(Modulo.respaldos)).right - t.getRect(_bloque(Modulo.clientes)).left,
              lessThanOrEqualTo(1216));
        }
      });
    }

    for (final Size talla in const <Size>[Size(320, 568), Size(360, 640)]) {
      for (final bool aviso in <bool>[false, true]) {
        for (final String quien in <String>['rafael', 'gabriela']) {
          testWidgets(
              'en ${talla.width.toInt()}x${talla.height.toInt()} con la letra al doble, '
              '${aviso ? 'con' : 'sin'} aviso y entrando $quien, nada se corta',
              (WidgetTester t) async {
            await _ventana(t, talla, 2);
            await _entrarAlInicio(t, quien: quien, aviso: aviso);

            _nadaCortado(t);
            await _todoSeToca(t);
            expect(t.takeException(), isNull);
          });
        }
      }
    }

    testWidgets('a 800 de ancho, lo cerrado tampoco parte ninguna palabra',
        (WidgetTester t) async {
      await _ventana(t, const Size(800, 600));
      await _entrarAlInicio(t, quien: 'gabriela');

      _nadaCortado(t);
      await _todoSeToca(t);
    });

    testWidgets('en la computadora, con el aviso, los ocho siguen a la vista',
        (WidgetTester t) async {
      await _ventana(t, const Size(1280, 768));
      await _entrarAlInicio(t, aviso: true);

      expect(t.getRect(find.text('Conviene sincronizar primero')).bottom,
          lessThan(t.getRect(_bloque(Modulo.clientes)).top));
      for (final Modulo m in Modulo.values) {
        expect(t.getRect(_bloque(m)).bottom, lessThanOrEqualTo(768), reason: m.nombre);
      }
      expect(t.getCenter(_bloque(Modulo.facturar)).dx,
          lessThan(t.getCenter(_bloque(Modulo.cotizar)).dx));
    });

    testWidgets('en una ventana de 600 los bloques quedan centrados',
        (WidgetTester t) async {
      await _ventana(t, const Size(600, 800));
      await _entrarAlInicio(t);

      expect(t.getCenter(find.byKey(const Key('logotipo'))).dx, closeTo(300, 1));
      expect(t.getRect(_bloque(Modulo.clientes)).left,
          closeTo(600 - t.getRect(_bloque(Modulo.cuentas)).right, 1));
    });

    testWidgets('en un teléfono alto con la letra grande, pasa a filas sin cortar nada',
        (WidgetTester t) async {
      await _ventana(t, const Size(360, 900), 1.6);
      await _entrarAlInicio(t, quien: 'gabriela');

      expect(find.byKey(const Key('logotipo')), findsNothing);
      _nadaCortado(t);
      await _todoSeToca(t);
      expect(t.takeException(), isNull);
    });

    testWidgets('el aviso de sincronizar queda arriba de los bloques, sin logotipo',
        (WidgetTester t) async {
      await _ventana(t, const Size(360, 776));
      await _entrarAlInicio(t, aviso: true);

      expect(t.getRect(find.text('Conviene sincronizar primero')).bottom,
          lessThan(t.getRect(_bloque(Modulo.clientes)).top));
      expect(find.byKey(const Key('logotipo')), findsNothing);
      _nadaCortado(t);
      await _todoSeToca(t);
    });

    testWidgets('un lector de pantalla oye cada bloque, si está cerrado y por qué',
        (WidgetTester t) async {
      final SemanticsHandle lector = t.ensureSemantics();
      await _entrarAlInicio(t, quien: 'gabriela');

      for (final Modulo m in Modulo.values) {
        final SemanticsData datos = t.getSemantics(_bloque(m)).getSemanticsData();
        expect(datos.label, contains(m.nombre));
        expect(datos.hasAction(SemanticsAction.tap), isTrue, reason: m.nombre);
        expect(datos.flagsCollection.isButton, isTrue, reason: m.nombre);
        final bool cerrado = !const Autorizacion().puede(Rol.colaboradora, m.accion);
        expect(datos.label.contains('Bloqueado'), cerrado, reason: datos.label);
        expect(datos.label.contains('Del propietario'), cerrado, reason: datos.label);
        if (m.consulta != null) {
          expect(t.getSemantics(_consulta(m)).label, contains(m.consulta));
        }
      }
      expect(find.bySemanticsLabel('Menú de Gabriela'), findsOneWidget);
      lector.dispose();
    });
  });
}
