import 'bloque_de_numeracion.dart';

/// Los tres equipos del negocio y el tramo que le corresponde a cada uno.
enum EquipoDelNegocio {
  celularRafael(
    clave: 'celular_rafael',
    nombre: 'Celular de Rafael',
    bloque: BloqueDeNumeracion(desde: 1, hasta: 4999),
  ),
  celularGabriela(
    clave: 'celular_gabriela',
    nombre: 'Celular de Gabriela',
    bloque: BloqueDeNumeracion(desde: 5000, hasta: 7999),
  ),
  computadora(
    clave: 'computadora',
    nombre: 'Computadora',
    bloque: BloqueDeNumeracion(desde: 8000, hasta: 9999),
  );

  const EquipoDelNegocio({
    required this.clave,
    required this.nombre,
    required this.bloque,
  });

  /// Cómo se guarda en la base.
  final String clave;

  /// Lo que se lee en la pantalla de instalación.
  final String nombre;

  /// El tramo con el que nace este equipo.
  final BloqueDeNumeracion bloque;

  /// Falla con la clave adentro del mensaje.
  static EquipoDelNegocio desdeClave(String clave) => EquipoDelNegocio.values.firstWhere(
        (EquipoDelNegocio e) => e.clave == clave,
        orElse: () => throw ArgumentError.value(
          clave,
          'clave',
          'No corresponde a ningún equipo del negocio conocido',
        ),
      );
}
