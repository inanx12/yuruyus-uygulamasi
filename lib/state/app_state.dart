import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/user_profile.dart';
import '../models/walk.dart';
import '../services/health_connect.dart';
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

  // ---- Health Connect ----
  HcAvailability hcAvailability = HcAvailability.unavailable;
  HcPermissions hcPermissions = HcPermissions.none;

  /// Kullanıcı Health Connect'e bağlanmayı seçti mi?
  bool healthSync = false;

  /// Health Connect'e yazılmış yürüyüşlerin kimlikleri.
  Set<String> hcSynced = {};

  /// Bugünkü toplam adım (Health Connect'ten; bağlı değilse null).
  int? todaySteps;

  /// İzin ekranı açılamadıysa nedeni (reddetmekten farklı bir durum).
  String? hcRequestError;

  bool get healthConnected => healthSync && hcPermissions.any;

  int get unsyncedWalkCount =>
      walks.where((w) => !hcSynced.contains(w.id)).length;

  bool isSynced(Walk w) => healthConnected && hcSynced.contains(w.id);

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
    healthSync = await _storage.loadBool('healthSync') ?? false;
    hcSynced = (await _storage.loadStringList('hcSynced') ?? const []).toSet();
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
    // Health Connect'e yazmayı beklemeden ekrana dönüyoruz.
    unawaited(_syncWalk(w));
  }

  Future<void> deleteWalk(String id) async {
    walks = walks.where((w) => w.id != id).toList();
    notifyListeners();
    await _storage.saveWalks(walks);
    if (hcSynced.remove(id)) {
      await _storage.saveStringList('hcSynced', hcSynced.toList());
      if (healthConnected) await HealthConnect.instance.deleteWalk(id);
    }
  }

  // ---- Health Connect ----

  /// Cihaz durumu, izinler ve bugünkü adımı tazeler (açılışta ve uygulamaya
  /// her dönüşte). İzinler Health Connect'ten kaldırıldıysa bunu da görür.
  Future<void> refreshHealth() async {
    final hc = HealthConnect.instance;
    if (!hc.isSupported) return;
    hcAvailability = await hc.availability();
    if (hcAvailability == HcAvailability.available && healthSync) {
      hcPermissions = await hc.permissions();
      todaySteps = hcPermissions.steps ? await hc.todaySteps() : null;
    } else {
      hcPermissions = HcPermissions.none;
      todaySteps = null;
    }
    notifyListeners();
    if (hcPermissions.write && unsyncedWalkCount > 0) await syncAllWalks();
  }

  /// İzin ister; verildiyse geçmiş yürüyüşleri aktarır. Aktarılan sayıyı döner.
  Future<(HcPermissions, int)> connectHealth() async {
    final hc = HealthConnect.instance;
    final p = await hc.requestPermissions();
    hcRequestError = hc.lastError;
    hcPermissions = p;
    if (p.any) {
      healthSync = true;
      await _storage.saveBool('healthSync', true);
    }
    notifyListeners();
    var synced = 0;
    if (p.write) synced = await syncAllWalks();
    if (p.steps) {
      todaySteps = await hc.todaySteps();
      notifyListeners();
    }
    return (p, synced);
  }

  Future<void> disconnectHealth() async {
    await HealthConnect.instance.revoke();
    healthSync = false;
    hcPermissions = HcPermissions.none;
    todaySteps = null;
    hcSynced = {};
    notifyListeners();
    await _storage.saveBool('healthSync', false);
    await _storage.saveStringList('hcSynced', const []);
  }

  bool _syncing = false;

  /// Henüz yazılmamış tüm yürüyüşleri yazar (eskiden yeniye).
  Future<int> syncAllWalks() async {
    if (_syncing) return 0;
    _syncing = true;
    var count = 0;
    try {
      for (final w in walks.reversed.toList()) {
        if (hcSynced.contains(w.id)) continue;
        if (!await HealthConnect.instance.writeWalk(w)) break;
        hcSynced.add(w.id);
        count++;
      }
    } finally {
      _syncing = false;
    }
    if (count > 0) {
      notifyListeners();
      await _storage.saveStringList('hcSynced', hcSynced.toList());
    }
    return count;
  }

  Future<void> _syncWalk(Walk w) async {
    if (!healthSync || !hcPermissions.write) return;
    if (await HealthConnect.instance.writeWalk(w)) {
      hcSynced.add(w.id);
      notifyListeners();
      await _storage.saveStringList('hcSynced', hcSynced.toList());
    }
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
