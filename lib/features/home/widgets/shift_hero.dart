// lib/features/home/widgets/shift_hero.dart
//
// The rider home header, rebuilt as a "shift cockpit":
//   - a big power button: dark ring offline, glowing emerald with radar rings online, amber on break
//   - a live shift timer while online
//   - a glass strip with today's earnings, trips and progress to the daily goal
// Pure presentation: state and actions come in through the constructor.
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';

class ShiftHero extends StatefulWidget {
  final String name; // empty while the profile loads
  final double rating;
  final bool loading;
  final bool isOnline;
  final bool onBreak;
  final DateTime? onlineSince;
  final double todayEarnings;
  final int todayTrips;
  final double dailyGoal;
  final VoidCallback onToggleOnline;
  final VoidCallback onToggleBreak;
  final VoidCallback onEarnings;
  final VoidCallback onNotifications;

  const ShiftHero({
    super.key,
    required this.name,
    required this.rating,
    required this.loading,
    required this.isOnline,
    required this.onBreak,
    required this.onlineSince,
    required this.todayEarnings,
    required this.todayTrips,
    required this.dailyGoal,
    required this.onToggleOnline,
    required this.onToggleBreak,
    required this.onEarnings,
    required this.onNotifications,
  });

  @override
  State<ShiftHero> createState() => _ShiftHeroState();
}

class _ShiftHeroState extends State<ShiftHero> with SingleTickerProviderStateMixin {
  late final AnimationController _radar;
  Timer? _tick;

  bool get _live => widget.isOnline && !widget.onBreak;

  @override
  void initState() {
    super.initState();
    _radar = AnimationController(vsync: this, duration: const Duration(milliseconds: 2800));
    _sync();
  }

  @override
  void didUpdateWidget(covariant ShiftHero old) {
    super.didUpdateWidget(old);
    _sync();
  }

  // Radar and the minute counter only run while online, so an offline home screen is idle.
  void _sync() {
    if (_live) {
      if (!_radar.isAnimating) _radar.repeat();
    } else {
      _radar.stop();
    }
    if (widget.isOnline) {
      _tick ??= Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _tick?.cancel();
      _tick = null;
    }
  }

  @override
  void dispose() {
    _radar.dispose();
    _tick?.cancel();
    super.dispose();
  }

  String get _shiftText {
    final s = widget.onlineSince;
    if (s == null) return 'Shift started';
    final d = DateTime.now().difference(s);
    if (d.inMinutes < 1) return 'Just started';
    final h = d.inHours;
    final m = d.inMinutes % 60;
    return h > 0 ? '${h}h ${m}m online' : '${m}m online';
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final first = widget.name.trim().isEmpty ? '' : widget.name.trim().split(' ').first;
    final Color ring = widget.onBreak ? AppColors.warning : (widget.isOnline ? AppColors.accentMint : Colors.white54);
    final String label = !widget.isOnline ? 'GO ONLINE' : (widget.onBreak ? 'ON BREAK' : 'ONLINE');
    final String hint = !widget.isOnline
        ? 'Tap to start receiving jobs'
        : widget.onBreak
            ? 'Offers are paused'
            : _shiftText;
    final progress = widget.dailyGoal <= 0 ? 0.0 : (widget.todayEarnings / widget.dailyGoal).clamp(0.0, 1.0);

    return Container(
      padding: EdgeInsets.fromLTRB(20, top + 12, 20, 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.primaryDeep, Color(0xFF065F46), Color(0xFF0B7A5A)],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
      ),
      child: Column(children: [
        // ── Greeting row ─────────────────────────────────────────────
        Row(children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.14),
              border: Border.all(color: Colors.white.withOpacity(0.3)),
            ),
            child: Text(first.isEmpty ? '?' : first[0].toUpperCase(),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Welcome back', style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12)),
              widget.loading || first.isEmpty
                  ? Container(
                      width: 90,
                      height: 16,
                      margin: const EdgeInsets.only(top: 3),
                      decoration: BoxDecoration(color: Colors.white.withOpacity(0.18), borderRadius: BorderRadius.circular(6)),
                    )
                  : Row(children: [
                      Flexible(
                        child: Text(first,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                      ),
                      if (widget.rating > 0) ...[
                        const SizedBox(width: 8),
                        const Icon(Icons.star_rounded, color: Color(0xFFFBBF24), size: 15),
                        const SizedBox(width: 2),
                        Text(widget.rating.toStringAsFixed(1),
                            style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
                      ],
                    ]),
            ]),
          ),
          IconButton(
            onPressed: widget.onNotifications,
            icon: const Icon(Icons.notifications_none_rounded, color: Colors.white),
            tooltip: 'Notifications',
          ),
        ]),
        const SizedBox(height: 18),

