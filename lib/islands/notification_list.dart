import 'package:flutter/material.dart';
import '../core/native.dart';
import 'island_controller.dart';
import 'island_parts.dart';
import 'notification_hub.dart';

/// Real notifications, swipe to dismiss, tap to open. Shared by the Peel panel,
/// the Corona stack and the home-screen notification center.
class NotificationList extends StatefulWidget {
  const NotificationList({super.key, this.onClose, this.padding = const EdgeInsets.fromLTRB(14, 6, 14, 14)});
  final VoidCallback? onClose;
  final EdgeInsets padding;

  @override
  State<NotificationList> createState() => _NotificationListState();
}

class _NotificationListState extends State<NotificationList> with WidgetsBindingObserver {
  bool? _access;
  final Set<String> _open = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAccess();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAccess(refresh: true);
  }

  Future<void> _checkAccess({bool refresh = false}) async {
    final ok = await Native.notificationAccess();
    if (!mounted) return;
    setState(() => _access = ok);
    if (ok && refresh) NotificationHub.i.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: NotificationHub.i,
      builder: (context, _) {
        final items = NotificationHub.i.items;
        return Column(children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
            child: Row(children: <Widget>[
              const Text('Notifications',
                  style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, decoration: TextDecoration.none)),
              const SizedBox(width: 8),
              if (items.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: Colors.white.withAlpha(30), borderRadius: BorderRadius.circular(10)),
                  child: Text('${items.length}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700, decoration: TextDecoration.none)),
                ),
              const Spacer(),
              if (items.isNotEmpty)
                TextButton(
                  onPressed: () {
                    NotificationHub.i.clear();
                    IslandController.i.clearAll();
                  },
                  child: const Text('Clear all'),
                ),
            ]),
          ),
          if (_access == false) _accessCard(),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
                      Icon(Icons.notifications_none_rounded, size: 46, color: Colors.white.withAlpha(90)),
                      const SizedBox(height: 8),
                      Text('All caught up', style: TextStyle(color: Colors.white.withAlpha(130), fontSize: 15, decoration: TextDecoration.none)),
                    ]),
                  )
                : ListView.separated(
                    padding: widget.padding,
                    physics: const BouncingScrollPhysics(),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) => _tile(items[i]),
                  ),
          ),
        ]);
      },
    );
  }

  Widget _accessCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: GestureDetector(
        onTap: Native.openNotificationAccess,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Colors.white.withAlpha(22), borderRadius: BorderRadius.circular(20)),
          child: Row(children: <Widget>[
            const Icon(Icons.lock_open_rounded, color: Colors.white, size: 22),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Allow notification access so real notifications can appear here and in your island.',
                  style: TextStyle(color: Colors.white, fontSize: 13, decoration: TextDecoration.none)),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white70),
          ]),
        ),
      ),
    );
  }

  Widget _tile(LiveNotification n) {
    final app = NotificationHub.i.appFor(n.packageName);
    final act = IslandActivity(
      id: n.key,
      kind: ActivityKind.notification,
      title: n.title,
      subtitle: n.text,
      accent: NotificationHub.i.accentFor(n.packageName),
      glyph: Icons.notifications_rounded,
      icon: app?.icon,
    );
    return Dismissible(
      key: ValueKey<String>('nl_${n.key}'),
      direction: n.ongoing ? DismissDirection.none : DismissDirection.horizontal,
      onDismissed: (_) => NotificationHub.i.remove(n.key),
      background: Container(
        decoration: BoxDecoration(color: Colors.white.withAlpha(20), borderRadius: BorderRadius.circular(20)),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 18),
        child: const Icon(Icons.close_rounded, color: Colors.white70),
      ),
      secondaryBackground: Container(
        decoration: BoxDecoration(color: Colors.white.withAlpha(20), borderRadius: BorderRadius.circular(20)),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 18),
        child: const Icon(Icons.close_rounded, color: Colors.white70),
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final long = n.text.length > 70 || n.text.contains('\n') || n.title.length > 34;
          if (long && !_open.contains(n.key)) {
            setState(() => _open.add(n.key));
            return;
          }
          NotificationHub.i.open(n);
          widget.onClose?.call();
        },
        child: AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withAlpha(24),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withAlpha(26)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            ActivityBadge(activity: act, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Row(children: <Widget>[
                  Expanded(
                    child: Text(n.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w600, decoration: TextDecoration.none)),
                  ),
                  Text(timeLabel(n.when), style: const TextStyle(color: Colors.white54, fontSize: 11, decoration: TextDecoration.none)),
                ]),
                const SizedBox(height: 2),
                if (n.title.isNotEmpty)
                  Text(n.title, maxLines: _open.contains(n.key) ? 3 : 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700, decoration: TextDecoration.none)),
                if (n.text.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(n.text, maxLines: _open.contains(n.key) ? 12 : 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.3, decoration: TextDecoration.none)),
                  ),
                if (_open.contains(n.key))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Tap again to open ${n.appName}', style: TextStyle(color: act.accent, fontSize: 12, fontWeight: FontWeight.w700, decoration: TextDecoration.none)),
                  ),
                if (n.hasProgress) ...<Widget>[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(value: n.progress, minHeight: 4, color: act.accent, backgroundColor: Colors.white24),
                  ),
                ],
              ]),
            ),
          ]),
        ),
        ),
      ),
    );
  }
}
