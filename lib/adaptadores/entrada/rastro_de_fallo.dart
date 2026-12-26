import 'package:flutter/foundation.dart';

/// Deja en el registro del sistema que algo falló, con el tipo del error y nada más.
void dejarRastro(String que, Object error) => debugPrint('$que: ${error.runtimeType}');
