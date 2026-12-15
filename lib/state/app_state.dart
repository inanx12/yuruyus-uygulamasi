import 'package:material_ui/material_ui.dart';

import '../models/user_profile.dart';
import '../models/walk.dart';
import '../services/storage.dart';

/// Uygulama genel durumu: profil, tema ve yürüyüş geçmişi.
class AppState extends ChangeNotifier {
  AppState(this._storage);

  final Storage _storage;

  UserProfile? profile;
  ThemeMode themeMode = ThemeMode.system;
  List<Walk> walks = [];
  bool loaded = false;

  // ---- Akıllı özellikler ----
  /// Hareketsiz kalınca kaydı otomatik duraklat (Strava tarzı).
  bool autoPause = true;

  /// Uzun süre durunca "bitireyim mi?" sor, cevap yoksa kaydet.
  bool autoFinish = true;

  /// Uygulama kapalıyken yürüyüşü algıla ve bildirim gönder.
  bool walkDetection = false;

  /// Ana sayfadaki "yürüyüş algılama" tanıtım kartı kapatıldı mı?
  bool detectionPromoDismissed = false;

  Future<void> load() async {
    profile = await _storage.loadProfile();
    themeMode = switch (await _storage.loadThemeMode()) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    walks = await _storage.loadWalks();
    autoPause = await _storage.loadBool('autoPause') ?? true;
    autoFinish = await _storage.loadBool('autoFinish') ?? true;
    walkDetection = await _storage.loadBool('walkDetection') ?? false;
    detectionPromoDismissed =
        await _storage.loadBool('detectionPromoDismissed') ?? false;
    loaded = true;
    notifyListeners();
  }

  Future<void> setProfile(UserProfile p) async {
    profile = p;
    notifyListeners();
    await _storage.saveProfile(p);
  }

  Future<void> setThemeMode(ThemeMode m) async {
    themeMode = m;
    notifyListeners();
    await _storage.saveThemeMode(m.name);
  }

  Future<void> setAutoPause(bool v) async {
    autoPause = v;
    notifyListeners();
    await _storage.saveBool('autoPause', v);
  }

  Future<void> setAutoFinish(bool v) async {
    autoFinish = v;
    notifyListeners();
    await _storage.saveBool('autoFinish', v);
  }

  Future<void> setWalkDetection(bool v) async {
    walkDetection = v;
    if (v) detectionPromoDismissed = true;
    notifyListeners();
    await _storage.saveBool('walkDetection', v);
    if (v) await _storage.saveBool('detectionPromoDismissed', true);
  }

  Future<void> dismissDetectionPromo() async {
    detectionPromoDismissed = true;
    notifyListeners();
    await _storage.saveBool('detectionPromoDismissed', true);
  }

  Future<void> addWalk(Walk w) async {
    walks = [w, ...walks];
    notifyListeners();
    await _storage.saveWalks(walks);
  }

  Future<void> deleteWalk(String id) async {
    walks = walks.where((w) => w.id != id).toList();
    notifyListeners();
    await _storage.saveWalks(walks);
  }

  // ---- İstatistikler / motivasyon ----

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  List<Walk> walksOn(DateTime day) =>
      walks.where((w) => _day(w.startedAt) == _day(day)).toList();

  double distanceOn(DateTime day) =>
      walksOn(day).fold(0.0, (s, w) => s + w.distanceM);

  double kcalOn(DateTime day) => walksOn(day).fold(0.0, (s, w) => s + w.kcal);

  int durationOn(DateTime day) =>
      walksOn(day).fold(0, (s, w) => s + w.durationSec);

  /// Son 7 günün (bugün dahil) km değerleri, eskiden yeniye.
  List<double> last7DaysKm() {
    final today = _day(DateTime.now());
    return List.generate(7, (i) {
      final d = today.subtract(Duration(days: 6 - i));
      return distanceOn(d) / 1000.0;
    });
  }

  /// Arka arkaya yürüyüş yapılan gün sayısı (bugün henüz yürünmediyse dünden
  /// itibaren sayılır, seri bozulmaz).
  int get streak {
    final days = walks.map((w) => _day(w.startedAt)).toSet();
    var d = _day(DateTime.now());
    if (!days.contains(d)) d = d.subtract(const Duration(days: 1));
    var count = 0;
    while (days.contains(d)) {
      count++;
      d = d.subtract(const Duration(days: 1));
    }
    return count;
  }

  double get totalKm => walks.fold(0.0, (s, w) => s + w.distanceM) / 1000.0;
  double get totalKcal => walks.fold(0.0, (s, w) => s + w.kcal);
  double get longestKm => walks.isEmpty
      ? 0
      : walks.map((w) => w.distanceM).reduce((a, b) => a > b ? a : b) / 1000;
  double get bestAvgSpeed => walks
      .where((w) => w.distanceM > 500)
      .fold(0.0, (m, w) => w.avgSpeedKmh > m ? w.avgSpeedKmh : m);
}

/// Widget ağacına AppState'i taşır.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
