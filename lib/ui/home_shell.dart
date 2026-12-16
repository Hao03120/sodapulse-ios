/// SodaPulse iOS — root shell with 4 tabs (发现 / 播放 / 歌词 / 我的).
library;

import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/theme.dart';
import 'pages/discover_page.dart';
import 'pages/mine_page.dart';
import 'pages/player_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  static const _pages = <Widget>[DiscoverPage(), PlayerPage(), MinePage()];

  @override
  Widget build(BuildContext context) {
    final state = AppState.instance;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: SodaTheme.bg,
          body: IndexedStack(index: _tab, children: _pages),
          bottomNavigationBar: _BottomBar(
            index: _tab,
            onTap: (i) => setState(() => _tab = i),
          ),
        );
      },
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.index, required this.onTap});

  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: fade(SodaTheme.surface, 0.94),
        border: Border(top: BorderSide(color: fade(SodaTheme.border, 0.8))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              _item(0, Icons.explore_outlined, Icons.explore, '发现'),
              _item(1, Icons.play_circle_outline, Icons.play_circle, '播放'),
              _item(2, Icons.person_outline, Icons.person, '我的'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(int i, IconData off, IconData on, String label) {
    final active = index == i;
    return Expanded(
      child: InkWell(
        onTap: () => onTap(i),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              active ? on : off,
              size: 22,
              color: active ? SodaTheme.accent : SodaTheme.textDim,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: active ? SodaTheme.accent : SodaTheme.textDim,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
