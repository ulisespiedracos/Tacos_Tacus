import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../navegacion.dart';
import '../providers/rol_provider.dart';
import '../state/tacos_store.dart';
import '../theme/tacos_theme.dart';
import '../widgets/tacos_widgets.dart';
import 'cocina_screen.dart';
import 'hoja_conexion.dart';
import 'mesas_screen.dart';

/// 01 · Elegir rol.
class RolScreen extends StatelessWidget {
  const RolScreen({super.key});

  void _elegir(BuildContext context, Rol rol) {
    context.read<RolProvider>().elegir(rol);
    irRaiz(context, rol == Rol.mesero ? const MesasScreen() : const CocinaScreen());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<TacosStore>();
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Row(
              children: [
                Expanded(child: Text('TAQUERÍA · TURNO DE HOY', style: TacosText.body(16, c.tinta, weight: FontWeight.w700))),
                const BotonTema(),
              ],
            ),
            const SizedBox(height: 12),
            Divider(color: c.tinta, thickness: 2, height: 2),
            const SizedBox(height: 24),
            Text('TACOS\nTACUS', style: TacosText.display(96, c.tinta).copyWith(height: 0.95)),
            const SizedBox(height: 20),
            Container(
              color: c.tinta,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Text('BIEN HECHOS. BIEN DESPACHADOS.', style: TacosText.body(17, c.papel, weight: FontWeight.w700)),
            ),
            const SizedBox(height: 28),
            Text('¿QUÉ VAS A HACER?', style: TacosText.display(30, c.tinta)),
            const SizedBox(height: 14),
            _OpcionRol(numero: '01', titulo: 'Mesero', detalle: 'Tomar pedidos y cobrar', destacada: true, onTap: () => _elegir(context, Rol.mesero)),
            const SizedBox(height: 12),
            _OpcionRol(numero: '02', titulo: 'Cocinero', detalle: 'Preparar y marcar listo', destacada: false, onTap: () => _elegir(context, Rol.cocinero)),
            const SizedBox(height: 28),
            Text('El dueño entra como mesero.', style: TacosText.body(18, c.tinta, weight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('Administración está protegida con PIN.', style: TacosText.body(16, c.apagado)),
            const SizedBox(height: 20),
            TacosBoton(
              etiqueta: !store.enRed
                  ? 'Modo demostración · Conectar'
                  : store.conectado
                      ? 'Conectado a ${store.direccion}'
                      : 'Sin conexión · ${store.direccion}',
              icono: Icons.lan_outlined,
              variante: Variante.secundario,
              onPressed: () => mostrarHoja<void>(context, (_) => const HojaConexion()),
            ),
          ],
        ),
      ),
    );
  }
}

class _OpcionRol extends StatelessWidget {
  const _OpcionRol({required this.numero, required this.titulo, required this.detalle, required this.destacada, required this.onTap});

  final String numero;
  final String titulo;
  final String detalle;
  final bool destacada;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final texto = destacada ? c.sobreComal : c.tinta;
    return Semantics(
      button: true,
      label: '$titulo. $detalle',
      child: Tarjeta(
        fondo: destacada ? c.comal : c.superficie,
        borde: c.tinta,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        onTap: onTap,
        child: Row(
          children: [
            Text(numero, style: TacosText.display(34, texto)),
            const SizedBox(width: 24),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: TacosText.display(30, texto)),
                  const SizedBox(height: 4),
                  Text(detalle, style: TacosText.body(17, texto)),
                ],
              ),
            ),
            Icon(Icons.arrow_forward, color: texto, size: 28),
          ],
        ),
      ),
    );
  }
}
