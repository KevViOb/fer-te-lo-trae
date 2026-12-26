import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/numeracion/dispositivo.dart';
import '../../dominio/numeracion/numero_de_documento.dart';
import '../../dominio/numeracion/resultado_de_numeracion.dart';
import '../../dominio/numeracion/serie_de_numeracion.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_dispositivo.dart';
import '../puertos/salida/secuencia_de_documentos.dart';
import '../puertos/salida/transacciones.dart';

sealed class ResultadoDeAjuste {
  const ResultadoDeAjuste();
}

final class NumeroAjustado extends ResultadoDeAjuste {
  const NumeroAjustado();
}

/// Se saltarían más de cien números.
final class HayQueConfirmar extends ResultadoDeAjuste {
  const HayQueConfirmar(this.salto);

  final int salto;
}

/// El número ya está contado.
final class NumeroYaEntregado extends ResultadoDeAjuste {
  const NumeroYaEntregado(this.ultimo);

  final int ultimo;
}

/// Lo que se probó dentro de la transacción no queda escrito.
final class _SinCambios implements Exception {
  const _SinCambios(this.resultado);

  final ResultadoDeAjuste resultado;
}

/// Poner el último número ya entregado, después de restaurar, para no repetirlo.
class AjustarNumeracion {
  const AjustarNumeracion({
    required RepositorioDispositivo dispositivos,
    required SecuenciaDeDocumentos secuencias,
    required EjecutorDeTransacciones ejecutor,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _dispositivos = dispositivos,
        _secuencias = secuencias,
        _ejecutor = ejecutor,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioDispositivo _dispositivos;
  final SecuenciaDeDocumentos _secuencias;
  final EjecutorDeTransacciones _ejecutor;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Desde cuántos números de salto se pide confirmación.
  static const int saltoSinConfirmar = 100;

  /// Lanza [NumeroFueraDelTramo] si no es del tramo de este equipo.
  Future<ResultadoDeAjuste> ejecutar({
    required PermisoSensible permiso,
    required String idUsuario,
    required SerieDeNumeracion serie,
    required int numero,
    bool confirmado = false,
  }) async {
    permiso.exigirPara(Accion.restaurarRespaldo, idUsuario);

    final Dispositivo? equipo = await _dispositivos.registrado();
    if (equipo == null) {
      throw const DispositivoNoRegistrado();
    }
    if (!equipo.bloque.contiene(numero)) {
      throw const NumeroFueraDelTramo();
    }

    try {
      await _ejecutor.en((UnidadDeTrabajo uow) async {
        final int siguiente = switch (await _secuencias.siguiente(serie, uow)) {
          NumeroAsignado(numero: final NumeroDeDocumento dado) => dado.valor,
          TramoAgotadoDelTodo() => equipo.bloque.hasta + 1,
        };
        if (numero < siguiente) {
          throw _SinCambios(NumeroYaEntregado(siguiente - 1));
        }
        final int salto = numero - siguiente + 1;
        if (salto > saltoSinConfirmar && !confirmado) {
          throw _SinCambios(HayQueConfirmar(salto));
        }
        await _secuencias.adelantarHasta(serie, numero, uow);
        final String presentado = NumeroDeDocumento(serie: serie, valor: numero).presentado;
        await _bitacora.asentar(
          AsientoBitacora(
            id: _identificadores.nuevo(),
            momento: _reloj.momentoActual,
            tipo: AsientoDeRespaldo.numeracionAjustada,
            detalle: 'Se puso $presentado como último número entregado',
            idAutor: idUsuario,
          ),
          uow: uow,
        );
      });
    } on _SinCambios catch (sin) {
      return sin.resultado;
    }
    return const NumeroAjustado();
  }
}
