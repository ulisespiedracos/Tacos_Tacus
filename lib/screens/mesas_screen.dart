import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navegacion.dart';
import '../state/tacos_store.dart';
import '../theme/tacos_theme.dart';
import '../utils/formato.dart';
import '../widgets/tacos_widgets.dart';
import 'comanda_screen.dart';
import 'cuenta_screen.dart';

/// 02 · Mapa de mesas.
class MesasScreen extends StatefulWidget {
  const MesasScreen({super.key});

  @override
  State<MesasScreen> createState() => _MesasScreenState();
}

class _MesasScreenState extends State<MesasScreen> {
  String? _seleccionada;

  Future<void> _paraLlevar() async {
    final nombre = await mostrarHoja<String>(context, (_) => const _HojaParaLlevar());
    if (nombre == null || !mounted) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ComandaScreen(etiqueta: nombre, paraLlevar: true)));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TacosStore>();
    final mesas = [for (var i = 1; i <= store.numeroMesas; i++) dosDigitos(i)];
    final ocupadas = mesas.where((m) => store.cuentaDeMesa(m) != null).length;
    final cuentaSel = _seleccionada == null ? null : store.cuentaDeMesa(_seleccionada!);

    return TacosScaffold(
      titulo: 'Mesas',
      subtitulo: '${mesas.length - ocupadas} libres · $ocupadas ocupadas · Turno abierto',
      atras: 'Cambiar rol',
      onAtras: () => cambiarRol(context),
      pestana: Pestana.mesas,
      hijos: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.55,
          children: [
            for (final m in mesas)
              _FichaMesa(
                numero: m,
                cuenta: store.cuentaDeMesa(m),
                seleccionada: _seleccionada == m,
                onTap: () => setState(() => _seleccionada = m),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Tarjeta(
          borde: c.tinta,
          grosor: 1.5,
          onTap: _paraLlevar,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('PARA LLEVAR', style: TacosText.display(28, c.tinta)),
                    const SizedBox(height: 4),
                    Text('Nombre del cliente antes de enviar', style: TacosText.body(16, c.apagado)),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward, color: c.tinta),
            ],
          ),
        ),
        for (final llevar in store.cuentasParaLlevar) ...[
          const SizedBox(height: 8),
          Tarjeta(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CuentaScreen(cuentaId: llevar.id))),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(child: Text('Llevar · ${llevar.etiqueta}', style: TacosText.body(17, c.tinta, weight: FontWeight.w700))),
                Text(pesos(llevar.total), style: TacosText.display(22, c.tinta)),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right, color: c.tinta),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                _seleccionada == null
                    ? 'Toca una mesa para empezar.'
                    : cuentaSel == null
                        ? 'Mesa $_seleccionada seleccionada · Libre'
                        : 'Mesa $_seleccionada seleccionada · Cuenta abierta',
                style: TacosText.body(16, c.apagado),
              ),
            ),
          ],
        ),
      ],
      accion: cuentaSel == null
          // Mesa libre (o sin elegir): abrir y tomar el pedido.
          ? TacosBoton(
              etiqueta: _seleccionada == null ? 'Elige una mesa' : 'Mesa $_seleccionada · Abrir y tomar pedido',
              icono: _seleccionada == null ? null : Icons.add,
              onPressed: _seleccionada == null
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ComandaScreen(etiqueta: _seleccionada!, paraLlevar: false))),
            )
          // Mesa ocupada: lo habitual es ver la cuenta y cobrar; agregar es lo secundario.
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TacosBoton(
                  etiqueta: 'Mesa $_seleccionada · Ver cuenta y cobrar',
                  icono: Icons.arrow_forward,
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CuentaScreen(cuentaId: cuentaSel.id))),
                ),
                const SizedBox(height: 8),
                TacosBoton(
                  etiqueta: 'Agregar comanda',
                  icono: Icons.add,
                  variante: Variante.secundario,
                  alto: 48,
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => ComandaScreen(etiqueta: _seleccionada!, paraLlevar: false, cuentaId: cuentaSel.id))),
                ),
              ],
            ),
    );
  }
}

class _FichaMesa extends StatelessWidget {
  const _FichaMesa({required this.numero, required this.cuenta, required this.seleccionada, required this.onTap});

  final String numero;
  final dynamic cuenta;
  final bool seleccionada;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final ocupada = cuenta != null;
    final fondo = seleccionada ? c.tinta : c.superficie;
    final texto = seleccionada ? c.papel : c.tinta;
    return Semantics(
      button: true,
      selected: seleccionada,
      label: 'Mesa $numero, ${ocupada ? 'ocupada' : 'libre'}',
      child: Tarjeta(
        fondo: fondo,
        borde: seleccionada ? c.tinta : c.linea,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text('MESA $numero', maxLines: 1, style: TacosText.display(26, texto)))),
                if (ocupada) ...[const SizedBox(width: 6), Text(pesos(cuenta.total), style: TacosText.body(16, texto, weight: FontWeight.w700))],
              ],
            ),
            const Spacer(),
            Row(
              children: [
                Icon(ocupada ? Icons.circle : Icons.circle_outlined, size: 14, color: texto),
                const SizedBox(width: 8),
                Text(ocupada ? 'Ocupada' : 'Libre', style: TacosText.body(17, texto, weight: FontWeight.w700)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HojaParaLlevar extends StatefulWidget {
  const _HojaParaLlevar();

  @override
  State<_HojaParaLlevar> createState() => _HojaParaLlevarState();
}

class _HojaParaLlevarState extends State<_HojaParaLlevar> {
  final _nombre = TextEditingController();

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('PARA LLEVAR', style: TacosText.display(34, c.tinta)),
        const SizedBox(height: 16),
        Text('¿A nombre de quién?', style: TacosText.body(18, c.tinta)),
        const SizedBox(height: 12),
        CampoTexto(controlador: _nombre, autofocus: true),
        const SizedBox(height: 12),
        Text('Usa el nombre para llamar el pedido.', style: TacosText.body(16, c.apagado)),
        const SizedBox(height: 20),
        ListenableBuilder(
          listenable: _nombre,
          builder: (_, _) => TacosBoton(
            etiqueta: 'Tomar pedido',
            icono: Icons.arrow_forward,
            onPressed: _nombre.text.trim().isEmpty ? null : () => Navigator.of(context).pop(_nombre.text.trim()),
          ),
        ),
      ],
    );
  }
}
