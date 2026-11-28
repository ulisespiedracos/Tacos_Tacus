import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/tacos_store.dart';
import '../theme/tacos_theme.dart';
import '../widgets/tacos_widgets.dart';

/// Elige entre el servidor de la red local y el modo demostración.
class HojaConexion extends StatefulWidget {
  const HojaConexion({super.key});

  @override
  State<HojaConexion> createState() => _HojaConexionState();
}

class _HojaConexionState extends State<HojaConexion> {
  late final _direccion = TextEditingController(text: context.read<TacosStore>().direccion);

  @override
  void dispose() {
    _direccion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TacosStore>();
    final estado = !store.enRed
        ? 'Modo demostración: los datos solo están en este dispositivo.'
        : store.conectado
            ? 'Conectado a ${store.direccion}.'
            : 'Conectando con ${store.direccion}…';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('SERVIDOR', style: TacosText.display(34, c.tinta)),
        const SizedBox(height: 8),
        Text(estado, style: TacosText.body(17, c.tinta, weight: FontWeight.w700)),
        const SizedBox(height: 16),
        CampoTexto(controlador: _direccion, etiqueta: 'Dirección, por ejemplo 192.168.1.20', teclado: TextInputType.url),
        const SizedBox(height: 8),
        Text('La muestra el servidor al arrancar. En esta computadora usa localhost.', style: TacosText.body(15, c.apagado)),
        const SizedBox(height: 16),
        ListenableBuilder(
          listenable: _direccion,
          builder: (_, _) => TacosBoton(
            etiqueta: 'Conectar',
            onPressed: _direccion.text.trim().isEmpty ? null : () => store.conectar(_direccion.text),
          ),
        ),
        const SizedBox(height: 10),
        TacosBoton(etiqueta: 'Usar modo demostración', variante: Variante.secundario, onPressed: store.usarDemo),
        const SizedBox(height: 10),
        TacosBoton(etiqueta: 'Cerrar', variante: Variante.oscuro, onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}
