import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../models/user_profile.dart';
import '../models/walk.dart';
import '../services/activity.dart';
import '../services/backup.dart';
import '../services/health_connect.dart';
import '../services/native_bridge.dart';
import '../services/reminders.dart';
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

  // ---- Hatırlatmalar ----
  /// Yürüyüş hatırlatmaları (varsayılan kapalı).
  bool remindersOn = false;

  /// En fazla [maxReminders] saat.
  List<ReminderSlot> reminders = const [ReminderSlot(hour: 19, minute: 0)];
  static const maxReminders = 3;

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

  // ---- Yedekleme ----
  /// Otomatik yedek klasörü (Android SAF ağaç adresi) ve görünen adı.
  String? autoBackupUri;
  String? autoBackupFolder;
  DateTime? lastBackupAt;

  /// Son otomatik yedek denemesi başarısızsa nedeni.
  String? autoBackupError;

  static const autoBackupFileName = 'Patika-otomatik-yedek.json';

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

  // ---- Günlük aktivite (10 dakikalık adımlar) ----
  Map<DateTime, int> _todayBuckets = const {};
  DateTime? _todayBucketsDay;

  /// Geçmiş günler değişmez; ekranda gün değiştirirken tekrar okumayalım.
  final Map<DateTime, Map<DateTime, int>> _bucketCache = {};

  /// Bugünün saat saat aktivitesi (ana sayfadaki küçük grafik).
  DayActivity? get todayActivity {
    final p = profile;
    if (p == null) return null;
    final d = _day(DateTime.now());
    return DayActivity.build(
      day: d,
      buckets: stepsAvailable && _todayBucketsDay == d
          ? _todayBuckets
          : const {},
      walks: walks,
      profile: p,
      hasSteps: stepsAvailable,
    );
  }

  /// Bir günün aktivitesi; adımlar Health Connect'ten okunur.
  Future<DayActivity?> activityFor(DateTime day) async {
    final p = profile;
    if (p == null) return null;
    final d = _day(day);
    final today = _day(DateTime.now());
    var buckets = const <DateTime, int>{};
    if (stepsAvailable) {
      if (d == today) {
        await _loadTodayBuckets();
        buckets = _todayBuckets;
      } else {
        final cached = _bucketCache[d];
        if (cached != null) {
          buckets = cached;
        } else {
          final hc = HealthConnect.instance;
          buckets = await hc.stepsBuckets(d, _nextDay(d));
          if (hc.lastError == null) _bucketCache[d] = buckets;
        }
      }
    }
    return DayActivity.build(
      day: d,
      buckets: buckets,
      walks: walks,
      profile: p,
      hasSteps: stepsAvailable,
    );
  }

  Future<void> _loadTodayBuckets() async {
    final d = _day(DateTime.now());
    final hc = HealthConnect.instance;
    final b = await hc.stepsBuckets(d, _nextDay(d));
    if (hc.lastError != null) return;
    _todayBuckets = b;
    _todayBucketsDay = d;
    notifyListeners();
  }

  static DateTime _nextDay(DateTime d) => DateTime(d.year, d.month, d.day + 1);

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
    // v1.0.7-1.0.8'deki tek "akşam hatırlatması" yeni yapıya taşınır.
    remindersOn =
        await _storage.loadBool('remindersOn') ??
        await _storage.loadBool('streakReminder') ??
        false;
    final rawReminders = await _storage.loadString('reminders');
    if (rawReminders != null) {
      try {
        reminders = ReminderSlot.listFromJson(jsonDecode(rawReminders));
      } catch (_) {}
    } else {
      final h = await _storage.loadInt('reminderHour');
      if (h != null) {
        reminders = [
          ReminderSlot(
            hour: h,
            minute: await _storage.loadInt('reminderMinute') ?? 0,
          ),
        ];
      }
    }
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
    String? nonEmpty(String? v) => (v == null || v.isEmpty) ? null : v;
    autoBackupUri = nonEmpty(await _storage.loadString('autoBackupUri'));
    autoBackupFolder = nonEmpty(await _storage.loadString('autoBackupFolder'));
    autoBackupError = nonEmpty(await _storage.loadString('autoBackupError'));
    lastBackupAt = DateTime.tryParse(
      await _storage.loadString('lastBackupAt') ?? '',
    );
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
        unawaited(NativeBridge.instance.cancelReminder());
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

  /// Hatırlatıcıya güncel durumu iletir. Bildirim metni, bildirim anında bu
  /// bilgiyle (ve mümkünse canlı adım sayısıyla) seçilir.
  Future<void> _syncReminder() {
    final now = DateTime.now();
    final habits = WalkHabits.from(walks, now);
    final p = todayProgress;
    return NativeBridge.instance.syncReminders({
      'enabled': remindersOn && reminders.isNotEmpty,
      'slots': [for (final r in reminders) r.toJson()],
      'name': (profile?.name ?? '').trim().split(RegExp(r'\s+')).first,
      'streakOn': streakEnabled,
      'streak': ledger.streak,
      'shields': ledger.shields,
      'towardShield': ledger.towardShield,
      'doneDate': todayDone ? StreakLedger.key(now) : null,
      'dataDate': StreakLedger.key(now),
      'goalKm': goal.km,
      'todayKm': p.km,
      'usesKm': goal.usesDistance,
      'usesSteps': goal.usesSteps,
      'goalSteps': dailyStepGoal,
      'todaySteps': p.steps ?? -1,
      'lastWalkDate': habits.lastWalkDate == null
          ? null
          : StreakLedger.key(habits.lastWalkDate!),
      'lastWalkEnd': habits.lastWalkEnd?.millisecondsSinceEpoch ?? 0,
      'weekKm': habits.weekKm,
      'avgKmh': habits.avgKmh,
    });
  }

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

  Future<void> setRemindersOn(bool v) async {
    remindersOn = v;
    notifyListeners();
    await _storage.saveBool('remindersOn', v);
    await _syncReminder();
  }

  Future<void> _saveReminders(List<ReminderSlot> list) async {
    reminders = List.unmodifiable(list);
    notifyListeners();
    await _storage.saveString(
      'reminders',
      jsonEncode([for (final r in reminders) r.toJson()]),
    );
    await _syncReminder();
  }

  /// Yeni saat ekler; dolu saatlerle çakışmayan makul bir saat önerir.
  Future<void> addReminder() async {
    if (reminders.length >= maxReminders) return;
    const candidates = [19, 12, 8, 21, 17, 10];
    final used = reminders.map((r) => r.hour).toSet();
    final h = candidates.firstWhere((c) => !used.contains(c), orElse: () => 18);
    await _saveReminders([...reminders, ReminderSlot(hour: h, minute: 0)]);
  }

  Future<void> updateReminder(int i, ReminderSlot slot) async {
    if (i < 0 || i >= reminders.length) return;
    final list = List.of(reminders)..[i] = slot;
    await _saveReminders(list);
  }

  Future<void> removeReminder(int i) async {
    if (i < 0 || i >= reminders.length) return;
    final list = List.of(reminders)..removeAt(i);
    await _saveReminders(list);
    if (list.isEmpty) await setRemindersOn(false);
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
    unawaited(runAutoBackup());
  }

  Future<void> deleteWalk(String id) async {
    walks = walks.where((w) => w.id != id).toList();
    notifyListeners();
    await _storage.saveWalks(walks);
    if (hcSynced.remove(id)) {
      await _storage.saveStringList('hcSynced', hcSynced.toList());
      if (healthConnected) await HealthConnect.instance.deleteWalk(id);
    }
    unawaited(runAutoBackup());
  }

  // ---- Yedekleme ----

  /// Şu anki verinin yedeği.
  BackupData snapshot() => BackupData(
    createdAt: DateTime.now(),
    profile: profile,
    settings: {
      'themeMode': themeMode.name,
      'autoPause': autoPause,
      'autoFinish': autoFinish,
      'detectionPromoDismissed': detectionPromoDismissed,
      'streakEnabled': streakEnabled,
      'goalType': goalType.name,
      'dailyStepGoal': dailyStepGoal,
      'reminders': [for (final r in reminders) r.toJson()],
    },
    featuresOn: {
      'walkDetection': walkDetection,
      'healthConnect': healthSync,
      'reminders': remindersOn,
    },
    ledger: ledger,
    walks: walks,
  );

  Future<void> _markBackedUp() async {
    lastBackupAt = DateTime.now();
    notifyListeners();
    await _storage.saveString('lastBackupAt', lastBackupAt!.toIso8601String());
  }

  /// Yedek dosyası oluşturur; konumu kullanıcı seçer.
  /// true = kaydedildi, false = hata, null = vazgeçildi.
  Future<bool?> exportBackup() async {
    final bytes = await encodeBackup(snapshot());
    final name = 'Patika-yedek-${StreakLedger.key(DateTime.now())}.json';
    final ch = BackupChannel.instance;
    final ok = await ch.save(name, bytes);
    if (ok == true) {
      await _markBackedUp();
      return true;
    }
    return ch.lastError == null ? null : false;
  }

  /// Yedeği uygular.
  ///
  /// [replace] false (birleştir): mevcut her şey kalır, yedekteki eksik
  /// yürüyüşler eklenir, daha uzun seri korunur.
  /// [replace] true: profil, ayarlar, yürüyüşler ve seri yedektekiyle değişir.
  Future<RestoreResult> restoreBackup(
    BackupData d, {
    required bool replace,
  }) async {
    final int added;
    if (replace) {
      added = d.walks.length;
      walks = List.of(d.walks)
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
      if (d.profile != null) {
        profile = d.profile;
        await _storage.saveProfile(d.profile!);
      }
      await _applySettings(d.settings);
      ledger = d.ledger ?? StreakLedger(settledThrough: _initialSettled());
      final ids = walks.map((w) => w.id).toSet();
      hcSynced = hcSynced.where(ids.contains).toSet();
    } else {
      final m = mergeWalks(walks, d.walks);
      added = m.added;
      walks = m.walks;
      if (profile == null && d.profile != null) {
        profile = d.profile;
        await _storage.saveProfile(d.profile!);
      }
      ledger = pickLedger(ledger, d.ledger);
    }
    notifyListeners();
    await _storage.saveWalks(walks);
    await _storage.saveStringList('hcSynced', hcSynced.toList());
    await _storage.saveString('streakLedger', jsonEncode(ledger.toJson()));
    // Yedekten bu yana geçen günleri kapat; Health Connect bağlıysa yeni
    // yürüyüşleri oraya da yaz (clientRecordId sayesinde kopya olmaz).
    await refreshHealth();
    unawaited(runAutoBackup());
    return RestoreResult(
      added: added,
      total: walks.length,
      reEnable: [
        if (d.featuresOn['walkDetection'] == true && !walkDetection)
          'yürüyüş algılama',
        if (d.featuresOn['healthConnect'] == true && !healthConnected)
          'Health Connect',
        if ((d.featuresOn['reminders'] == true ||
                d.featuresOn['streakReminder'] == true) &&
            !remindersOn)
          'hatırlatmalar',
      ],
    );
  }

  Future<void> _applySettings(Map<String, Object?> m) async {
    T? get<T>(String k) => m[k] is T ? m[k] as T : null;
    final theme = get<String>('themeMode');
    if (theme != null) {
      themeMode = ThemeMode.values.firstWhere(
        (t) => t.name == theme,
        orElse: () => themeMode,
      );
      await _storage.saveThemeMode(themeMode.name);
    }
    Future<void> b(String k, void Function(bool) set) async {
      final v = get<bool>(k);
      if (v == null) return;
      set(v);
      await _storage.saveBool(k, v);
    }

    Future<void> i(String k, void Function(int) set) async {
      final v = get<num>(k)?.toInt();
      if (v == null) return;
      set(v);
      await _storage.saveInt(k, v);
    }

    await b('autoPause', (v) => autoPause = v);
    await b('autoFinish', (v) => autoFinish = v);
    await b('detectionPromoDismissed', (v) => detectionPromoDismissed = v);
    await b('streakEnabled', (v) => streakEnabled = v);
    await i('dailyStepGoal', (v) => dailyStepGoal = v);
    final slots = m['reminders'];
    if (slots is List) {
      reminders = ReminderSlot.listFromJson(slots);
      await _storage.saveString(
        'reminders',
        jsonEncode([for (final r in reminders) r.toJson()]),
      );
    } else if (get<num>('reminderHour') != null) {
      // v1.0.8 yedeği: tek akşam hatırlatması.
      reminders = [
        ReminderSlot(
          hour: get<num>('reminderHour')!.toInt().clamp(0, 23),
          minute: (get<num>('reminderMinute')?.toInt() ?? 0).clamp(0, 59),
        ),
      ];
      await _storage.saveString(
        'reminders',
        jsonEncode([for (final r in reminders) r.toJson()]),
      );
    }
    final gt = get<String>('goalType');
    if (gt != null) {
      goalType = StreakGoalType.values.firstWhere(
        (t) => t.name == gt,
        orElse: () => goalType,
      );
      await _storage.saveString('goalType', goalType.name);
    }
  }

  /// Otomatik yedek klasörünü seçtirir ve ilk yedeği hemen yazar.
  /// true = açıldı, null = vazgeçildi, false = hata ([autoBackupError]).
  Future<bool?> enableAutoBackup() async {
    final ch = BackupChannel.instance;
    final folder = await ch.pickFolder();
    if (folder == null) {
      autoBackupError = ch.lastError;
      notifyListeners();
      return ch.lastError == null ? null : false;
    }
    final old = autoBackupUri;
    if (old != null && old != folder.uri) await ch.releaseFolder(old);
    autoBackupUri = folder.uri;
    autoBackupFolder = folder.name;
    await _storage.saveString('autoBackupUri', folder.uri);
    await _storage.saveString('autoBackupFolder', folder.name);
    return runAutoBackup();
  }

  Future<void> disableAutoBackup() async {
    final uri = autoBackupUri;
    if (uri != null) await BackupChannel.instance.releaseFolder(uri);
    autoBackupUri = null;
    autoBackupFolder = null;
    autoBackupError = null;
    notifyListeners();
    await _storage.saveString('autoBackupUri', '');
    await _storage.saveString('autoBackupFolder', '');
    await _storage.saveString('autoBackupError', '');
  }

  bool _autoBackingUp = false;

  /// Klasör seçildiyse güncel yedeği oraya yazar (her yürüyüşten sonra).
  Future<bool> runAutoBackup() async {
    final uri = autoBackupUri;
    if (uri == null || uri.isEmpty || _autoBackingUp) return false;
    _autoBackingUp = true;
    try {
      final bytes = await encodeBackup(snapshot());
      final ch = BackupChannel.instance;
      final ok = await ch.writeToFolder(uri, autoBackupFileName, bytes);
      autoBackupError = ok
          ? null
          : (ch.lastError ?? 'Yedek klasörüne yazılamadı');
      await _storage.saveString('autoBackupError', autoBackupError ?? '');
      if (ok) {
        await _markBackedUp();
      } else {
        notifyListeners();
      }
      return ok;
    } finally {
      _autoBackingUp = false;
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
      if (hcPermissions.steps) await _loadTodayBuckets();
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
      await _loadTodayBuckets();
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

/// Geri yükleme sonucu.
class RestoreResult {
  const RestoreResult({
    required this.added,
    required this.total,
    required this.reEnable,
  });

  /// Eklenen (birleştirmede) ya da yüklenen yürüyüş sayısı.
  final int added;
  final int total;

  /// Yedekte açık olan ama izin gerektirdiği için yeniden açılması gerekenler.
  final List<String> reEnable;
}
