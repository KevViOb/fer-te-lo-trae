import 'bloque_de_numeracion.dart';
import 'equipo_del_negocio.dart';

class Dispositivo {
  const Dispositivo({
    required this.id,
    required this.equipo,
    required this.bloque,
  });

  /// Recién instalado.
  factory Dispositivo.recienInstalado({
    required String id,
    required EquipoDelNegocio equipo,
  }) =>
      Dispositivo(id: id, equipo: equipo, bloque: equipo.bloque);

  /// UUID, como toda clave primaria.
  final String id;

  final EquipoDelNegocio equipo;

  /// El tramo vigente, leído de la base y no derivado de [equipo].
  final BloqueDeNumeracion bloque;
}
