import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../seguridad/autenticacion.dart';
import '../../seguridad/usuario.dart';
import '../puertos/salida/almacen_de_copias.dart';
import '../puertos/salida/base_apartada.dart';
import '../puertos/salida/contenido_de_respaldo.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/propietario_en_la_copia.dart';
import '../puertos/salida/reloj.dart';
import 'fecha_de_respaldo.dart';

/// La contraseña no es la del propietario de esa copia.
final class ContrasenaDeLaCopiaIncorrecta implements Exception {
  const ContrasenaDeLaCopiaIncorrecta();
}

/// Demasiados intentos seguidos.
final class EsperaPorIntentos implements Exception {
  const EsperaPorIntentos(this.hasta);

  final DateTime hasta;
}

/// La copia no trae propietario.
final class CopiaSinPropietario implements Exception {
  const CopiaSinPropietario();
}

/// Ya hay una recuperación en curso.
final class RecuperacionEnCurso implements Exception {
  const RecuperacionEnCurso();
}

/// Qué hacer cuando la base no abre.
class RecuperarBaseDanada {
  RecuperarBaseDanada({
    required AlmacenDeCopias copias,
    required RecuperacionDeLaBase recuperacion,
    required PropietarioEnLaCopia propietario,
    required Autenticacion autenticacion,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _copias = copias,
        _recuperacion = recuperacion,
        _propietario = propietario,
        _autenticacion = autenticacion,
        _reloj = reloj,
        _identificadores = identificadores;

  final AlmacenDeCopias _copias;
  final RecuperacionDeLaBase _recuperacion;
  final PropietarioEnLaCopia _propietario;
  final Autenticacion _autenticacion;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  int _fallos = 0;
  DateTime? _esperarHasta;
  bool _enCurso = false;

  /// La más nueva primero, y las que no se dejan leer al final.
  Future<List<CopiaGuardada>> copias() async {
    final List<CopiaGuardada> todas = await _copias.listar();
    return <CopiaGuardada>[
      ...todas.where((CopiaGuardada c) => c.esquema != null),
      ...todas.where((CopiaGuardada c) => c.esquema == null),
    ];
  }

  /// Lanza [RecuperacionEnCurso], [EsperaPorIntentos], [ContrasenaDeLaCopiaIncorrecta],
  /// [CopiaSinPropietario], un [RespaldoRechazado] si la copia no sirve, o lo que lance la
  /// recuperación.
  Future<void> usarCopia(CopiaGuardada copia, String contrasena) =>
      _deAUna(() => _usar(copia, contrasena));

  Future<void> _deAUna(Future<void> Function() que) async {
    if (_enCurso) {
      throw const RecuperacionEnCurso();
    }
    _enCurso = true;
    try {
      await que();
    } finally {
      _enCurso = false;
    }
  }

  Future<void> _usar(CopiaGuardada copia, String contrasena) async {
    final DateTime ahora = _reloj.momentoActual;
    if (Autenticacion.enEspera(_esperarHasta, ahora)) {
      throw EsperaPorIntentos(_esperarHasta!);
    }
    final ContenidoDeRespaldo contenido = await _copias.leer(copia);
    final Usuario? dueno = _propietario.de(contenido);
    if (dueno == null) {
      throw const CopiaSinPropietario();
    }
    if (!await _autenticacion.credencialCoincide(dueno.credencial, contrasena)) {
      _fallos++;
      final Duration espera = Autenticacion.esperaPara(_fallos);
      _esperarHasta = espera == Duration.zero ? null : ahora.add(espera);
      throw const ContrasenaDeLaCopiaIncorrecta();
    }
    _fallos = 0;
    _esperarHasta = null;
    await _recuperacion.reemplazarPor(
      contenido,
      asiento: AsientoBitacora(
        id: _identificadores.nuevo(),
        momento: _reloj.momentoActual,
        tipo: AsientoDeRespaldo.baseRecuperada,
        detalle: 'Se recuperó la información con la copia del '
            '${fechaDeRespaldo(contenido.momento)}',
        idAutor: dueno.id,
      ),
    );
  }

  /// Aparta la dañada, para seguir como instalación nueva y restaurar un archivo.
  Future<void> apartar() => _deAUna(_recuperacion.apartar);
}
