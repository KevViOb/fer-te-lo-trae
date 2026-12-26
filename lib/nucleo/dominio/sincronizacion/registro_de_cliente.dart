import 'dart:convert';

import '../cliente/cliente.dart';
import 'lector_de_mapa.dart';
import 'registro.dart';

/// Los datos de un cliente que se pueden corregir.
enum CampoDeCliente { nombre, whatsapp, correo }

/// Un cliente, con cuándo se corrigió por última vez.
class RegistroDeCliente extends RegistroConVersiones {
  /// Limpia los textos como `Cliente`.
  RegistroDeCliente({
    required this.id,
    required this.codigo,
    required String nombre,
    required String? whatsapp,
    required String? correo,
    required this.creadoEn,
    this.modificadoEn,
    Iterable<int> versionesPrevias = const <int>[],
  })  : nombre = Cliente.exigirNombre(nombre),
        whatsapp = _opcional(whatsapp),
        correo = _opcional(correo),
        versionesPrevias =
            RegistroConVersiones.previas(versionesPrevias, sin: modificadoEn ?? creadoEn);

  factory RegistroDeCliente.desdeMapa(LectorDeMapa mapa) => RegistroDeCliente(
        id: mapa.identificador('id'),
        codigo: mapa.entero('codigo'),
        nombre: mapa.texto('nombre'),
        whatsapp: mapa.textoONulo('whatsapp'),
        correo: mapa.textoONulo('correo'),
        creadoEn: mapa.marca('creadoEn'),
        modificadoEn: mapa.enteroONulo('modificadoEn'),
        versionesPrevias: mapa.enteros('versionesPrevias'),
      );

  @override
  final String id;

  final int codigo;
  final String nombre;
  final String? whatsapp;
  final String? correo;
  final int creadoEn;

  /// Nulo si nunca se corrigió, o si fue antes de la versión 17 del esquema.
  final int? modificadoEn;

  @override
  final List<int> versionesPrevias;

  @override
  int get marca => modificadoEn ?? creadoEn;

  /// La misma limpieza que el nombre, y en blanco es no haberlo escrito.
  static String? _opcional(String? valor) {
    if (valor == null) {
      return null;
    }
    try {
      return Cliente.exigirNombre(valor);
    } on NombreDeClienteVacio {
      return null;
    }
  }

  @override
  TipoDeRegistro get tipo => TipoDeRegistro.cliente;

  Map<String, Object?> _datos() => <String, Object?>{
        'tipo': tipo.clave,
        'id': id,
        'codigo': codigo,
        'nombre': nombre,
        'whatsapp': whatsapp,
        'correo': correo,
        'creadoEn': creadoEn,
        'modificadoEn': modificadoEn,
      };

  /// La versión vigente, sin las que reemplazó.
  late final String datos = jsonEncode(_datos());

  @override
  Map<String, Object?> aMapa() => <String, Object?>{
        ..._datos(),
        'versionesPrevias': versionesPrevias,
      };
}
