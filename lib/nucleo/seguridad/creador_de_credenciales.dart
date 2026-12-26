import '../aplicacion/puertos/salida/derivador_de_clave.dart';
import 'credencial.dart';
import 'politica_contrasena.dart';

/// Convierte una contraseña nueva en lo que se guarda.
class CreadorDeCredenciales {
  const CreadorDeCredenciales({
    required DerivadorDeClave derivador,
    required List<int> Function(int) generarSal,
  })  : _derivador = derivador,
        _generarSal = generarSal;

  final DerivadorDeClave _derivador;
  final List<int> Function(int) _generarSal;

  /// Deriva [contrasena] tal cual llega.
  Future<Credencial> desde(String contrasena) async {
    final List<int> sal = _generarSal(PoliticaContrasena.bytesDeSal);
    return Credencial(
      parametros: PoliticaContrasena.vigentes,
      sal: sal,
      hash: await _derivador.derivar(
        contrasena: contrasena,
        sal: sal,
        parametros: PoliticaContrasena.vigentes,
      ),
    );
  }
}
