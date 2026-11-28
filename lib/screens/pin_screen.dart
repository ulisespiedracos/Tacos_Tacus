import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navegacion.dart';
import '../state/tacos_store.dart';
import '../theme/tacos_theme.dart';
import '../widgets/tacos_widgets.dart';
import 'reportes_screen.dart';

/// 07 · PIN del dueño.
class PinScreen extends StatefulWidget {
  const PinScreen({super.key});

  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  String _pin = '';
  bool _incorrecto = false;

  void _tecla(String t) {
    setState(() {
      _incorrecto = false;
      if (t == 'Borrar') {
        _pin = '';
      } else if (t == '<') {
        if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
      } else if (_pin.length < 4) {
        _pin += t;
      }
    });
  }

  Future<void> _entrar() async {
    final r = await context.read<TacosStore>().abrirAdmin(_pin);
    if (!mounted) return;
    if (r.ok) {
      irRaiz(context, const ReportesScreen());
      return;
    }
    final incorrecto = r.error == 'PIN incorrecto.';
    if (!incorrecto) avisar(context, r.error!);
    setState(() {
      _incorrecto = incorrecto;
      _pin = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return TacosScaffold(
      titulo: 'Administración',
      subtitulo: 'Acceso del dueño · No es un tercer rol',
      atras: 'Volver a mesas',
      onAtras: () => irPestana(context, Pestana.mesas),
      pestana: Pestana.admin,
      hijos: [
        const SizedBox(height: 8),
        Text('INGRESA TU PIN', style: TacosText.display(36, c.tinta)),
        const SizedBox(height: 6),
        Text('4 dígitos para reportes, menú y corte.', style: TacosText.body(17, c.apagado)),
        const SizedBox(height: 20),
        Semantics(
          label: _incorrecto ? 'PIN incorrecto' : '${_pin.length} de 4 dígitos',
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 4; i++)
                Container(
                  width: 62,
                  height: 62,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: _incorrecto ? c.error : c.superficie,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _incorrecto ? c.errorTexto : c.linea, width: _incorrecto ? 1.5 : 1),
                  ),
                  child: Icon(
                    i < _pin.length ? Icons.circle : Icons.circle_outlined,
                    size: 22,
                    color: _incorrecto ? c.errorTexto : c.tinta,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            if (_incorrecto) Icon(Icons.error_outline, color: c.errorTexto, size: 20),
            if (_incorrecto) const SizedBox(width: 6),
            Expanded(
              child: Text(
                _incorrecto ? 'PIN incorrecto. Intenta de nuevo.' : 'Sólo el dueño puede cambiar menú y corte.',
                style: TacosText.body(16, _incorrecto ? c.errorTexto : c.apagado, weight: _incorrecto ? FontWeight.w700 : FontWeight.w400),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Teclado(
          filas: const [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
            ['Borrar', '0', '<'],
          ],
          onTecla: _tecla,
        ),
        if (!context.watch<TacosStore>().enRed) Text('PIN de demostración: 1234', style: TacosText.body(14, c.apagado)),
      ],
      accion: TacosBoton(
        etiqueta: 'Entrar a Administración',
        icono: Icons.arrow_forward,
        onPressed: _pin.length == 4 ? _entrar : null,
      ),
    );
  }
}
