import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/comandamodel.dart';
import '../models/cuentamodel.dart';
import '../models/productomodel.dart';
import '../nucleo/negocio.dart';
import '../red/cliente_tacos.dart';
import '../red/transporte.dart' show puertoDeEstaPlataforma;

export '../nucleo/negocio.dart' show CierreDia, ReporteDia, Resultado;

/// Estado que observa la interfaz.
///
/// - Modo demostración: las reglas se ejecutan en este mismo celular.
/// - Modo red: cada acción viaja por el socket al servidor, y [_negocio] es una
///   réplica que se reemplaza con cada estado que el servidor difunde.
class TacosStore extends ChangeNotifier {
  static const _clave = 'servidor';

  Negocio _negocio = Negocio(demo: true);
  ClienteTacos? _cliente;
  String _direccion = '';
  String _rol = 'sin rol';

  /// El PIN se pidió y fue correcto en esta sesión (el acceso del dueño no es un rol).
  bool adminAbierto = false;

  final _avisos = StreamController<String>.broadcast();

  /// Avisos que llegan del servidor y que este rol debe ver.
  Stream<String> get avisos => _avisos.stream;

  bool get enRed => _cliente != null;
  bool get conectado => _cliente?.conectado ?? false;
  String get direccion => _direccion;

  // ------------------------------------------------------------- conexión
  Future<void> cargar() async {
    final prefs = await SharedPreferences.getInstance();
    final guardada = prefs.getString(_clave) ?? '';
    if (guardada.isNotEmpty) _conectarA(guardada);
  }

