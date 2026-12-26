import '../numeracion/equipo_del_negocio.dart';
import 'lector_de_mapa.dart';
import 'registro.dart';

/// Un renglón de la bitácora.
class RegistroDeAsiento extends Registro {
  RegistroDeAsiento({
    required this.id,
    required this.momento,
    required this.tipoDeAsiento,
    required this.detalle,
    required this.idAutor,
    required this.valorAnterior,
    required this.valorNuevo,
    required this.equipo,
  });

  factory RegistroDeAsiento.desdeMapa(LectorDeMapa mapa) => RegistroDeAsiento(
        id: mapa.identificador('id'),
        momento: mapa.marca('momento'),
        tipoDeAsiento: mapa.texto('tipoDeAsiento'),
        detalle: mapa.texto('detalle', tope: TipoDeRegistro.asiento.tope),
        idAutor: mapa.identificadorONulo('idAutor'),
        valorAnterior: mapa.textoONulo('valorAnterior', tope: TipoDeRegistro.asiento.tope),
        valorNuevo: mapa.textoONulo('valorNuevo', tope: TipoDeRegistro.asiento.tope),
        equipo: _equipoDe(mapa.textoONulo('equipo')),
      );

  /// Solo una de las tres claves.
  static EquipoDelNegocio? _equipoDe(String? clave) =>
      clave == null ? null : EquipoDelNegocio.desdeClave(clave);

  static const String _deSincronizacion = 'sincronizacion.';

  /// Si un asiento de ese tipo se le manda al otro equipo.
  static bool viaja(String tipoDeAsiento) => !tipoDeAsiento.startsWith(_deSincronizacion);

  @override
  final String id;

  final int momento;
  final String tipoDeAsiento;
  final String detalle;
  final String? idAutor;
  final String? valorAnterior;
  final String? valorNuevo;

  /// En qué equipo pasó, o nulo si no se guardó.
  final EquipoDelNegocio? equipo;

  @override
  TipoDeRegistro get tipo => TipoDeRegistro.asiento;

  @override
  Map<String, Object?> aMapa() => <String, Object?>{
        'tipo': tipo.clave,
        'id': id,
        'momento': momento,
        'tipoDeAsiento': tipoDeAsiento,
        'detalle': detalle,
        'idAutor': idAutor,
        'valorAnterior': valorAnterior,
        'valorNuevo': valorNuevo,
        'equipo': equipo?.clave,
      };
}
