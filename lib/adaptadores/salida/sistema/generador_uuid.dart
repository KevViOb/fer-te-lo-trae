import 'package:uuid/uuid.dart';

import '../../../nucleo/aplicacion/puertos/salida/generador_identificadores.dart';

/// UUID versión 4.
class GeneradorUuid implements GeneradorIdentificadores {
  GeneradorUuid();

  final Uuid _uuid = const Uuid();

  @override
  String nuevo() => _uuid.v4();
}
