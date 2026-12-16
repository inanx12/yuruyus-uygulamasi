import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../models/user_profile.dart';
import '../models/walk.dart';
import '../services/health_connect.dart';
import '../services/native_bridge.dart';
import '../services/streak.dart';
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

  // ---- Seri ----
  /// Seri gösterilsin mi? Kapalıyken de arka planda hesaplanır, yani
  /// tekrar açıldığında ilerleme kaybolmaz.
  bool streakEnabled = true;
  StreakGoalType goalType = StreakGoalType.either;
  int dailyStepGoal = 8000;

  /// Akşam hatırlatması (varsayılan kapalı).
  bool streakReminder = false;
  int reminderHour = 20;
  int reminderMinute = 0;

  StreakLedger ledger = StreakLedger();

  /// Bugün az önce tamamlandı: kutlama gösterilmeyi bekliyor.
  StreakEvent? pendingCelebration;

  /// Health Connect'ten okunan geçmiş günlerin adımları.
  final Map<String, int> _stepsHistory = {};

  StreakGoal get goal => StreakGoal(
    type: goalType,
    km: profile?.dailyGoalKm ?? 5,
    steps: dailyStepGoal,
  );

  /// Adım bilgisi gerçekten kullanılabilir mi?
  bool get stepsAvailable => healthConnected && hcPermissions.steps;

  DayProgress get todayProgress => DayProgress(
    km: distanceOn(DateTime.now()) / 1000,
    steps: stepsAvailable ? todaySteps : null,
  );

  bool get todayDone => ledger.isDone(DateTime.now());

  int get streak => ledger.streak;

  /// Bugünkü hedefe kalan, okunur metin ("1,8 km ya da 1.760 adım").
  String get remainingText {
    final p = todayProgress;
    final g = goal;
    final parts = <String>[];
    if (g.usesDistance) {
      final km = (g.km - p.km).clamp(0, 999).toDouble();
      parts.add('${km.toStringAsFixed(1).replaceAll('.', ',')} km');
    }
    if (g.usesSteps && p.steps != null) {
      final s = (g.steps - p.steps!).clamp(0, 1 << 30);
      parts.add('${_thousands(s)} adım');
    }
    return parts.join(' ya da ');
  }

  static String _thousands(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return b.toString();
  }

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
    streakEnabled = await _storage.loadBool('streakEnabled') ?? true;
    final rawGoal = await _storage.loadString('goalType');
    goalType = StreakGoalType.values.firstWhere(
      (t) => t.name == rawGoal,
      orElse: () => StreakGoalType.either,
    );
    dailyStepGoal = await _storage.loadInt('dailyStepGoal') ?? 8000;
    streakReminder = await _storage.loadBool('streakReminder') ?? false;
    reminderHour = await _storage.loadInt('reminderHour') ?? 20;
    reminderMinute = await _storage.loadInt('reminderMinute') ?? 0;
    final rawLedger = await _storage.loadString('streakLedger');
    if (rawLedger != null) {
      try {
        ledger = StreakLedger.fromJson(
          jsonDecode(rawLedger) as Map<String, dynamic>,
        );
      } catch (_) {
        ledger = StreakLedger();
      }
    } else {
      ledger = StreakLedger(settledThrough: _initialSettled());
    }
    healthSync = await _storage.loadBool('healthSync') ?? false;
    hcSynced = (await _storage.loadStringList('hcSynced') ?? const []).toSet();
    loaded = true;
    notifyListeners();
    await updateStreak();
  }

  /// İlk kez: seriyi geçmiş yürüyüşlerden (en fazla 60 gün) kur.
  DateTime _initialSettled() {
    final today = _day(DateTime.now());
    if (walks.isEmpty) return today.subtract(const Duration(days: 1));
    final first = walks
        .map((w) => _day(w.startedAt))
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final floor = today.subtract(const Duration(days: 61));
    final start = first.isBefore(floor) ? floor : first;
    return start.subtract(const Duration(days: 1));
  }

  // ---- Seri ----

  bool _updatingStreak = false;

  /// Health Connect durumu bu oturumda en az bir kez okundu mu? Okunmadan
  /// geçmiş günleri kapatırsak adımla tamamlanmış bir gün "kaçırıldı" sayılır.
  bool _hcChecked = false;

  /// Geçmiş günleri kapatır, bugünü değerlendirir, kaydeder ve hatırlatıcıyı
  /// günceller. Açılışta, uygulamaya dönüşte ve her yürüyüşten sonra çağrılır.
  Future<void> updateStreak() async {
    if (_updatingStreak || profile == null) return;
    if (healthSync && goal.usesSteps && !_hcChecked) return;
    _updatingStreak = true;
    try {
      final now = DateTime.now();
      final today = _day(now);
      final settled = ledger.settledThrough;
      final yesterday = today.subtract(const Duration(days: 1));
      final unsettled = settled == null || settled.isBefore(yesterday);
      if (unsettled && goal.usesSteps && stepsAvailable) {
        final from = settled == null
            ? yesterday
            : settled.add(const Duration(days: 1));
        final hc = HealthConnect.instance;
        final history = await hc.stepsByDay(from);
        // Okuma hata verdiyse eksik veriyle günleri kapatma; sonra denenir.
        if (hc.lastError != null) return;
        _stepsHistory.addAll(history);
      }
      ledger.settle(
        now,
        goal,
        (d) => DayProgress(
          km: distanceOn(d) / 1000,
          steps: stepsAvailable ? _stepsHistory[StreakLedger.key(d)] : null,
        ),
      );
      final event = ledger.evaluateToday(now, goal, todayProgress);
      if (event != null) {
        pendingCelebration = event;
        unawaited(NativeBridge.instance.cancelStreakReminder());
      }
      notifyListeners();
      await _storage.saveString('streakLedger', jsonEncode(ledger.toJson()));
      await _syncReminder();
    } finally {
      _updatingStreak = false;
    }
  }

  StreakEvent? takeCelebration() {
    final e = pendingCelebration;
    pendingCelebration = null;
    return streakEnabled ? e : null;
  }

  Future<void> _syncReminder() => NativeBridge.instance.syncStreak({
    'enabled': streakEnabled && streakReminder,
    'hour': reminderHour,
    'minute': reminderMinute,
    'doneDate': todayDone ? StreakLedger.key(DateTime.now()) : null,
    'streak': ledger.streak,
    'shields': ledger.shields,
    'remaining': remainingText,
    'usesSteps': goal.usesSteps && stepsAvailable,
    'goalSteps': dailyStepGoal,
  });

  Future<void> setStreakEnabled(bool v) async {
    streakEnabled = v;
    notifyListeners();
    await _storage.saveBool('streakEnabled', v);
    await _syncReminder();
  }

  Future<void> setGoalType(StreakGoalType t) async {
    goalType = t;
    notifyListeners();
    await _storage.saveString('goalType', t.name);
    await updateStreak();
  }

  Future<void> setDailyStepGoal(int v) async {
    dailyStepGoal = v;
    notifyListeners();
    await _storage.saveInt('dailyStepGoal', v);
    await updateStreak();
  }

  Future<void> setDailyGoalKm(double km) async {
    final p = profile;
    if (p == null) return;
    await setProfile(p.copyWith(dailyGoalKm: km));
    await updateStreak();
  }

  Future<void> setStreakReminder(bool v) async {
    streakReminder = v;
    notifyListeners();
    await _storage.saveBool('streakReminder', v);
    await _syncReminder();
  }

  Future<void> setReminderTime(int hour, int minute) async {
    reminderHour = hour;
    reminderMinute = minute;
    notifyListeners();
    await _storage.saveInt('reminderHour', hour);
    await _storage.saveInt('reminderMinute', minute);
    await _syncReminder();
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
    await updateStreak();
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
    if (!hc.isSupported) {
      _hcChecked = true;
      await updateStreak();
      return;
    }
    hcAvailability = await hc.availability();
    if (hcAvailability == HcAvailability.available && healthSync) {
      hcPermissions = await hc.permissions();
      todaySteps = hcPermissions.steps ? await hc.todaySteps() : null;
    } else {
      hcPermissions = HcPermissions.none;
      todaySteps = null;
    }
    _hcChecked = true;
    notifyListeners();
    await updateStreak();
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
      await updateStreak();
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
