import 'dart:async';

import '../nucleo/negocio.dart';
import 'protocolo.dart';
import 'transporte.dart' as transporte;

/// Cliente: mantiene la conexión con el servidor, la restablece si se cae y
/// empareja cada acción con su respuesta mediante un identificador.
class ClienteTacos {
  ClienteTacos({
    required this.host,
    int? puerto,
    required this.rol,
    this.plataforma = 'desconocida',
    required this.alRecibirEstado,
    required this.alRecibirEvento,
    required this.alCambiarConexion,
    Future<Canal> Function(String host, int puerto)? abrir,
    this.reintento = const Duration(seconds: 3),
    this.latido = const Duration(seconds: 5),
    this.espera = const Duration(seconds: 6),
  })  : puerto = puerto ?? transporte.puertoDeEstaPlataforma,
        _abrir = abrir ?? transporte.abrirCanal;

  final String host;
  final int puerto;
  final String rol;
  final String plataforma;
  final void Function(Map<String, dynamic> estado) alRecibirEstado;
  final void Function(Map<String, dynamic> evento) alRecibirEvento;
  final void Function(bool conectado) alCambiarConexion;
  final Future<Canal> Function(String host, int puerto) _abrir;
  final Duration reintento;
  final Duration latido;
  final Duration espera;

  Canal? _canal;
  Timer? _temporizadorLatido;
  Timer? _temporizadorReintento;
  DateTime _ultimoRecibido = DateTime.now();
  final Map<int, Completer<Resultado>> _pendientes = {};
  int _siguienteId = 1;
  bool _cerrado = false;
  bool _conectando = false;
  bool _conectado = false;

  bool get conectado => _conectado;

  Future<void> conectar() async {
    if (_cerrado || _conectando || _canal != null) return;
    _conectando = true;
    try {
      // 1. Abrir el socket hacia el servidor.
      final canal = await _abrir(host, puerto);
      if (_cerrado) {
        canal.cerrar();
        return;
      }
      _canal = canal;
      _ultimoRecibido = DateTime.now();
      // 2. Escuchar los mensajes entrantes.
      canal.mensajes.listen(
        _recibir,
        onError: (Object _) => _caida(canal),
        onDone: () => _caida(canal),
        cancelOnError: true,
      );
      // 3. Presentarse.
      _escribir({'tipo': 'hola', 'rol': rol, 'plataforma': plataforma});
      // 4. Latidos: si el servidor deja de contestar, la conexión se da por perdida.
      _temporizadorLatido = Timer.periodic(latido, (_) {
        if (DateTime.now().difference(_ultimoRecibido) > latido * 3) {
          _caida(canal);
        } else {
          _escribir({'tipo': 'ping'});
        }
      });
    } on Object {
      // Servidor apagado o sin red: se intenta de nuevo más tarde.
      _programarReintento();
    } finally {
      _conectando = false;
    }
  }

  void _recibir(Map<String, dynamic>? m) {
    if (m == null) return;
    _ultimoRecibido = DateTime.now();
    switch (m['tipo']) {
      case 'estado':
        alRecibirEstado(Map<String, dynamic>.from(m['estado'] as Map));
        // Se considera conectado al tener el estado del servidor.
        if (!_conectado) {
          _conectado = true;
          alCambiarConexion(true);
        }
      case 'respuesta':
        final pendiente = _pendientes.remove(m['id']);
        pendiente?.complete(m['ok'] == true
            ? Resultado.exito(Map<String, dynamic>.from((m['datos'] ?? {}) as Map))
            : Resultado.fallo('${m['error']}'));
      case 'evento':
        alRecibirEvento(m);
    }
  }

  /// Envía una acción y espera la respuesta que lleve el mismo identificador.
  Future<Resultado> accion(String nombre, [Map<String, dynamic> datos = const {}]) {
    if (!_conectado) return Future.value(const Resultado.fallo('Sin conexión con el servidor.'));
    final id = _siguienteId++;
    final completer = Completer<Resultado>();
    _pendientes[id] = completer;
    _escribir({'tipo': 'accion', 'id': id, 'accion': nombre, 'datos': datos});
    return completer.future.timeout(espera, onTimeout: () {
      _pendientes.remove(id);
      return const Resultado.fallo('El servidor no respondió. Revisa si el cambio se aplicó antes de repetirlo.');
    });
  }

  void _escribir(Map<String, dynamic> m) {
    final canal = _canal;
    if (canal == null) return;
    try {
      canal.enviar(m);
    } on Object {
      _caida(canal);
    }
  }

  void _soltar() {
    _temporizadorLatido?.cancel();
    _canal?.cerrar();
    _canal = null;
    for (final p in _pendientes.values) {
      p.complete(const Resultado.fallo('Se perdió la conexión. Revisa si el cambio se aplicó antes de repetirlo.'));
    }
    _pendientes.clear();
  }

  void _caida(Canal canal) {
    if (canal != _canal) return;
    _soltar();
    if (_conectado) {
      _conectado = false;
      alCambiarConexion(false);
    }
    _programarReintento();
  }

  void _programarReintento() {
    if (_cerrado) return;
    _temporizadorReintento?.cancel();
    _temporizadorReintento = Timer(reintento, conectar);
  }

  void cerrar() {
    _cerrado = true;
    _conectado = false;
    _temporizadorReintento?.cancel();
    _soltar();
  }
}
