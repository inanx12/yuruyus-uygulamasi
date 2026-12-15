import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/native_bridge.dart';
import '../state/app_state.dart';
import '../widgets/detection_ui.dart';

import 'history_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  StreamSubscription<NativeAction>? _sub;

  @override
  void initState() {
    super.initState();
    final bridge = NativeBridge.instance;
    // Uygulama açıkken gelen bildirim eylemleri.
    _sub = bridge.actions.listen((a) {
      if (mounted) handleDetectionAction(context, a);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Uygulama bir bildirimle açıldıysa.
      final a = await bridge.takeLaunchAction();
      if (a != null && mounted) await handleDetectionAction(context, a);
      // Algılama açıksa kaydı tazele (izin geri alındıysa ayarı kapat).
      if (!mounted) return;
      final state = AppScope.read(context);
      if (state.walkDetection && !await bridge.enableDetection()) {
        await state.setWalkDetection(false);
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [HomeScreen(), HistoryScreen(), ProfileScreen()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Bugün',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_rounded),
            selectedIcon: Icon(Icons.history_toggle_off_rounded),
            label: 'Geçmiş',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
