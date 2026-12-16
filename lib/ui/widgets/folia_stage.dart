/// SodaPulse iOS — host for the folia_web visualizer (WKWebView platform view).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class FoliaStage extends StatefulWidget {
  const FoliaStage({super.key, required this.config});

  final Map<String, dynamic> config;

  @override
  State<FoliaStage> createState() => _FoliaStageState();
}

class _FoliaStageState extends State<FoliaStage> {
  static const MethodChannel _ch = MethodChannel('sodapulse/webstage');

  @override
  void initState() {
    super.initState();
    _apply();
  }

  @override
  void didUpdateWidget(covariant FoliaStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!mapEquals(oldWidget.config, widget.config)) _apply();
  }

  Future<void> _apply() async {
    try {
      await _ch.invokeMethod<void>('applyConfig', widget.config);
    } catch (_) {
      // Stage not mounted yet (or running on a non-iOS host).
    }
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return const ColoredBox(color: Color(0xFF09090B));
    }
    return const UiKitView(
      viewType: 'sodapulse/webstage',
      creationParams: <String, dynamic>{},
      creationParamsCodec: StandardMessageCodec(),
      layoutDirection: TextDirection.ltr,
    );
  }
}
