import 'package:flutter/material.dart';
import '../core/native.dart';
import 'control_cards.dart';
import 'island_controller.dart';
import 'island_parts.dart';
import 'notification_hub.dart';

const TextStyle _white = TextStyle(color: Colors.white, decoration: TextDecoration.none, fontWeight: FontWeight.w500);

/// Camera-sized state: icon on the left, tiny live glyph on the right.
class ActivityCompact extends StatelessWidget {
  const ActivityCompact({super.key, required this.activity});
  final IslandActivity activity;

  @override
  Widget build(BuildContext context) {
    if (activity.id.startsWith('sys_')) {
      // system event (ringer mode etc): icon left, short label right
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(children: <Widget>[
            ActivityBadge(activity: activity, size: 22),
            const Spacer(),
            Text(activity.title, maxLines: 1, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700, decoration: TextDecoration.none)),
          ]),
        ),
      );
    }
    Widget trailing;
    switch (activity.kind) {
      case ActivityKind.media:
        trailing = EqualizerBars(playing: activity.playing, color: activity.accent);
        break;
      case ActivityKind.charging:
        trailing = Icon(Icons.bolt_rounded, size: 18, color: activity.accent);
        break;
      case ActivityKind.progress:
        trailing = RingProgress(value: activity.progress, size: 20, color: activity.accent);
        break;
      case ActivityKind.control:
        trailing = const Icon(Icons.tune_rounded, size: 16, color: Colors.white70);
        break;
      case ActivityKind.notification:
        trailing = Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: activity.accent, shape: BoxShape.circle),
        );
        break;
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: <Widget>[
          ActivityBadge(activity: activity, size: 22),
          const Spacer(),
          SizedBox(width: 24, height: 24, child: Center(child: trailing)),
        ]),
      ),
    );
  }
}

/// Banner state shown when something new arrives.
class ActivityAlert extends StatelessWidget {
  const ActivityAlert({super.key, required this.activity});
  final IslandActivity activity;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 18, 0),
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: <Widget>[
        ActivityBadge(activity: activity, size: 46),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(activity.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _white.copyWith(fontSize: 15, fontWeight: FontWeight.w700)),
              if (activity.subtitle.isNotEmpty)
                Text(activity.subtitle,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: _white.copyWith(fontSize: 13, color: Colors.white70, height: 1.15)),
            ],
          ),
        ),
        if (activity.kind == ActivityKind.media) EqualizerBars(playing: activity.playing, color: activity.accent, height: 18),
        if (activity.kind == ActivityKind.progress) RingProgress(value: activity.progress, size: 28, color: activity.accent),
        if (activity.kind == ActivityKind.charging) Icon(Icons.bolt_rounded, color: activity.accent, size: 28),
      ]),
      ),
    );
  }
}

/// Fully expanded card (long-press / tap).
class ActivityExpanded extends StatelessWidget {
  const ActivityExpanded({super.key, required this.activity, required this.onClose});
  final IslandActivity activity;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    switch (activity.kind) {
      case ActivityKind.media:
        return _media();
      case ActivityKind.charging:
        return _charging();
      case ActivityKind.control:
        return ControlsPanel(id: activity.id);
      case ActivityKind.progress:
      case ActivityKind.notification:
        return _notification();
    }
  }

  Widget _notification() {
    final n = activity.notification;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Row(children: <Widget>[
          ActivityBadge(activity: activity, size: 26),
          const SizedBox(width: 9),
          Expanded(child: Text(activity.appName, maxLines: 1, style: _white.copyWith(fontSize: 13, color: Colors.white60))),
          if (n != null) Text(timeLabel(n.when), style: _white.copyWith(fontSize: 12, color: Colors.white54)),
        ]),
        const SizedBox(height: 10),
        Text(activity.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _white.copyWith(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 3),
        Expanded(
          child: Text(activity.subtitle,
              maxLines: 3, overflow: TextOverflow.ellipsis, style: _white.copyWith(fontSize: 14, color: Colors.white70, height: 1.2)),
        ),
        if (activity.progress >= 0) ...<Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: activity.progress, minHeight: 4, color: activity.accent, backgroundColor: Colors.white24),
          ),
          const SizedBox(height: 10),
        ],
        Row(children: <Widget>[
          IslandButton(
            label: 'Dismiss',
            onTap: () {
              IslandController.i.dismiss(activity.id);
              if (n != null) NotificationHub.i.remove(n.key);
              onClose();
            },
          ),
          const SizedBox(width: 10),
          Expanded(
            child: IslandButton(
              label: 'Open',
              color: activity.accent.withAlpha(210),
              onTap: () {
                if (n != null) NotificationHub.i.open(n);
                IslandController.i.dismiss(activity.id);
                onClose();
              },
            ),
          ),
        ]),
      ]),
    );
  }

  Widget _charging() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(children: <Widget>[
        RingProgress(value: activity.progress, size: 64, color: activity.accent, child: Icon(Icons.bolt_rounded, color: activity.accent, size: 26)),
        const SizedBox(width: 18),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text('Charging', style: _white.copyWith(fontSize: 15, color: Colors.white70)),
            Text(activity.subtitle, style: _white.copyWith(fontSize: 34, fontWeight: FontWeight.w700)),
          ]),
        ),
      ]),
    );
  }

  Widget _media() {
    return ListenableBuilder(
      listenable: NotificationHub.i,
      builder: (context, _) {
        final m = NotificationHub.i.media;
        final playing = m?.playing ?? activity.playing;
        final progress = m?.progress ?? activity.progress;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
          child: Column(children: <Widget>[
            Row(children: <Widget>[
              ActivityBadge(activity: activity, size: 62),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Text(activity.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _white.copyWith(fontSize: 17, fontWeight: FontWeight.w700)),
                  Text(activity.subtitle.isEmpty ? activity.appName : activity.subtitle,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: _white.copyWith(fontSize: 14, color: Colors.white60)),
                ]),
              ),
              EqualizerBars(playing: playing, color: activity.accent, height: 20),
            ]),
            const SizedBox(height: 12),
            _Scrubber(progress: progress < 0 ? 0 : progress, durationMs: m?.durationMs ?? 0),
            const Spacer(),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: <Widget>[
              _ctl(Icons.skip_previous_rounded, 34, Native.previous),
              _ctl(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, 42, Native.playPause),
              _ctl(Icons.skip_next_rounded, 34, Native.next),
            ]),
          ]),
        );
      },
    );
  }

  Widget _ctl(IconData i, double size, VoidCallback onTap) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(padding: const EdgeInsets.all(6), child: Icon(i, color: Colors.white, size: size)),
      );
}

class _Scrubber extends StatelessWidget {
  const _Scrubber({required this.progress, required this.durationMs});
  final double progress;
  final int durationMs;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      void seek(double dx) {
        if (durationMs <= 0) return;
        Native.seek((durationMs * (dx / c.maxWidth).clamp(0.0, 1.0).toDouble()).round());
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) => seek(d.localPosition.dx),
        onHorizontalDragUpdate: (d) => seek(d.localPosition.dx),
        child: SizedBox(
          height: 18,
          child: Align(
            alignment: Alignment.center,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(value: progress.clamp(0.0, 1.0).toDouble(), minHeight: 5, color: Colors.white, backgroundColor: Colors.white24),
            ),
          ),
        ),
      );
    });
  }
}
