import 'dart:typed_data';

import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/caja/periodo.dart';
import '../../dominio/caja/venta_exportada.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/guardador_de_archivo.dart';
import '../puertos/salida/hoja_de_ventas.dart';
import '../puertos/salida/registro_de_ventas.dart';
import '../puertos/salida/reloj.dart';

/// El archivo se llegó a pedir guardar y no quedó.
final class GuardadoFallido implements Exception {
  const GuardadoFallido();
}

/// Sacar las ventas de un período a un archivo de Excel.
class ExportarVentas {
  const ExportarVentas({
    required RegistroDeVentas registro,
    required HojaDeVentas hoja,
    required GuardadorDeArchivo guardador,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _registro = registro,
        _hoja = hoja,
        _guardador = guardador,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores;

  final RegistroDeVentas _registro;
  final HojaDeVentas _hoja;
  final GuardadorDeArchivo _guardador;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Dice el período y no lleva nombres de clientes.
  static String nombreDelArchivo(Periodo periodo) =>
      'ventas-${periodo.desde.texto}-a-${periodo.hasta.texto}.xlsx';

  /// El [permiso] se pide en cada exportación; el del cierre no sirve.
  Future<ResultadoDeGuardado> ejecutar({
    required PermisoSensible permiso,
    required String idUsuario,
    required Periodo periodo,
  }) async {
    permiso.exigirPara(Accion.exportarVentas, idUsuario);

    final List<VentaExportada> ventas = await _registro.del(periodo);
    final Uint8List archivo = await _hoja.armar(ventas);
    final String cuales = 'ventas del ${periodo.desde.texto} al ${periodo.hasta.texto}';

    await _asentar(
      AsientoDeExportacion.ventasExportadas,
      'Exportación de las $cuales (${ventas.length} facturas)',
      idUsuario,
    );

    final ResultadoDeGuardado resultado;
    try {
      resultado = await _guardador.guardar(archivo, nombreDelArchivo(periodo));
    } catch (_) {
      try {
        await _asentar(AsientoDeExportacion.exportacionSinGuardar,
            'El guardado de las $cuales falló', idUsuario);
      } catch (_) {
        // Un fallo acá no cambia el resultado.
      }
      throw const GuardadoFallido();
    }

    if (resultado == ResultadoDeGuardado.cancelado) {
      await _asentar(AsientoDeExportacion.exportacionSinGuardar,
          'Se canceló el guardado de las $cuales', idUsuario);
    }
    return resultado;
  }

  Future<void> _asentar(String tipo, String detalle, String idAutor) => _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: _reloj.momentoActual,
          tipo: tipo,
          detalle: detalle,
          idAutor: idAutor,
        ),
      );
}
