import '../descuento/descuento.dart';
import '../descuento/descuento_excesivo.dart';
import '../linea/linea_documento.dart';
import '../linea/suma_de_lineas.dart';
import '../valor/colones.dart';
import 'documento.dart';

/// Se intentó poner por segunda vez una línea que el documento admite una sola.
class LineaNoRepetible implements Exception {
  const LineaNoRepetible(this.motivo);

  final String motivo;

  @override
  String toString() => 'LineaNoRepetible: $motivo';
}

/// El documento que se está armando en pantalla, antes de que exista.
abstract class BorradorDeDocumento {
  final List<LineaDocumento> _lineas = <LineaDocumento>[];

  /// A qué cliente se le vende, si es que se eligió uno.
  String? clienteId;

  List<LineaDocumento> get lineas => List<LineaDocumento>.unmodifiable(_lineas);

  Colones get subtotal => _lineas.subtotal;

  /// Lo que se le rebaja al total del documento.
  Descuento _descuentoTotal = const SinDescuento();

  Descuento get descuentoTotal => _descuentoTotal;

  /// Cambiar el descuento del total avisa que el documento cambió, igual que tocar una línea.
  set descuentoTotal(Descuento nuevo) {
    _descuentoTotal = nuevo;
    alCambiarElDocumento();
  }

  /// Cuánto se rebaja del total, sobre el subtotal ya neto de los descuentos de línea.
  Colones get montoDescuentoTotal => _descuentoTotal.montoSobre(subtotal);

  /// Lo que el cliente paga.
  Colones get total => subtotal - montoDescuentoTotal;

  /// Los descuentos que se pasan del 40 % de su base, en los dos niveles.
  List<DescuentoExcesivo> get descuentosExcesivos =>
      descuentosExcesivosDe(lineas: lineas, descuentoTotal: _descuentoTotal);

  /// Si hay al menos un artículo o servicio.
  bool get esEmisible => _lineas.any((LineaDocumento linea) => linea.esLineaDeVenta);

  /// Aviso de que el contenido del documento cambió.
  void alCambiarElDocumento() {}

  /// Agrega una línea al final y la numera.
  void agregar(LineaDocumento linea) {
    if (!linea.admiteCantidadMultiple &&
        _lineas.any((LineaDocumento puesta) => puesta.tipoPersistido == linea.tipoPersistido)) {
      throw LineaNoRepetible(
        'Ya hay una línea de ${linea.etiqueta.toLowerCase()} en este documento, '
        'y es única por documento.',
      );
    }
    if (!_lineas.followedBy(<LineaDocumento>[linea]).cabenEnUnDocumento) {
      throw ImporteExcesivo(
        'El documento no puede sumar más de ${Colones.de(Colones.tope).presentado}',
      );
    }
    _lineas.add(linea);
    _renumerar();
    alCambiarElDocumento();
  }

  /// Quita la línea que ocupa [orden] y renumera las de atrás.
  void quitar(int orden) {
    _lineas.removeWhere((LineaDocumento linea) => linea.orden == orden);
    _renumerar();
    alCambiarElDocumento();
  }

  /// Le pone [descuento] a la línea que ocupa [orden].
  void aplicarDescuento(int orden, Descuento descuento) {
    for (int i = 0; i < _lineas.length; i++) {
      if (_lineas[i].orden == orden) {
        _lineas[i] = _lineas[i].conDescuento(descuento);
        alCambiarElDocumento();
        return;
      }
    }
  }

  /// Lanza [DocumentoSinLineas] si todavía no se puede emitir.
  void exigirEmisible() {
    if (!esEmisible) {
      throw const DocumentoSinLineas(motivoSinLineas);
    }
  }

  void _renumerar() {
    for (int i = 0; i < _lineas.length; i++) {
      _lineas[i] = _lineas[i].conOrden(i + 1);
    }
  }
}
