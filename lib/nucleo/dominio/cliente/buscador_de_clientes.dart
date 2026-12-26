import '../valor/texto_plegado.dart';
import 'cliente.dart';

/// Con qué coincide lo que se escribe para encontrar a un cliente.
class BuscadorDeClientes {
  BuscadorDeClientes(List<Cliente> clientes) : this._(_ordenados(clientes));

  BuscadorDeClientes._(this._plegados)
      : todos = List<Cliente>.unmodifiable(_plegados.map((_Plegado p) => p.cliente));

  final List<_Plegado> _plegados;

  /// Todos, por nombre, y por código si dos se llaman igual.
  final List<Cliente> todos;

  static final RegExp _soloNumeroYSeparadores = RegExp(r'^[\d\s\-+().]*$');
  static final RegExp _digito = RegExp(r'\d');
  static final RegExp _noDigito = RegExp(r'\D');
  static final RegExp _soloSeparadores = RegExp(r'^[\s\-+().]*$');

  /// El 506 escrito como prefijo del país.
  static final RegExp _prefijoMarcado =
      RegExp(r'^\s*(\+\s*506|\(\s*(?:\+\s*)?506\s*\)|00506)');
  static final RegExp _espacios = RegExp(r'\s+');

  /// Falso con nada escrito, solo separadores o solo el prefijo del país.
  static bool hayQueBuscar(String texto) =>
      !_soloSeparadores.hasMatch(texto.replaceFirst(_prefijoMarcado, ''));

  /// Dígitos, con o sin los separadores con que se anota un teléfono, y ningún otro carácter.
  static bool esNumero(String texto) =>
      _soloNumeroYSeparadores.hasMatch(texto) && _digito.hasMatch(texto);

  /// Los que coinciden con [texto] por nombre, WhatsApp, correo o código.
  List<Cliente> buscar(String texto) {
    if (!hayQueBuscar(texto)) {
      return const <Cliente>[];
    }
    final String buscado = plegado(texto.trim().replaceAll(_espacios, ' '));
    final String? numero = esNumero(texto) ? digitosDe(texto) : null;

    return <Cliente>[
      for (final _Plegado p in _plegados)
        if (p.nombre.contains(buscado) ||
            p.correo.contains(buscado) ||
            p.whatsapp.contains(buscado) ||
            (numero != null &&
                (p.digitos.contains(numero) || p.cliente.codigo.presentado.contains(numero))))
          p.cliente,
    ];
  }

  /// Solo los dígitos, sin el prefijo del país.
  static String digitosDe(String texto) {
    final String resto = texto.replaceFirst(_prefijoMarcado, '');
    final String digitos = resto.replaceAll(_noDigito, '');
    final bool sinMarca = resto.length == texto.length;
    return sinMarca && digitos.length == 11 && digitos.startsWith('506')
        ? digitos.substring(3)
        : digitos;
  }

  static List<_Plegado> _ordenados(List<Cliente> clientes) => <_Plegado>[
        for (final Cliente c in clientes)
          (
            cliente: c,
            nombre: plegado(c.nombre),
            whatsapp: plegado(c.whatsapp ?? ''),
            correo: plegado(c.correo ?? ''),
            digitos: digitosDe(c.whatsapp ?? ''),
          ),
      ]..sort((_Plegado a, _Plegado b) {
          final int porNombre = a.nombre.compareTo(b.nombre);
          return porNombre != 0 ? porNombre : a.cliente.codigo.valor - b.cliente.codigo.valor;
        });
}

typedef _Plegado = ({
  Cliente cliente,
  String nombre,
  String whatsapp,
  String correo,
  String digitos,
});
