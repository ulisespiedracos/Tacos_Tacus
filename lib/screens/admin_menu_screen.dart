import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/productomodel.dart';
import '../navegacion.dart';
import '../state/tacos_store.dart';
import '../theme/tacos_theme.dart';
import '../utils/formato.dart';
import '../widgets/tacos_widgets.dart';
import 'reportes_screen.dart';

/// 09 · Administrar menú, mesas, corte y PIN.
class AdminMenuScreen extends StatefulWidget {
  const AdminMenuScreen({super.key});

  @override
  State<AdminMenuScreen> createState() => _AdminMenuScreenState();
}

class _AdminMenuScreenState extends State<AdminMenuScreen> {
  int _tab = 0;

  Future<void> _editar([Producto? p]) => mostrarHoja<void>(context, (_) => _HojaProducto(producto: p));

  @override
  Widget build(BuildContext context) {
    final store = context.watch<TacosStore>();
    final visibles = store.productos.where((p) => p.activo).length;

    final titulo = switch (_tab) { 0 => 'Administrar menú', 1 => 'Mesas', 2 => 'Corte del día', _ => 'PIN del dueño' };

    return TacosScaffold(
      titulo: titulo,
      subtitulo: _tab == 0 ? '$visibles productos visibles · ${store.ocultos} ocultos' : null,
      atras: 'Reportes',
      onAtras: () => irRaiz(context, const ReportesScreen()),
      pestana: Pestana.admin,
      hijos: [
        SelectorTacos(opciones: const ['Productos', 'Mesas', 'Corte', 'PIN'], actual: _tab, onCambio: (i) => setState(() => _tab = i)),
        const SizedBox(height: 16),
        if (_tab == 0)
          for (final p in store.productos) ...[
            _FilaProductoAdmin(producto: p, onEditar: () => _editar(p)),
            const SizedBox(height: 10),
          ],
        if (_tab == 1) const _TabMesas(),
        if (_tab == 2) const _TabCorte(),
        if (_tab == 3) const _TabPin(),
      ],
      accion: _tab == 0 ? TacosBoton(etiqueta: '+ Producto', onPressed: () => _editar()) : null,
    );
  }
}

class _FilaProductoAdmin extends StatelessWidget {
  const _FilaProductoAdmin({required this.producto, required this.onEditar});

  final Producto producto;
  final VoidCallback onEditar;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.read<TacosStore>();
    final oculto = !producto.activo;
    return Tarjeta(
      fondo: oculto ? c.papel : c.superficie,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  producto.nombre,
                  style: TacosText.body(19, oculto ? c.apagado : c.tinta, weight: FontWeight.w700),
                ),
              ),
              Text(pesos(producto.precio), style: TacosText.display(28, oculto ? c.apagado : c.tinta)),
            ],
          ),
          Text(oculto ? '${producto.categoria} · Oculto del menú' : producto.categoria, style: TacosText.body(16, c.apagado)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: TacosBoton(etiqueta: 'Editar', variante: Variante.secundario, alto: 48, onPressed: onEditar)),
              const SizedBox(width: 10),
              Expanded(
                child: TacosBoton(
                  etiqueta: oculto ? 'Mostrar' : 'Ocultar',
                  variante: Variante.secundario,
                  alto: 48,
                  onPressed: () => intentar(context, store.alternarProducto(producto.id)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HojaProducto extends StatefulWidget {
  const _HojaProducto({this.producto});

  final Producto? producto;

  @override
  State<_HojaProducto> createState() => _HojaProductoState();
}

class _HojaProductoState extends State<_HojaProducto> {
  late final _nombre = TextEditingController(text: widget.producto?.nombre ?? '');
  late final _precio = TextEditingController(text: widget.producto == null ? '' : widget.producto!.precio.toStringAsFixed(0));
  late final _categoria = TextEditingController(text: widget.producto?.categoria ?? '');

  @override
  void dispose() {
    _nombre.dispose();
    _precio.dispose();
    _categoria.dispose();
    super.dispose();
  }

  bool get _valido => _nombre.text.trim().isNotEmpty && (double.tryParse(_precio.text) ?? 0) > 0 && _categoria.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.read<TacosStore>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.producto == null ? 'NUEVO PRODUCTO' : 'EDITAR PRODUCTO', style: TacosText.display(34, c.tinta)),
        const SizedBox(height: 16),
        CampoTexto(controlador: _nombre, etiqueta: 'Nombre'),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: CampoTexto(controlador: _precio, etiqueta: 'Precio (MXN)', teclado: TextInputType.number)),
            const SizedBox(width: 12),
            Expanded(child: CampoTexto(controlador: _categoria, etiqueta: 'Categoría')),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          widget.producto != null && !widget.producto!.activo ? 'Oculto: no aparece en el menú del mesero.' : 'Visible en el menú del mesero.',
          style: TacosText.body(16, c.apagado),
        ),
        const SizedBox(height: 16),
        ListenableBuilder(
          listenable: Listenable.merge([_nombre, _precio, _categoria]),
          builder: (_, _) => TacosBoton(
            etiqueta: widget.producto == null ? 'Agregar producto' : 'Guardar cambios',
            onPressed: !_valido
                ? null
                : () async {
                    final navegador = Navigator.of(context);
                    final ok = await intentar(
                      context,
                      store.guardarProducto(
                        id: widget.producto?.id,
                        nombre: _nombre.text.trim(),
                        precio: double.parse(_precio.text),
                        categoria: _categoria.text.trim(),
                      ),
                    );
                    if (ok && context.mounted) navegador.pop();
                  },
          ),
        ),
      ],
    );
  }
}

