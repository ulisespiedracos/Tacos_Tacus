import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:tacos/nucleo/negocio.dart';
import 'package:tacos/red/canal_tcp.dart';
import 'package:tacos/red/protocolo.dart';

import 'almacen_sqlite.dart';

/// Lado servidor de un WebSocket (clientes web).
class _CanalWebServidor implements Canal {
  _CanalWebServidor(this._socket);

  final WebSocket _socket;

  @override
  Stream<Map<String, dynamic>?> get mensajes => _socket.map(decodificar);

  @override
  void enviar(Map<String, dynamic> mensaje) => _socket.add(codificar(mensaje));

  @override
  void cerrar() => _socket.close();
}

class _Sesion {
  _Sesion(this.numero, this.canal, this.transporte);

  final int numero;
  final Canal canal;
  final String transporte;
  String? rol; // null hasta que el cliente se presenta
  String plataforma = '?';
  bool admin = false;
  DateTime ultimoMensaje = DateTime.now();

  String get nombre => 'cliente $numero [${rol ?? '?'} · $plataforma · $transporte]';
}

/// Servidor de sockets: sitio S1, dueño de la copia original de los datos.
///
/// Escucha a la vez sockets TCP (móvil y escritorio) y WebSocket (web). Después
/// de cada cambio manda a cada sitio solo los fragmentos que le corresponden.
///
/// Atiende a muchos clientes de forma asíncrona. Como Dart procesa los eventos
/// de un mismo isolate de uno en uno, cada acción se ejecuta completa antes de
/// la siguiente: es la exclusión mutua que evita, por ejemplo, abrir dos
/// cuentas en la misma mesa.
class ServidorTacos {
  ServidorTacos({
    required this.negocio,
    void Function(String)? registro,
    this.almacen,
    this.carpetaRespaldo,
    this.cadaRespaldo = const Duration(minutes: 10),
    this.inactividad = const Duration(seconds: 20),
    this.cadaCorte = const Duration(seconds: 30),
  }) : _registro = registro ?? ((_) {});

  final Negocio negocio;
  final AlmacenSqlite? almacen;
  final String? carpetaRespaldo;
  final Duration cadaRespaldo;
  final Duration inactividad;
  final Duration cadaCorte;
  final void Function(String) _registro;

  ServerSocket? _tcp;
  HttpServer? _web;
  Timer? _vigilante;
  Timer? _temporizadorCorte;
  Timer? _temporizadorRespaldo;
  final Set<_Sesion> _sesiones = {};
  int _siguienteCliente = 1;
  int _version = 1;

  int get puerto => _tcp!.port;
  int get puertoParaWeb => _web!.port;
  int get clientes => _sesiones.length;

  Future<void> iniciar({Object? direccion, int puerto = puertoTcp, int puertoWebSocket = puertoWeb}) async {
    final donde = direccion ?? InternetAddress.anyIPv4;

    // Socket TCP.
    _tcp = await ServerSocket.bind(donde, puerto);
    _tcp!.listen((socket) {
      _atender(CanalTcp(socket), 'TCP', '${socket.remoteAddress.address}:${socket.remotePort}');
    });
    _registro('SERVIDOR     socket TCP escuchando en el puerto ${_tcp!.port}');

    // WebSocket: empieza como petición HTTP y se "actualiza" a socket.
    _web = await HttpServer.bind(donde, puertoWebSocket);
    _web!.listen((peticion) async {
      if (!WebSocketTransformer.isUpgradeRequest(peticion)) {
        peticion.response
          ..statusCode = HttpStatus.badRequest
          ..write('Este puerto solo acepta conexiones WebSocket.');
        await peticion.response.close();
        return;
      }
      final origen = peticion.connectionInfo;
      final socket = await WebSocketTransformer.upgrade(peticion);
      _atender(_CanalWebServidor(socket), 'WebSocket', '${origen?.remoteAddress.address}:${origen?.remotePort}');
    });
    _registro('SERVIDOR     WebSocket escuchando en el puerto ${_web!.port}');

    // Cierra conexiones que dejaron de enviar latidos (celular sin wifi).
    _vigilante = Timer.periodic(inactividad ~/ 4, (_) {
      final limite = DateTime.now().subtract(inactividad);
      for (final s in _sesiones.where((s) => s.ultimoMensaje.isBefore(limite)).toList()) {
        _registro('SIN LATIDOS  ${s.nombre}');
        _cerrar(s);
      }
    });
    _temporizadorCorte = Timer.periodic(cadaCorte, (_) => revisarCorte(DateTime.now()));
    if (almacen != null && carpetaRespaldo != null) {
      _temporizadorRespaldo = Timer.periodic(cadaRespaldo, (_) => respaldar());
    }
  }