        // ── Power button with radar ──────────────────────────────────
        SizedBox(
          width: 220,
          height: 220,
          child: Stack(alignment: Alignment.center, children: [
            AnimatedBuilder(
              animation: _radar,
              builder: (_, __) => CustomPaint(
                size: const Size(220, 220),
                painter: _RadarPainter(progress: _radar.value, color: AppColors.accentMint, active: _live),
              ),
            ),
            GestureDetector(
              onTap: widget.onToggleOnline,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOut,
                width: 132,
                height: 132,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: widget.isOnline
                      ? (widget.onBreak
                          ? const LinearGradient(colors: [Color(0xFFFBBF24), Color(0xFFD97706)], begin: Alignment.topLeft, end: Alignment.bottomRight)
                          : AppColors.brightGradient)
                      : null,
                  color: widget.isOnline ? null : Colors.white.withOpacity(0.08),
                  border: Border.all(color: ring, width: widget.isOnline ? 0 : 3),
                  boxShadow: [
                    if (widget.isOnline)
                      BoxShadow(color: ring.withOpacity(0.55), blurRadius: 36, spreadRadius: 2),
                  ],
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(widget.onBreak ? Icons.free_breakfast_rounded : Icons.power_settings_new_rounded,
                      size: 44, color: Colors.white),
                  const SizedBox(height: 4),
                  Text(label,
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                ]),
              ),
            ),
          ]),
        ),
        Text(hint, style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 13, fontWeight: FontWeight.w600)),
        if (widget.isOnline) ...[
          const SizedBox(height: 10),
          GestureDetector(
            onTap: widget.onToggleBreak,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.14),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withOpacity(0.3)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(widget.onBreak ? Icons.play_arrow_rounded : Icons.free_breakfast_outlined, size: 16, color: Colors.white),
                const SizedBox(width: 6),
                Text(widget.onBreak ? 'Resume' : 'Take a break',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ],
        const SizedBox(height: 20),

        // ── Today strip ──────────────────────────────────────────────
        GestureDetector(
          onTap: widget.onEarnings,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withOpacity(0.22)),
            ),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text("Today's earnings", style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 11.5, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text('KES ${widget.todayEarnings.toStringAsFixed(0)}',
                        style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -0.5)),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${widget.todayTrips}', style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
                  Text(widget.todayTrips == 1 ? 'trip' : 'trips',
                      style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 11.5, fontWeight: FontWeight.w600)),
                ]),
              ]),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: Colors.white.withOpacity(0.15),
                  valueColor: const AlwaysStoppedAnimation(AppColors.accentMint),
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  progress >= 1
                      ? 'Daily goal reached. Nice work!'
                      : 'KES ${(widget.dailyGoal - widget.todayEarnings).clamp(0, widget.dailyGoal).toStringAsFixed(0)} to your daily goal',
                  style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _RadarPainter extends CustomPainter {
  final double progress;
  final Color color;
  final bool active;
  _RadarPainter({required this.progress, required this.color, required this.active});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const base = 66.0; // the button radius
    final maxR = size.width / 2;
    // A faint static ring so the button never floats alone.
    canvas.drawCircle(
      c,
      base + 14,
      Paint()
        ..color = Colors.white.withOpacity(0.07)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    if (!active) return;
    for (var i = 0; i < 3; i++) {
      final t = (progress + i / 3) % 1.0;
      final r = base + (maxR - base) * t;
      canvas.drawCircle(
        c,
        math.min(r, maxR),
        Paint()
          ..color = color.withOpacity((1 - t) * 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) => old.progress != progress || old.active != active;
}
