import 'package:cryptography/dart.dart';

import '../../../nucleo/aplicacion/puertos/salida/calculador_de_huella.dart';

/// SHA-256 sobre `cryptography`, con la variante escrita en Dart porque es la que no espera.
class HuellaSha256 implements CalculadorDeHuella {
  const HuellaSha256();

  @override
  List<int> sha256(List<int> bytes) => const DartSha256().hashSync(bytes).bytes;
}
