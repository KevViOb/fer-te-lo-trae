import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';

import '../../../nucleo/aplicacion/puertos/salida/compartidor_de_archivo.dart';

/// Entrega el PDF al sistema operativo, sobre `printing 5.15.0`.
class CompartidorSobrePrinting implements CompartidorDeArchivo {
  const CompartidorSobrePrinting({this.temporal});

  /// Dónde deja Windows la copia que abre.
  final Directory? temporal;

  @override
  Future<bool> compartirPdf(Uint8List bytes, String nombre) async => Printing.sharePdf(
        bytes: bytes,
        filename: defaultTargetPlatform == TargetPlatform.windows ? _libre(nombre) : nombre,
      );

  /// [nombre], o «F-8001 (2).pdf» y así si la copia anterior sigue abierta.
  String _libre(String nombre) {
    final String sinExtension = nombre.substring(0, nombre.length - '.pdf'.length);
    for (int vez = 1; vez <= 99; vez++) {
      final String este = vez == 1 ? nombre : '$sinExtension ($vez).pdf';
      final File copia =
          File('${(temporal ?? Directory.systemTemp).path}${Platform.pathSeparator}$este');
      try {
        if (copia.existsSync()) {
          copia.deleteSync();
        }
        return este;
      } on FileSystemException {
        continue;
      }
    }
    throw FileSystemException('Todas las copias están abiertas', nombre);
  }
}