  Future<void> detener() async {
    _vigilante?.cancel();
    _temporizadorCorte?.cancel();
    _temporizadorRespaldo?.cancel();
    for (final s in _sesiones.toList()) {
      _cerrar(s);
    }
    await _tcp?.close();
    await _web?.close(force: true);
  }

  // ------------------------------------------------------------ respaldo
  /// Copia la base al sitio de respaldo (S5).
  String? respaldar() {
    final base = almacen;
    final carpeta = carpetaRespaldo;
    if (base == null || carpeta == null) return null;
    try {
      final ruta = base.respaldar(carpeta);
      _registro('RESPALDO     copia guardada en $ruta');
      return ruta;
    } on Object catch (e) {
      _registro('AVISO        no se pudo respaldar: $e');
      return null;
    }
  }

  // --------------------------------------------------------- corte diario
  /// Cierra el día si ya pasó la hora de corte. Lo llama un temporizador.
  bool revisarCorte(DateTime ahora) {
    if (!negocio.corteAutomatico(ahora)) {
      _persistir(); // puede haber avanzado solo el inicio de la jornada
      return false;
    }
    final cierre = negocio.cierres.last;
    _registro('CORTE        cierre automático de la jornada ${cierre.fecha}: \$${cierre.ventas} en ${cierre.cuentas} cuentas');
    _persistir();
    _difundir();
    respaldar();
    return true;
  }

  // ------------------------------------------------------------ conexiones
  void _atender(Canal canal, String transporte, String origen) {
    final sesion = _Sesion(_siguienteCliente++, canal, transporte);
    _sesiones.add(sesion);
    _registro('CONECTADO    cliente ${sesion.numero} por $transporte desde $origen (${_sesiones.length} en línea)');
    canal.mensajes.listen(
      (mensaje) => _procesar(sesion, mensaje),
      onError: (Object _) => _cerrar(sesion),
      onDone: () => _cerrar(sesion),
      cancelOnError: true,
    );
  }

  void _cerrar(_Sesion sesion) {
    if (!_sesiones.remove(sesion)) return;
    sesion.canal.cerrar();
    _registro('DESCONECTADO ${sesion.nombre} (${_sesiones.length} en línea)');
  }

  void _procesar(_Sesion s, Map<String, dynamic>? m) {
    s.ultimoMensaje = DateTime.now();
    switch (m?['tipo']) {
      case 'ping':
        _enviar(s, {'tipo': 'pong'}, registrar: false);
      case 'hola':
        s.rol = '${m!['rol']}';
        s.plataforma = '${m['plataforma']}';
        _registro('RECIBIDO     ${s.nombre}: hola');
        _enviarEstado(s);
      case 'accion':
        _accion(s, m!);
      default:
        _registro('INVÁLIDO     ${s.nombre}');
        _enviar(s, {'tipo': 'respuesta', 'id': null, 'ok': false, 'error': 'Mensaje no válido.'});
    }
  }

