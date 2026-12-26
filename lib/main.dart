import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'composicion/arranque.dart';
import 'composicion/componer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await _arranque());
}

/// Lo que hace falta antes de tener una base.
Future<ArranqueFerTeLoTrae> _arranque() async {
  final Directory carpeta = await getApplicationSupportDirectory();
  final DatabaseFactory fabrica;
  if (defaultTargetPlatform == TargetPlatform.android) {
    fabrica = sqflite.databaseFactory;
  } else {
    sqfliteFfiInit();
    fabrica = databaseFactoryFfi;
  }
  return componerArranque(carpeta: carpeta, fabrica: fabrica);
}
