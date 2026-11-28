/// Transporte por socket TCP: Android, iOS, Windows, Linux y macOS.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'protocolo.dart';

const puertoDeEstaPlataforma = puertoTcp;
const nombreTransporte = 'TCP';

class CanalTcp implements Canal {
  CanalTcp(this._socket) {
    // Un error al escribir llega por aquí; la lectura ya detecta la caída.
    _socket.done.then((_) {}, onError: (Object _) {});
  }

  final Socket _socket;

  @override
  Stream<Map<String, dynamic>?> get mensajes =>
      _socket.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter()).map(decodificar);

  @override
  void enviar(Map<String, dynamic> mensaje) => _socket.add(utf8.encode('${codificar(mensaje)}\n'));

  @override
  void cerrar() => _socket.destroy();
}

Future<Canal> abrirCanal(String host, int puerto) async {
  return CanalTcp(await Socket.connect(host, puerto, timeout: const Duration(seconds: 4)));
}