  void _accion(_Sesion s, Map<String, dynamic> m) {
    final id = m['id'];
    final accion = '${m['accion']}';
    final datos = m['datos'] is Map ? Map<String, dynamic>.from(m['datos'] as Map) : <String, dynamic>{};
    // El PIN no se escribe en el registro.
    final visibles = datos.containsKey('pin') ? {...datos, 'pin': '****'} : datos;
    _registro('RECIBIDO     ${s.nombre}: #$id $accion ${jsonEncode(visibles)}');

    if (accion == 'salirAdmin') {
      s.admin = false;
      _enviar(s, {'tipo': 'respuesta', 'id': id, 'ok': true, 'datos': <String, dynamic>{}});
      _enviarEstado(s);
      return;
    }

    final Resultado r;
    if (Negocio.accionesAdmin.contains(accion) && !s.admin) {
      r = const Resultado.fallo('Primero ingresa el PIN de administración.');
    } else {
      r = negocio.ejecutar(accion, datos);
    }

    if (accion == 'verificarPin') {
      s.admin = r.ok;
      // Quien entra a administración recibe además los fragmentos del historial.
      _enviar(s, {'tipo': 'respuesta', 'id': id, 'ok': r.ok, if (r.error != null) 'error': r.error, 'datos': r.datos});
      if (r.ok) _enviarEstado(s);
      return;
    }

    if (r.ok) {
      _version++;
      if (!_persistir()) {
        // Sin guardar en disco, la respuesta sería una promesa falsa.
        _enviar(s, {'tipo': 'respuesta', 'id': id, 'ok': false, 'error': 'El servidor no pudo guardar el cambio.', 'datos': <String, dynamic>{}});
        return;
      }
      _difundir();
      if (r.evento != null) {
        for (final otro in _sesiones.where((o) => o != s && o.rol != null).toList()) {
          _enviar(otro, {'tipo': 'evento', ...r.evento!});
        }
      }
      if (accion == 'cerrarDia') respaldar();
    }
    // La respuesta va después del estado: quien pidió la acción ya tiene los datos nuevos.
    _enviar(s, {'tipo': 'respuesta', 'id': id, 'ok': r.ok, if (r.error != null) 'error': r.error, 'datos': r.datos});
  }

  /// Guarda en la base lo que cambió. Devuelve falso si falló.
  bool _persistir() {
    final base = almacen;
    final cambios = negocio.tomarCambios();
    if (base == null) return true;
    try {
      base.guardar(cambios, negocio);
      return true;
    } on Object catch (e) {
      _registro('ERROR        no se pudo guardar en la base de datos: $e');
      return false;
    }
  }

  /// Manda a cada sitio el estado de sus fragmentos.
  void _difundir() {
    _registro('DIFUNDIDO    estado v$_version a ${_sesiones.length} cliente(s)');
    for (final s in _sesiones.toList()) {
      _enviarEstado(s, registrar: false);
    }
  }

  void _enviarEstado(_Sesion s, {bool registrar = true}) {
    final rol = s.rol;
    if (rol == null) return; // todavía no se presentó
    _enviar(
      s,
      {
        'tipo': 'estado',
        'version': _version,
        'fragmentos': Negocio.fragmentosDe(rol, admin: s.admin),
        'estado': negocio.vista(rol, admin: s.admin),
      },
      registrar: registrar,
    );
  }

  void _enviar(_Sesion s, Map<String, dynamic> mensaje, {bool registrar = true}) {
    try {
      s.canal.enviar(mensaje);
    } on Object {
      _cerrar(s);
      return;
    }
    if (!registrar) return;
    final detalle = switch (mensaje['tipo']) {
      'respuesta' => 'respuesta #${mensaje['id']} ${mensaje['ok'] == true ? 'OK' : 'RECHAZADA: ${mensaje['error']}'}',
      'estado' => 'estado v${mensaje['version']} ${mensaje['fragmentos']}',
      'evento' => 'evento ${mensaje['evento']} #${mensaje['numero']}',
      _ => '${mensaje['tipo']}',
    };
    _registro('ENVIADO      ${s.nombre}: $detalle');
  }
}
