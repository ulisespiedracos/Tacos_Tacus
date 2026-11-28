import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/comandamodel.dart';
import '../models/cuentamodel.dart';
import '../navegacion.dart';
import '../state/tacos_store.dart';
import '../theme/tacos_theme.dart';
import '../utils/formato.dart';
import '../widgets/tacos_widgets.dart';

/// 05 · Cobro.
class CobroScreen extends StatefulWidget {
  const CobroScreen({super.key, required this.cuentaId});

  final String cuentaId;

  @override
  State<CobroScreen> createState() => _CobroScreenState();
}

class _CobroScreenState extends State<CobroScreen> {
  MetodoPago _metodo = MetodoPago.efectivo;
  String _digitos = '';
  bool _cobrando = false;
  Cuenta? _ultima; // la cuenta desaparece al pagarse; se conserva para el fondo de la hoja

  double get _recibido => _digitos.isEmpty ? 0 : double.parse(_digitos);

  void _tecla(String t) {
    setState(() {
      if (t == 'C') {
        _digitos = '';
      } else if (_digitos.length + t.length <= 6) {
        _digitos = (_digitos + t).replaceFirst(RegExp(r'^0+'), '');
      }
    });
  }

  Future<void> _confirmar(Cuenta cuenta) async {
    if (_cobrando) return;
    setState(() => _cobrando = true);
    final r = await context.read<TacosStore>().cobrar(cuenta, _metodo, _recibido);
    if (!mounted) return;
    if (!r.ok) {
      setState(() => _cobrando = false);
      avisar(context, r.error!);
      return;
    }
    final pagada = Cuenta.fromMap(Map<String, dynamic>.from(r.datos['cuenta'] as Map));
    await mostrarHoja<void>(context, (_) => _HojaPagada(cuenta: pagada));
    if (mounted) irPestana(context, Pestana.mesas);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final cuenta = context.watch<TacosStore>().cuentaPorId(widget.cuentaId) ?? _ultima;
    _ultima = cuenta;
    if (cuenta == null) {
      return TacosScaffold(titulo: 'Cuenta cerrada', atras: 'Mesas', onAtras: () => irPestana(context, Pestana.mesas), pestana: Pestana.mesas, hijos: const []);
    }
    final efectivo = _metodo == MetodoPago.efectivo;
    final falta = cuenta.total - _recibido;
    final alcanza = !efectivo || falta <= 0;
    final comandas = cuenta.comandas.where((x) => x.estado != EstadoComanda.cancelada).length;

    return TacosScaffold(
      titulo: 'Cobrar / ${cuenta.paraLlevar ? 'Llevar ${cuenta.etiqueta}' : 'Mesa ${cuenta.etiqueta}'}',
      subtitulo: '$comandas comandas · ${cuenta.productos} productos',
      atras: 'Cuenta',
      pestana: Pestana.mesas,
      hijos: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: Text('TOTAL A COBRAR', style: TacosText.body(16, c.apagado, weight: FontWeight.w700))),
            Text(pesos(cuenta.total), style: TacosText.display(60, c.tinta)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TacosBoton(
                etiqueta: 'Efectivo',
                variante: efectivo ? Variante.primario : Variante.secundario,
                onPressed: () => setState(() => _metodo = MetodoPago.efectivo),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TacosBoton(
                etiqueta: 'Tarjeta',
                variante: efectivo ? Variante.secundario : Variante.primario,
                onPressed: () => setState(() => _metodo = MetodoPago.tarjeta),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (efectivo) ...[
          Tarjeta(
            borde: c.tinta,
            grosor: 1.5,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(child: Text('Recibido', style: TacosText.body(17, c.apagado))),
                Text(_digitos.isEmpty ? '\$0' : pesos(_recibido), style: TacosText.display(44, c.tinta)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(color: alcanza ? c.listo : c.error, borderRadius: BorderRadius.circular(8)),
            child: Row(
              children: [
                Expanded(
                  child: Text(alcanza ? 'CAMBIO' : 'FALTAN', style: TacosText.display(26, alcanza ? c.listoTexto : c.errorTexto)),
                ),
                Text(
                  alcanza ? pesos(_recibido - cuenta.total) : pesos(falta),
                  style: TacosText.display(48, alcanza ? c.listoTexto : c.errorTexto),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Teclado(
            filas: const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
              ['00', '0', 'C'],
            ],
            onTecla: _tecla,
          ),
        ] else
          Tarjeta(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('COBRO CON TARJETA', style: TacosText.display(26, c.tinta)),
                const SizedBox(height: 8),
                Text('Cobra ${pesos(cuenta.total)} en la terminal. Confirma aquí cuando el pago se apruebe.', style: TacosText.body(17, c.tinta)),
              ],
            ),
          ),
      ],
      accion: TacosBoton(
        etiqueta: 'Confirmar pago · ${pesos(cuenta.total)}',
        onPressed: alcanza && !_cobrando ? () => _confirmar(cuenta) : null,
      ),
    );
  }
}

class _HojaPagada extends StatelessWidget {
  const _HojaPagada({required this.cuenta});

  final Cuenta cuenta;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final efectivo = cuenta.metodo == MetodoPago.efectivo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(Icons.check, color: c.tinta, size: 34),
            const SizedBox(width: 8),
            Text(efectivo ? 'CUENTA PAGADA' : 'TARJETA PAGADA', style: TacosText.display(34, c.tinta)),
          ],
        ),
        const SizedBox(height: 8),
        Text('${cuenta.titulo} · Ticket #${(cuenta.ticket ?? 0).toString().padLeft(4, '0')}', style: TacosText.body(17, c.apagado)),
        const SizedBox(height: 12),
        Text(pesos(cuenta.total), style: TacosText.display(80, c.tinta)),
        const SizedBox(height: 8),
        if (efectivo) ...[
          Row(
            children: [
              Expanded(child: Text('Efectivo recibido', style: TacosText.body(18, c.tinta))),
              Text(pesos(cuenta.recibido ?? 0), style: TacosText.body(18, c.tinta)),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(color: c.listo, borderRadius: BorderRadius.circular(8)),
            child: Text('CAMBIO  ${pesos(cuenta.cambio)}', style: TacosText.display(34, c.listoTexto)),
          ),
        ] else
          Text('Pago con tarjeta aprobado.', style: TacosText.body(18, c.tinta)),
        const SizedBox(height: 12),
        Text('Mesa liberada · Pago registrado', style: TacosText.body(16, c.apagado)),
        const SizedBox(height: 16),
        TacosBoton(etiqueta: 'Volver a mesas', onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}
