import '../../dominio/linea/articulo_escrito.dart';
import '../../dominio/linea/buscador_de_articulos.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/articulos_escritos.dart';
import '../puertos/salida/trabajo_aparte.dart';

/// Lo ya vendido, listo para buscar al escribir una línea.
class ConsultarArticulosEscritos {
  const ConsultarArticulosEscritos(this._articulos, this._aparte);

  final ArticulosEscritos _articulos;
  final TrabajoAparte _aparte;

  Future<BuscadorDeArticulos> ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
  }) async {
    permiso.exigirPara(Accion.emitirFacturaYCotizacion, idUsuario);

    return _armar(_aparte, await _articulos.vendidos());
  }

  /// Estática para que al otro hilo solo viaje la lista.
  static Future<BuscadorDeArticulos> _armar(
    TrabajoAparte aparte,
    List<ArticuloEscrito> vendidos,
  ) =>
      aparte.hacer(() => BuscadorDeArticulos(vendidos));
}
