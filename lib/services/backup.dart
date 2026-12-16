import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/user_profile.dart';
import '../models/walk.dart';
import 'streak.dart';

/// Yedek dosyasıyla ilgili, kullanıcıya gösterilebilir hata.
class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Bir yedek dosyasının içeriği.
///
/// Biçim, düz ve okunabilir JSON'dur (istersen Python/pandas ile de
/// açabilirsin). İzin gerektiren özellikler (yürüyüş algılama, Health
/// Connect, hatırlatma) bilerek geri açılmaz: yeni telefonda izinler yok.
class BackupData {
  BackupData({
    required this.createdAt,
    required this.walks,
    this.profile,
    this.settings = const {},
    this.ledger,
    this.featuresOn = const {},
    this.skippedWalks = 0,
  });

  static const format = 'patika-backup';
  static const version = 1;

  final DateTime createdAt;
  final UserProfile? profile;
  final Map<String, Object?> settings;
  final StreakLedger? ledger;
  final List<Walk> walks;

  /// Yedeği alan cihazda açık olan, izin gerektiren özellikler.
  final Map<String, bool> featuresOn;

  /// Okunamayan (bozuk) yürüyüş sayısı.
  final int skippedWalks;

  double get totalKm => walks.fold(0.0, (s, w) => s + w.distanceM) / 1000;

  Map<String, Object?> toJson() => {
    'format': format,
    'version': version,
    'createdAt': createdAt.toIso8601String(),
    'profile': profile?.toJson(),
    'settings': settings,
    'features': featuresOn,
    'streak': ledger?.toJson(),
    'walks': walks.map((w) => w.toJson()).toList(),
  };

  Uint8List encode() => Uint8List.fromList(utf8.encode(jsonEncode(toJson())));

  /// Dosya baytlarından okur; geçersizse [BackupException] fırlatır.
  static BackupData decode(Uint8List bytes) {
    final Object? root;
    try {
      root = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const BackupException(
        'Bu dosya okunamadı. Patika\'nın oluşturduğu .json yedeğini seç.',
      );
    }
    if (root is! Map<String, dynamic> || root['format'] != format) {
      throw const BackupException('Bu bir Patika yedek dosyası değil.');
    }
    final v = (root['version'] as num?)?.toInt() ?? 0;
    if (v > version) {
      throw const BackupException(
        'Bu yedek Patika\'nın daha yeni bir sürümüyle alınmış. Önce '
        'uygulamayı güncelle.',
      );
    }
    final walks = <Walk>[];
    var skipped = 0;
    for (final w in (root['walks'] as List<dynamic>? ?? const [])) {
      try {
        walks.add(Walk.fromJson(w as Map<String, dynamic>));
      } catch (_) {
        skipped++;
      }
    }
    UserProfile? profile;
    try {
      final p = root['profile'];
      if (p is Map<String, dynamic>) profile = UserProfile.fromJson(p);
    } catch (_) {}
    StreakLedger? ledger;
    try {
      final l = root['streak'];
      if (l is Map<String, dynamic>) ledger = StreakLedger.fromJson(l);
    } catch (_) {}
    return BackupData(
      createdAt:
          DateTime.tryParse(root['createdAt'] as String? ?? '') ??
          DateTime.now(),
      profile: profile,
      settings: Map<String, Object?>.from(
        root['settings'] as Map<String, dynamic>? ?? const {},
      ),
      ledger: ledger,
      featuresOn: {
        for (final e
            in (root['features'] as Map<String, dynamic>? ?? const {}).entries)
          e.key: e.value == true,
      },
      walks: walks..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
      skippedWalks: skipped,
    );
  }
}

/// Kimliğe göre birleştirir (aynı yürüyüş iki kez eklenmez), yeniden eskiye.
({List<Walk> walks, int added}) mergeWalks(
  List<Walk> current,
  List<Walk> incoming,
) {
  final ids = current.map((w) => w.id).toSet();
  final add = incoming.where((w) => !ids.contains(w.id)).toList();
  final all = [...current, ...add]
    ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
  return (walks: all, added: add.length);
}

/// Birleştirmede hangi seri defteri kalsın: daha uzun seri; eşitse daha çok
/// kalkan; o da eşitse mevcut olan.
StreakLedger pickLedger(StreakLedger current, StreakLedger? incoming) {
  if (incoming == null) return current;
  if (incoming.streak != current.streak) {
    return incoming.streak > current.streak ? incoming : current;
  }
  return incoming.shields > current.shields ? incoming : current;
}

/// Ağır JSON işini ayrı isolate'te yapar (web'de aynı iş parçacığında).
Future<Uint8List> encodeBackup(BackupData d) => compute(_encode, d);
Uint8List _encode(BackupData d) => d.encode();

Future<BackupData> decodeBackup(Uint8List bytes) =>
    compute(BackupData.decode, bytes);

/// Android dosya seçicisi ve otomatik yedek klasörü (Kotlin: BackupFiles).
class BackupChannel {
  BackupChannel._();
  static final BackupChannel instance = BackupChannel._();
  static const _channel = MethodChannel('patika/native');

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  String? lastError;

  Future<T?> _call<T>(String method, [Object? args]) async {
    lastError = null;
    if (!isSupported) {
      lastError = 'Yedekleme şimdilik yalnızca Android\'de var.';
      return null;
    }
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      lastError = e.message ?? e.code;
      return null;
    }
  }

  /// Kaydetme konumunu sorar. true = kaydedildi, null = vazgeçildi/hata
  /// ([lastError] doluysa hata).
  Future<bool?> save(String name, Uint8List bytes) =>
      _call<bool>('backupSave', {'name': name, 'bytes': bytes});

  /// Dosya seçtirir; vazgeçilirse null.
  Future<Uint8List?> open() => _call<Uint8List>('backupOpen');

  /// Klasör seçtirir: {uri, name}; vazgeçilirse null.
  Future<({String uri, String name})?> pickFolder() async {
    final m = await _call<Map<dynamic, dynamic>>('backupPickFolder');
    if (m == null) return null;
    return (uri: m['uri'] as String, name: m['name'] as String);
  }

  Future<bool> writeToFolder(String uri, String name, Uint8List bytes) async =>
      await _call<bool>('backupWriteFolder', {
        'uri': uri,
        'name': name,
        'bytes': bytes,
      }) ==
      true;

  Future<void> releaseFolder(String uri) =>
      _call<void>('backupReleaseFolder', {'uri': uri});
}
