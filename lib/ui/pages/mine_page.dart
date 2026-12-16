/// SodaPulse iOS — Mine page: EQ, effects, stage settings, account.
library;

import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/models.dart';
import '../../core/theme.dart';
import '../../services/native_bridge.dart';
import '../../services/storage_service.dart';

class MinePage extends StatelessWidget {
  const MinePage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppState.instance;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) {
        return SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
            children: [
              // ---- account ----
              Container(
                padding: const EdgeInsets.all(14),
                decoration: SodaTheme.glass(),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: SodaTheme.surfaceHi,
                      child: Icon(
                        s.isLoggedIn ? Icons.person : Icons.person_outline,
                        color: SodaTheme.textDim,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.isLoggedIn ? s.userName : '未登录',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: SodaTheme.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.isLoggedIn
                                ? (s.isVip ? 'VIP 会员' : '普通用户')
                                : '登录汽水音乐同步歌单',
                            style: TextStyle(
                              fontSize: 11,
                              color: s.isVip
                                  ? SodaTheme.accent2
                                  : SodaTheme.textDim,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      onPressed: _toggleLogin,
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: SodaTheme.border),
                        foregroundColor: SodaTheme.text,
                      ),
                      child: Text(s.isLoggedIn ? '退出' : '登录'),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),
              _section('音质'),
              _segmented(
                values: const [
                  '128k',
                  '320k',
                  'flac',
                  'hires',
                  'atmos',
                  'master',
                ],
                current: s.audioQuality,
                onPick: (v) {
                  s.setAudioQuality(v);
                  StorageService.instance.saveSettings();
                },
              ),

              const SizedBox(height: 18),
              _section('音效'),
              _switchRow('均衡器', s.eqEnabled, (v) {
                s.setEqEnabled(v);
                NativeBridge.instance.setEq(s.eqBands, v);
                StorageService.instance.saveSettings();
              }),
              if (s.eqEnabled) _eqPanel(s),
              _sliderRow('混响', s.reverbMix, (v) {
                s.setReverbMix(v);
                NativeBridge.instance.setReverb(v);
              }),
              _sliderRow('压缩', s.compressorAmount, (v) {
                s.setCompressorAmount(v);
                NativeBridge.instance.setCompressor(v);
              }),

              const SizedBox(height: 18),
              _section('舞台'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mode in kVisualizerModes)
                    ChoiceChip(
                      label: Text(mode, style: const TextStyle(fontSize: 11)),
                      selected: s.visualizer.mode == mode,
                      selectedColor: fade(SodaTheme.accent, 0.35),
                      backgroundColor: SodaTheme.surfaceHi,
                      onSelected: (_) {
                        final next = s.visualizer.copyWith(
                          mode: mode,
                          background: mode,
                        );
                        s.setVisualizer(next);
                        NativeBridge.instance.setStageConfig(
                          next.toBridgeJson(),
                        );
                        StorageService.instance.saveSettings();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),
              _segmented(
                values: const ['calm', 'normal', 'chaotic'],
                current: s.visualizer.intensity,
                onPick: (v) {
                  final next = s.visualizer.copyWith(intensity: v);
                  s.setVisualizer(next);
                  NativeBridge.instance.setStageConfig(next.toBridgeJson());
                  StorageService.instance.saveSettings();
                },
              ),

              const SizedBox(height: 18),
              _section('设置'),
              _switchRow('播放时保持亮屏', s.keepScreenOn, (v) {
                s.setKeepScreenOn(v);
                NativeBridge.instance.setKeepScreenOn(v);
                StorageService.instance.saveSettings();
              }),
              _switchRow('歌词翻译', s.lyricsTranslation, (v) {
                s.setLyricsTranslation(v);
                StorageService.instance.saveSettings();
              }),
              _sliderRow('歌词字号', (s.lyricsFontScale - 0.6) / 1.4, (v) {
                s.setLyricsFontScale(0.6 + v * 1.4);
                StorageService.instance.saveSettings();
              }),

              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await StorageService.instance.saveBackup();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('备份已保存')),
                          );
                        }
                      },
                      icon: const Icon(Icons.save_outlined, size: 18),
                      label: const Text('导出备份'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: SodaTheme.text,
                        side: const BorderSide(color: SodaTheme.border),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await StorageService.instance.saveLibrary(
                          AppState.instance.library,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('曲库已保存')),
                          );
                        }
                      },
                      icon: const Icon(Icons.library_add_outlined, size: 18),
                      label: const Text('保存曲库'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: SodaTheme.text,
                        side: const BorderSide(color: SodaTheme.border),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 22),
              Center(
                child: Text(
                  'SodaPulse iOS 1.0.5 (6)',
                  style: const TextStyle(
                    fontSize: 11,
                    color: SodaTheme.textDim,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _toggleLogin() {
    final s = AppState.instance;
    if (s.isLoggedIn) {
      s.setAccount(loggedIn: false, vip: false);
    } else {
      s.setAccount(
        loggedIn: true,
        vip: false,
        name: 'SodaPulse 用户',
        uid: 'ios-local',
      );
    }
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 8, top: 4),
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: SodaTheme.textDim,
        letterSpacing: 0.6,
      ),
    ),
  );

  Widget _switchRow(String label, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 14, color: SodaTheme.text),
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  Widget _sliderRow(
    String label,
    double value,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: SodaTheme.text),
          ),
        ),
        Expanded(
          child: Slider(value: value.clamp(0.0, 1.0), onChanged: onChanged),
        ),
        SizedBox(
          width: 34,
          child: Text(
            '${(value.clamp(0.0, 1.0) * 100).round()}',
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 11, color: SodaTheme.textDim),
          ),
        ),
      ],
    );
  }

  Widget _segmented({
    required List<String> values,
    required String current,
    required ValueChanged<String> onPick,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final v in values)
          ChoiceChip(
            label: Text(v, style: const TextStyle(fontSize: 11)),
            selected: current == v,
            selectedColor: fade(SodaTheme.accent, 0.35),
            backgroundColor: SodaTheme.surfaceHi,
            onSelected: (_) => onPick(v),
          ),
      ],
    );
  }

  Widget _eqPanel(AppState s) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: SodaTheme.glass(radius: 14),
      child: Column(
        children: [
          SizedBox(
            height: 150,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < s.eqBands.length; i++)
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: Slider(
                              value: s.eqBands[i].gainDb.clamp(-12.0, 12.0),
                              min: -12,
                              max: 12,
                              onChanged: (v) {
                                s.setEqBand(i, v);
                                NativeBridge.instance.setEq(s.eqBands, true);
                              },
                            ),
                          ),
                        ),
                        Text(
                          s.eqBands[i].freq >= 1000
                              ? '${(s.eqBands[i].freq / 1000).toStringAsFixed(0)}k'
                              : '${s.eqBands[i].freq.round()}',
                          style: const TextStyle(
                            fontSize: 9,
                            color: SodaTheme.textDim,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                s.resetEq();
                NativeBridge.instance.setEq(s.eqBands, true);
              },
              child: const Text('重置', style: TextStyle(fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }
}