class _TabMesas extends StatelessWidget {
  const _TabMesas();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TacosStore>();
    return Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Número de mesas', style: TacosText.body(18, c.tinta, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Las mesas ocupadas no se pueden quitar.', style: TacosText.body(16, c.apagado)),
          const SizedBox(height: 12),
          Row(
            children: [
              TacosBoton(etiqueta: '−', variante: Variante.secundario, alto: 56, onPressed: store.numeroMesas > 1 ? () => intentar(context, store.cambiarNumeroMesas(store.numeroMesas - 1)) : null),
              Expanded(child: Center(child: Text('${store.numeroMesas}', style: TacosText.display(48, c.tinta)))),
              TacosBoton(etiqueta: '+', variante: Variante.secundario, alto: 56, onPressed: () => intentar(context, store.cambiarNumeroMesas(store.numeroMesas + 1))),
            ],
          ),
        ],
      ),
    );
  }
}

class _TabCorte extends StatelessWidget {
  const _TabCorte();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TacosStore>();
    return Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Hora de corte automático', style: TacosText.body(18, c.tinta, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('El día de ventas termina a esta hora, o cuando cierras el día a mano.', style: TacosText.body(16, c.apagado)),
          const SizedBox(height: 12),
          Text(store.horaCorte, style: TacosText.display(56, c.tinta)),
          const SizedBox(height: 12),
          TacosBoton(
            etiqueta: 'Cambiar hora',
            variante: Variante.secundario,
            onPressed: () async {
              final partes = store.horaCorte.split(':');
              final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(partes[0]), minute: int.parse(partes[1])));
              if (t != null && context.mounted) await intentar(context, store.cambiarHoraCorte('${dosDigitos(t.hour)}:${dosDigitos(t.minute)}'));
            },
          ),
        ],
      ),
    );
  }
}

class _TabPin extends StatefulWidget {
  const _TabPin();

  @override
  State<_TabPin> createState() => _TabPinState();
}

class _TabPinState extends State<_TabPin> {
  final _nuevo = TextEditingController();

  @override
  void dispose() {
    _nuevo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.read<TacosStore>();
    return Tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Cambiar PIN', style: TacosText.body(18, c.tinta, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Cuatro dígitos. Solo el dueño debe conocerlo.', style: TacosText.body(16, c.apagado)),
          const SizedBox(height: 12),
          CampoTexto(controlador: _nuevo, etiqueta: 'Nuevo PIN', teclado: TextInputType.number),
          const SizedBox(height: 12),
          ListenableBuilder(
            listenable: _nuevo,
            builder: (_, _) => TacosBoton(
              etiqueta: 'Guardar PIN',
              onPressed: RegExp(r'^\d{4}$').hasMatch(_nuevo.text)
                  ? () async {
                      final ok = await intentar(context, store.cambiarPin(_nuevo.text));
                      if (ok && context.mounted) {
                        _nuevo.clear();
                        avisar(context, 'PIN actualizado.');
                      }
                    }
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}
