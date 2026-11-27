import 'package:flutter/material.dart';
import '../core/prefs.dart';
import 'corona_island.dart';
import 'dynamic_island.dart';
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
