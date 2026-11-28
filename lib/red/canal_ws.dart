/// Transporte por WebSocket: la versión web (navegador).
library;

import 'package:web_socket_channel/web_socket_channel.dart';

import 'protocolo.dart';

const puertoDeEstaPlataforma = puertoWeb;
const nombreTransporte = 'WebSocket';

class CanalWebSocket implements Canal {
  CanalWebSocket(this._canal);

  final WebSocketChannel _canal;

  @override
  Stream<Map<String, dynamic>?> get mensajes => _canal.stream.map(decodificar);

  @override
  void enviar(Map<String, dynamic> mensaje) => _canal.sink.add(codificar(mensaje));

  @override
  void cerrar() => _canal.sink.close();
}

Future<Canal> abrirCanal(String host, int puerto) async {
  final canal = WebSocketChannel.connect(Uri(scheme: 'ws', host: host, port: puerto));
  await canal.ready.timeout(const Duration(seconds: 4));
  return CanalWebSocket(canal);
}
