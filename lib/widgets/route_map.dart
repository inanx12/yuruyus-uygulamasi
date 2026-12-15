import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models/walk.dart';
import '../theme.dart';
import 'common.dart';

/// OpenStreetMap tabanlı rota haritası. Rota çizgisi eğime göre renklenir:
/// kırmızı = yokuş yukarı, yeşil = düz, mavi = yokuş aşağı.
class RouteMap extends StatelessWidget {
  const RouteMap({
    super.key,
    required this.points,
    this.current,
    this.controller,
    this.interactive = true,
    this.fit = false,
    this.onUserGesture,
  });

  final List<TrackPoint> points;
  final LatLng? current;
  final MapController? controller;
  final bool interactive;
  final bool fit;
  final VoidCallback? onUserGesture;

  static const _fallbackCenter = LatLng(39.9334, 32.8597); // Ankara

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final latLngs = points.map((p) => LatLng(p.lat, p.lng)).toList();
    final center =
        current ?? (latLngs.isNotEmpty ? latLngs.last : _fallbackCenter);

    return Stack(
      children: [
        FlutterMap(
          mapController: controller,
          options: MapOptions(
            initialCenter: center,
            initialZoom: 16.5,
            maxZoom: 19,
            backgroundColor: isDark
                ? const Color(0xFF1B1E22)
                : const Color(0xFFE8ECE6),
            initialCameraFit: fit && latLngs.length >= 2
                ? CameraFit.coordinates(
                    coordinates: latLngs,
                    padding: const EdgeInsets.all(36),
                    maxZoom: 17,
                  )
                : null,
            interactionOptions: InteractionOptions(
              flags: interactive
                  ? InteractiveFlag.all & ~InteractiveFlag.rotate
                  : InteractiveFlag.none,
            ),
            onPositionChanged: (_, hasGesture) {
              if (hasGesture) onUserGesture?.call();
            },
          ),
          children: [
            TileLayer(
              urlTemplate: isDark
                  ? 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}@2x.png'
                  : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              subdomains: isDark ? const ['a', 'b', 'c', 'd'] : const [],
              userAgentPackageName: 'io.github.inanx12.patika',
              maxNativeZoom: isDark ? 20 : 19,
            ),
            PolylineLayer(polylines: _coloredSegments()),
            MarkerLayer(
              markers: [
                if (latLngs.isNotEmpty && (current == null || fit))
                  Marker(
                    point: latLngs.first,
                    width: 22,
                    height: 22,
                    child: _dot(AppColors.green, Icons.flag_rounded),
                  ),
                if (fit && latLngs.length >= 2)
                  Marker(
                    point: latLngs.last,
                    width: 22,
                    height: 22,
                    child: _dot(AppColors.kcal, Icons.sports_score_rounded),
                  ),
                if (current != null)
                  Marker(
                    point: current!,
                    width: 30,
                    height: 30,
                    child: const _PulsingDot(),
                  ),
              ],
            ),
          ],
        ),
        Positioned(
          right: 6,
          bottom: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: (isDark ? Colors.black : Colors.white).withValues(
                alpha: 0.6,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              isDark ? '© OpenStreetMap © CARTO' : '© OpenStreetMap',
              style: TextStyle(
                fontSize: 9,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Ardışık aynı eğim sınıfındaki noktaları tek çizgide birleştirir.
  List<Polyline> _coloredSegments() {
    if (points.length < 2) return const [];
    final out = <Polyline>[];
    var current = <LatLng>[LatLng(points.first.lat, points.first.lng)];
    var terrain = terrainOf(points[1].grade);
    for (var i = 1; i < points.length; i++) {
      final p = points[i];
      final t = terrainOf(p.grade);
      final ll = LatLng(p.lat, p.lng);
      if (t != terrain) {
        current.add(ll);
        out.add(_line(current, terrain));
        current = [ll];
        terrain = t;
      } else {
        current.add(ll);
      }
    }
    if (current.length >= 2) out.add(_line(current, terrain));
    return out;
  }

  Polyline _line(List<LatLng> pts, Terrain t) => Polyline(
    points: pts,
    strokeWidth: 6,
    color: colorForGrade(switch (t) {
      Terrain.uphill => 0.1,
      Terrain.downhill => -0.1,
      Terrain.flat => 0,
    }),
    borderStrokeWidth: 2,
    borderColor: Colors.black.withValues(alpha: 0.25),
  );

  Widget _dot(Color c, IconData icon) => Container(
    decoration: BoxDecoration(
      color: c,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2),
    ),
    child: Icon(icon, size: 12, color: Colors.white),
  );
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot();

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 30 * _c.value,
            height: 30 * _c.value,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.speed.withValues(alpha: 0.5 * (1 - _c.value)),
            ),
          ),
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.speed,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [
                BoxShadow(color: Colors.black26, blurRadius: 6),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
