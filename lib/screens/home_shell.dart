import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/native_bridge.dart';
import '../state/app_state.dart';
import '../widgets/detection_ui.dart';
import '../widgets/streak_ui.dart';

import 'privacy_screen.dart';

import 'history_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;
  StreamSubscription<NativeAction>? _sub;
  AppState? _state;

  /// Hedef (ör. adımla) uygulama açıkken tamamlandıysa ana sayfada kutla.
  /// Yürüyüş sonrası kutlamayı özet ekranı yapar; o sırada bu sayfa
  /// en üstte olmadığı için burada gösterilmez.
  void _onState() {
    final s = _state;
    if (s == null || s.pendingCelebration == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      maybeCelebrate(context);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppScope.read(context);
    if (!identical(s, _state)) {
      _state?.removeListener(_onState);
      _state = s..addListener(_onState);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final bridge = NativeBridge.instance;
    // Uygulama açıkken gelen bildirim eylemleri.
    _sub = bridge.actions.listen((a) {
      if (mounted) _handle(a);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      AppScope.read(context).refreshHealth();
      // Uygulama bir bildirimle açıldıysa.
      final a = await bridge.takeLaunchAction();
      if (a != null && mounted) await _handle(a);
      // Algılama açıksa kaydı tazele (izin geri alındıysa ayarı kapat).
      if (!mounted) return;
      final state = AppScope.read(context);
      if (state.walkDetection && !await bridge.enableDetection()) {
        await state.setWalkDetection(false);
      }
    });
  }

  Future<void> _handle(NativeAction a) async {
    if (a.type == NativeActionType.privacy) {
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const PrivacyScreen()));
      return;
    }
    await handleDetectionAction(context, a);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // Health Connect ayarlarından dönünce izinler/adımlar değişmiş olabilir.
    if (s == AppLifecycleState.resumed && mounted) {
      AppScope.read(context).refreshHealth();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _state?.removeListener(_onState);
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
