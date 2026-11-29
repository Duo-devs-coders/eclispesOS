import 'package:flutter/material.dart';
import '../core/prefs.dart';
import 'corona_island.dart';
import 'dynamic_island.dart';
import 'control_cards.dart';
import 'island_controller.dart';
import 'peel_island.dart';

/// Mounts whichever island style the user picked. Put it at the top of a Stack.
class IslandHost extends StatefulWidget {
  const IslandHost({super.key});

  @override
  State<IslandHost> createState() => _IslandHostState();
}

class _IslandHostState extends State<IslandHost> {
  @override
  void initState() {
    super.initState();
    IslandController.i.start();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: <Widget>[
      ListenableBuilder(
        listenable: Listenable.merge(<Listenable>[Prefs.i, IslandController.i]),
        builder: (context, _) {
          if (Prefs.i.island == IslandStyle.off || IslandController.i.primary != null || !ControlsPanel.any) return const SizedBox.shrink();
          return Align(
            alignment: Alignment(Prefs.i.islandOffsetX / 200, -1),
            child: GestureDetector(behavior: HitTestBehavior.translucent, onLongPress: IslandController.i.showControls, child: SizedBox(width: 150, height: 52 + Prefs.i.islandOffsetY.clamp(0.0, 60.0).toDouble())),
          );
        },
      ),
      RepaintBoundary(child: _island()),
    ]);
  }

  Widget _island() {
    return ListenableBuilder(
      listenable: Prefs.i,
      builder: (context, _) {
        switch (Prefs.i.island) {
          case IslandStyle.off:
            return const SizedBox.shrink();
          case IslandStyle.dynamicIsland:
            return const DynamicIslandView(key: ValueKey<String>('di'));
          case IslandStyle.peel:
            return const PeelIslandView(key: ValueKey<String>('peel'));
          case IslandStyle.corona:
            return const CoronaIslandView(key: ValueKey<String>('corona'));
        }
      },
    );
  }
}