  /// Se conecta a `host` o `host:puerto`.
  Future<void> conectar(String direccion) async {
    _conectarA(direccion.trim());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_clave, _direccion);
  }

  void _conectarA(String direccion) {
    _cliente?.cerrar();
    final partes = direccion.split(':');
    _direccion = direccion;
    _negocio = Negocio();
    adminAbierto = false;
    _cliente = ClienteTacos(
      host: partes.first,
      puerto: partes.length > 1 ? int.tryParse(partes[1]) ?? puertoDeEstaPlataforma : puertoDeEstaPlataforma,
      rol: _rol,
      plataforma: kIsWeb ? 'web' : defaultTargetPlatform.name,
      alRecibirEstado: (estado) {
        _negocio = Negocio.desdeMapa(estado);
        notifyListeners();
      },
      alRecibirEvento: _evento,
      alCambiarConexion: (conectado) {
        // El servidor olvida el permiso de administración al reconectar.
        if (!conectado) adminAbierto = false;
        notifyListeners();
      },
    )..conectar();
    notifyListeners();
  }

  Future<void> usarDemo() async {
    _cliente?.cerrar();
    _cliente = null;
    _direccion = '';
    _negocio = Negocio(demo: true);
    adminAbierto = false;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_clave);
  }

  /// El rol se anuncia al servidor (aparece en su registro) y filtra los avisos.
  void anunciarRol(String rol) {
    if (rol == _rol) return;
    _rol = rol;
    if (_cliente != null) _conectarA(_direccion);
  }

  void _evento(Map<String, dynamic> e) {
    final comanda = '#${'${e['numero']}'.padLeft(3, '0')} · ${e['titulo']}';
    if (e['evento'] == 'comandaNueva' && _rol == 'cocinero') _avisos.add('Comanda nueva $comanda');
    if (e['evento'] == 'comandaLista' && _rol == 'mesero') _avisos.add('Lista para entregar $comanda');
  }

  Future<Resultado> _ejecutar(String accion, [Map<String, dynamic> datos = const {}]) async {
    final cliente = _cliente;
    if (cliente != null) return cliente.accion(accion, datos);
    final r = _negocio.ejecutar(accion, datos);
    if (r.ok) notifyListeners();
    return r;
  }

  // ------------------------------------------------------------- consultas
  int get numeroMesas => _negocio.numeroMesas;
  String get horaCorte => _negocio.horaCorte;
  bool get diaCerrado => _negocio.diaCerrado;
  List<Producto> get productos => _negocio.productos;
  List<Producto> get productosActivos => _negocio.productosActivos;
  int get ocultos => _negocio.ocultos;
  List<String> get categorias => _negocio.categorias;
  List<Cuenta> get cuentasAbiertas => _negocio.cuentasAbiertas;
  List<Cuenta> get cuentasParaLlevar => _negocio.cuentasParaLlevar;
  Cuenta? cuentaPorId(String id) => _negocio.cuentaPorId(id);
  Cuenta? cuentaDeMesa(String mesa) => _negocio.cuentaDeMesa(mesa);
  List<Comanda> get cola => _negocio.cola;
  bool puedeCobrar(Cuenta cuenta) => _negocio.puedeCobrar(cuenta);
  bool puedeCancelarCuenta(Cuenta cuenta) => _negocio.puedeCancelarCuenta(cuenta);
  ReporteDia get reporte => _negocio.reporte;
  List<CierreDia> get cierres => _negocio.cierres;
  List<({String titulo, String detalle, double monto})> get cancelacionesSesion => _negocio.cancelacionesSesion;

  // -------------------------------------------------------------- acciones
  Future<Resultado> enviarComanda({String? cuentaId, required String etiqueta, required bool paraLlevar, required List<LineaComanda> lineas}) =>
      _ejecutar('enviarComanda', {
        'cuentaId': cuentaId,
        'etiqueta': etiqueta,
        'paraLlevar': paraLlevar,
        'lineas': [for (final l in lineas) l.toMap()],
      });

  Map<String, dynamic> _ref(Comanda c) => {'cuentaId': c.cuentaId, 'comandaId': c.id};

  Future<Resultado> editarComanda(Comanda c, List<LineaComanda> lineas) =>
      _ejecutar('editarComanda', {..._ref(c), 'lineas': [for (final l in lineas) l.toMap()]});

  Future<Resultado> cancelarComanda(Comanda c) => _ejecutar('cancelarComanda', _ref(c));

  Future<Resultado> avanzar(Comanda c) => _ejecutar('avanzar', {..._ref(c), 'desde': c.estado.name});

  Future<Resultado> cobrar(Cuenta cuenta, MetodoPago metodo, double recibido) =>
      _ejecutar('cobrar', {'cuentaId': cuenta.id, 'metodo': metodo.name, 'recibido': recibido, 'total': cuenta.total});

  Future<Resultado> cancelarCuenta(String cuentaId, String motivo) => _ejecutar('cancelarCuenta', {'cuentaId': cuentaId, 'motivo': motivo});

  Future<Resultado> guardarProducto({String? id, required String nombre, required double precio, required String categoria}) =>
      _ejecutar('guardarProducto', {'id': id, 'nombre': nombre, 'precio': precio, 'categoria': categoria});

  Future<Resultado> alternarProducto(String id) => _ejecutar('alternarProducto', {'id': id});
  Future<Resultado> cambiarNumeroMesas(int n) => _ejecutar('cambiarNumeroMesas', {'numero': n});
  Future<Resultado> cambiarHoraCorte(String hora) => _ejecutar('cambiarHoraCorte', {'hora': hora});
  Future<Resultado> cambiarPin(String pin) => _ejecutar('cambiarPin', {'pin': pin});
  Future<Resultado> cerrarDia() => _ejecutar('cerrarDia');
  Future<Resultado> abrirDiaNuevo() => _ejecutar('abrirDiaNuevo');

  Future<Resultado> abrirAdmin(String pin) async {
    final r = await _ejecutar('verificarPin', {'pin': pin});
    if (r.ok) {
      adminAbierto = true;
      notifyListeners();
    }
    return r;
  }

  void cerrarAdmin() {
    if (!adminAbierto) return;
    adminAbierto = false;
    _cliente?.accion('salirAdmin');
    notifyListeners();
  }

  @override
  void dispose() {
    _cliente?.cerrar();
    _avisos.close();
    super.dispose();
  }
}
