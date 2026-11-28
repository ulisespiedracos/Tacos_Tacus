import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'providers/rol_provider.dart';
import 'providers/tema_provider.dart';
import 'screens/cocina_screen.dart';
import 'screens/mesas_screen.dart';
import 'screens/rol_screen.dart';
import 'state/tacos_store.dart';
import 'theme/tacos_theme.dart';
import 'widgets/tacos_widgets.dart';

// La misma app corre en móvil, escritorio y web. Se comunica por sockets con
// `bin/servidor.dart`; sin servidor funciona en modo demostración.
void main() {
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TacosStore()..cargar()),
        ChangeNotifierProvider(create: (_) => TemaProvider()),
        ChangeNotifierProvider(create: (_) => RolProvider()..cargar()),
      ],
      child: const TacosApp(),
    ),
  );
}

class TacosApp extends StatefulWidget {
  const TacosApp({super.key});

  @override
  State<TacosApp> createState() => _TacosAppState();
}

class _TacosAppState extends State<TacosApp> {
  final _navegador = GlobalKey<NavigatorState>();
  late final StreamSubscription<String> _avisos;
  late final RolProvider _rol;

  @override
  void initState() {
    super.initState();
    _rol = context.read<RolProvider>()..addListener(_anunciarRol);
    // Mensajes que otro dispositivo provocó: comanda nueva o lista.
    _avisos = context.read<TacosStore>().avisos.listen((texto) {
      SystemSound.play(SystemSoundType.alert);
      HapticFeedback.vibrate();
      final contexto = _navegador.currentState?.overlay?.context;
      if (contexto != null && contexto.mounted) avisar(contexto, texto);
    });
  }

  void _anunciarRol() => context.read<TacosStore>().anunciarRol(_rol.rol?.name ?? 'sin rol');

  @override
  void dispose() {
    _rol.removeListener(_anunciarRol);
    _avisos.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tacos Tacus',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navegador,
      theme: tacosTheme(Brightness.light),
      darkTheme: tacosTheme(Brightness.dark),
      themeMode: context.watch<TemaProvider>().modo,
      // En ventanas anchas (escritorio y web) se conserva el ancho de un celular.
      builder: (context, child) => ColoredBox(
        color: context.c.papel,
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: child)),
      ),
      home: const _Inicio(),
    );
  }
}

/// Entra directo a la pantalla del rol recordado en este dispositivo.
class _Inicio extends StatelessWidget {
  const _Inicio();

  @override
  Widget build(BuildContext context) {
    final rol = context.watch<RolProvider>();
    if (!rol.cargado) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return switch (rol.rol) {
      Rol.mesero => const MesasScreen(),
      Rol.cocinero => const CocinaScreen(),
      null => const RolScreen(),
    };
  }
}
