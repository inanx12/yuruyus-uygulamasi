/// Rota üzerindeki tek bir GPS noktası.
class TrackPoint {
  const TrackPoint({
    required this.lat,
    required this.lng,
    required this.altitude,
    required this.distance,
    required this.elapsedSec,
    required this.grade,
    required this.speed,
  });

  final double lat;
  final double lng;

  /// Yumuşatılmış yükseklik (m).
  final double altitude;

  /// Başlangıçtan bu noktaya kadar kat edilen mesafe (m).
  final double distance;
  final int elapsedSec;

  /// Bu noktadaki eğim oranı (0.05 = %5).
  final double grade;

  /// Hız (m/s).
  final double speed;

  List<num> toJson() => [
    double.parse(lat.toStringAsFixed(6)),
    double.parse(lng.toStringAsFixed(6)),
    double.parse(altitude.toStringAsFixed(1)),
    double.parse(distance.toStringAsFixed(1)),
    elapsedSec,
    double.parse(grade.toStringAsFixed(3)),
    double.parse(speed.toStringAsFixed(2)),
  ];

  factory TrackPoint.fromJson(List<dynamic> j) => TrackPoint(
    lat: (j[0] as num).toDouble(),
    lng: (j[1] as num).toDouble(),
    altitude: (j[2] as num).toDouble(),
    distance: (j[3] as num).toDouble(),
    elapsedSec: (j[4] as num).toInt(),
    grade: (j[5] as num).toDouble(),
    speed: (j[6] as num).toDouble(),
  );
}

enum Terrain { uphill, flat, downhill }

Terrain terrainOf(double grade) {
  if (grade >= 0.03) return Terrain.uphill;
  if (grade <= -0.03) return Terrain.downhill;
  return Terrain.flat;
}

/// Tamamlanmış bir yürüyüş kaydı.
class Walk {
  Walk({
    required this.id,
    required this.startedAt,
    required this.durationSec,
    required this.distanceM,
    required this.kcal,
    required this.activeKcal,
    required this.maxSpeedMps,
    required this.elevationGainM,
    required this.elevationLossM,
    required this.uphillM,
    required this.flatM,
    required this.downhillM,
    required this.steps,
    required this.points,
    DateTime? endedAt,
  }) : endedAt = endedAt ?? startedAt.add(Duration(seconds: durationSec));

  final String id;
  final DateTime startedAt;
  final int durationSec;
  final double distanceM;
  final double kcal;
  final double activeKcal;
  final double maxSpeedMps;
  final double elevationGainM;
  final double elevationLossM;
  final double uphillM;
  final double flatM;
  final double downhillM;

  /// Adım uzunluğu ile tahmin edilen adım sayısı.
  final int steps;
  final List<TrackPoint> points;

  /// Yürüyüşün bittiği an (duraklamalar dahil). Eski kayıtlarda yoksa
  /// başlangıç + süre kabul edilir.
  final DateTime endedAt;

  double get avgSpeedKmh =>
      durationSec == 0 ? 0 : (distanceM / durationSec) * 3.6;

  /// Ortalama tempo (dk/km).
  double get paceMinPerKm =>
      distanceM < 10 ? 0 : (durationSec / 60.0) / (distanceM / 1000.0);

  double get distanceKm => distanceM / 1000.0;

  Map<String, dynamic> toJson() => {
    'id': id,
    'startedAt': startedAt.toIso8601String(),
    'endedAt': endedAt.toIso8601String(),
    'durationSec': durationSec,
    'distanceM': distanceM,
    'kcal': kcal,
    'activeKcal': activeKcal,
    'maxSpeedMps': maxSpeedMps,
    'elevationGainM': elevationGainM,
    'elevationLossM': elevationLossM,
    'uphillM': uphillM,
    'flatM': flatM,
    'downhillM': downhillM,
    'steps': steps,
    'points': points.map((p) => p.toJson()).toList(),
  };

  factory Walk.fromJson(Map<String, dynamic> j) => Walk(
    id: j['id'] as String,
    startedAt: DateTime.parse(j['startedAt'] as String),
    durationSec: (j['durationSec'] as num).toInt(),
    distanceM: (j['distanceM'] as num).toDouble(),
    kcal: (j['kcal'] as num).toDouble(),
    activeKcal: (j['activeKcal'] as num?)?.toDouble() ?? 0,
    maxSpeedMps: (j['maxSpeedMps'] as num).toDouble(),
    elevationGainM: (j['elevationGainM'] as num).toDouble(),
    elevationLossM: (j['elevationLossM'] as num).toDouble(),
    uphillM: (j['uphillM'] as num).toDouble(),
    flatM: (j['flatM'] as num).toDouble(),
    downhillM: (j['downhillM'] as num).toDouble(),
    steps: (j['steps'] as num?)?.toInt() ?? 0,
    endedAt: j['endedAt'] == null
        ? null
        : DateTime.parse(j['endedAt'] as String),
    points: (j['points'] as List<dynamic>)
        .map((p) => TrackPoint.fromJson(p as List<dynamic>))
        .toList(),
  );
}
