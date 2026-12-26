import '../../../dominio/numeracion/bloque_de_numeracion.dart';
import '../../../dominio/numeracion/equipo_del_negocio.dart';

/// Lo que hay en la base de un equipo en un momento, fila por fila.
final class ContenidoDeRespaldo {
  const ContenidoDeRespaldo({
    required this.esquema,
    required this.equipo,
    required this.tramo,
    required this.momento,
    required this.conAcceso,
    required this.tablas,
  });

  /// Con qué versión del esquema se escribieron las filas.
  final int esquema;

  /// De qué equipo salió.
  final EquipoDelNegocio? equipo;

  /// El tramo que tenía guardado, que puede estar ampliado a mano.
  final BloqueDeNumeracion? tramo;

  final DateTime momento;

  /// Si lleva los usuarios y la contraseña de recuperación.
  final bool conAcceso;

  /// Las filas de cada tabla.
  final Map<String, List<Map<String, Object?>>> tablas;

  Map<String, int> get filasPorTabla => <String, int>{
        for (final MapEntry<String, List<Map<String, Object?>>> tabla in tablas.entries)
          tabla.key: tabla.value.length,
      };
}

/// Por qué no se puede usar un respaldo.
sealed class RespaldoRechazado implements Exception {
  const RespaldoRechazado();
}

/// Está cortado, alterado, o lo que trae no se sostiene.
final class RespaldoDanado extends RespaldoRechazado {
  const RespaldoDanado();
}

/// No lo hizo esta aplicación.
final class NoEsUnRespaldo extends RespaldoRechazado {
  const NoEsUnRespaldo();
}

/// Está entero, y la contraseña no es la suya.
final class ContrasenaDeOtroRespaldo extends RespaldoRechazado {
  const ContrasenaDeOtroRespaldo();
}

/// Lo hizo una versión más nueva de la aplicación.
final class RespaldoMasNuevo extends RespaldoRechazado {
  const RespaldoMasNuevo();
}

/// Pasa de los topes que protegen la memoria del equipo.
final class RespaldoDemasiadoGrande extends RespaldoRechazado {
  const RespaldoDemasiadoGrande();
}
