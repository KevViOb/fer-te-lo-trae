part of 'guardia_de_soporte.dart';

/// Lo que puede pasar al escribir el código de soporte.
sealed class ResultadoDeSoporte {
  const ResultadoDeSoporte();
}

final class EntroSoporte extends ResultadoDeSoporte {
  const EntroSoporte._(this.sesion);

  final Sesion sesion;
}

final class CodigoIncorrecto extends ResultadoDeSoporte {
  const CodigoIncorrecto();
}

/// Hubo demasiados intentos y hay que esperar.
final class SoporteEnEspera extends ResultadoDeSoporte {
  const SoporteEnEspera(this.restante);

  final Duration restante;
}

/// No está activo, o acaba de dejar de estarlo.
final class SoporteApagado extends ResultadoDeSoporte {
  const SoporteApagado();
}

/// Entrar con el código que dio el propietario.
class EntrarComoSoporte {
  const EntrarComoSoporte({
    required GuardiaDeSoporte guardia,
    required Autenticacion autenticacion,
  })  : _guardia = guardia,
        _autenticacion = autenticacion;

  final GuardiaDeSoporte _guardia;
  final Autenticacion _autenticacion;

  /// [escrito] llega como lo escribió la persona, con guion o sin él.
  Future<ResultadoDeSoporte> ejecutar(String escrito) async {
    while (true) {
      try {
        return await _probar(CodigoDeSoporte.normalizar(escrito));
      } on ModoSoporteQueCambio {
        // Un fallo acá no cambia el resultado.
      }
    }
  }

  Future<ResultadoDeSoporte> _probar(String codigo) async {
    final ModoSoporte? modo = await _guardia.vigente();
    if (modo == null) {
      return const SoporteApagado();
    }
    final DateTime ahora = _guardia._reloj.momentoActual;
    final DateTime? hasta = modo.bloqueadoHasta;
    if (hasta != null && Autenticacion.enEspera(hasta, ahora)) {
      await _guardia._asentar(
          AsientoDeSoporte.codigoFallido, 'Intento durante la espera por intentos fallidos');
      return SoporteEnEspera(hasta.difference(ahora));
    }

    final bool coincide = await _autenticacion.credencialCoincide(modo.credencial, codigo);
    final int fallos = coincide ? 0 : modo.intentosFallidos + 1;
    final Duration espera = Autenticacion.esperaPara(fallos);
    await _guardia._ejecutor.en((UnidadDeTrabajo uow) async {
      await _guardia._repositorio.anotarIntentos(
        modo,
        uow,
        intentosFallidos: fallos,
        bloqueadoHasta: espera == Duration.zero ? null : ahora.add(espera),
      );
      if (coincide) {
        await _guardia._asentar(AsientoDeSoporte.entrada, 'Entró con el código de soporte',
            idAutor: PersonaDelNegocio.soporte.id, uow: uow);
      } else {
        await _guardia._asentar(AsientoDeSoporte.codigoFallido,
            conLasSeguidas('Código de soporte incorrecto', fallos),
            uow: uow);
      }
    });
    if (!coincide) {
      return const CodigoIncorrecto();
    }
    _guardia._entroCon = modo.credencial.hash;
    return EntroSoporte._(
      Sesion(
        idUsuario: PersonaDelNegocio.soporte.id,
        nombre: 'Soporte',
        rol: PersonaDelNegocio.soporte.rol,
      ),
    );
  }
}
