# SodaPulse iOS（Flutter 重写版）

安卓端 `com.sodapulse.music`（SodaPulse / Folia 音乐播放器）的 iOS 重写工程，目标：
用 GitHub Actions 的 macOS runner 直接编译出可自签的 unsigned IPA。

## 结构

```
lib/                      Dart 业务层（13 文件）
  core/                   models / app_state / theme
  services/               native_bridge / lyric_parser / online_source / storage_service
  ui/                     home_shell + discover / player / mine 三页 + folia_stage
assets/
  folia_web/              原版 Vite 打包产物（102 文件，7.5 MB，含 20+ 可视化模式）
  av3a/                   AV3A 解码模型（model.bin / lsf.bin）
ios_overlay/Runner/
  AppDelegate.swift       自写原生层（1300 行）：
                            - SodaAudioEngine: AVAudioEngine + 10 段参数 EQ + 混响 + 压缩 + vDSP FFT 频谱
                            - AVPlayer 兜底网络流；AVAudioFile 本地无损
                            - SodaMediaLibrary: Documents 扫描 / 内嵌歌词 / UIDocumentPicker
                            - SodaDownloadManager: URLSession 后台下载
                            - SodaNowPlaying: 锁屏与耳机线控
                            - FoliaStageView: WKWebView + 自定义 folia:// scheme + Capacitor shim
test/                     lyric_parser 单测（4 用例）
.github/workflows/build-ipa.yml   macOS runner 构建流水线
```

## 构建流程（CI 做的事）

1. `flutter create --platforms=ios --org com.sodapulse --project-name sodapulse_ios .`
   生成 iOS 工程（不覆盖手写的 lib / pubspec / assets）。
2. 覆盖 `ios/Runner/AppDelegate.swift`，用 PlistBuddy 往模板 Info.plist 注入
   `UIBackgroundModes: audio`、`UIFileSharingEnabled`、`NSAppleMusicUsageDescription` 等。
3. 正则把 `PRODUCT_BUNDLE_IDENTIFIER` 统一改成 `com.sodapulse.music`，部署目标 15.0。
4. `flutter pub get` → `flutter analyze` → `flutter test`。
5. `flutter build ios --release --no-codesign` → 组装 `Payload/Runner.app` → 打 zip → `SodaPulse-unsigned.ipa`。
6. 校验 IPA 结构（Info.plist / App.framework / UIBackgroundModes），上传 artifact。

## 本地跑（有 macOS 时）

```bash
flutter create --platforms=ios --org com.sodapulse --project-name sodapulse_ios .
cp ios_overlay/Runner/AppDelegate.swift ios/Runner/AppDelegate.swift
# 注入 Info.plist 键（同 workflow）
flutter pub get && flutter analyze && flutter test
flutter build ios --release --no-codesign
```

## 自签安装

产物是未签名 IPA。用 Sideloadly / AltStore（免费 Apple ID，7 天有效期）或
TrollStore（按 iOS 版本）签名安装。bundle id 为 `com.sodapulse.music`。

## 与安卓端的差距（约 90% 等价）

| 安卓能力 | iOS 实现 | 状态 |
|---|---|---|
| Flutter UI / 18 页面 | Flutter 重写（3 页 + 组件） | 骨架完成，UI 精简 |
| folia_web 可视化舞台 | WKWebView + folia:// scheme + Capacitor shim | 完整接入 |
| AAudio / OpenSL 低延迟 | AVAudioEngine | 等价 |
| 10 段 PEQ / 混响 / 压缩 / 频谱 | AVAudioUnitEQ + Reverb + Dynamics + vDSP FFT | 等价 |
| USB DAC 独占、DSD 直通 | 无 | 硬缺口 |
| QMCv2 解密 | 未实现（iOS 无对应离线音源） | 缺口 |
| LX 插件（QuickJS） | 未移植（可换 JavaScriptCore） | 缺口 |
| 网易云 / QQ / 汽水 | 直连 API（含汽水 Luna 端点） | 已实现搜索/歌词/播放地址 |
| ColorOS SuperLyric / 悬浮歌词 | 无（可补 Live Activity） | 缺口 |
| 锁屏 / 耳机线控 | MPNowPlayingInfoCenter + MPRemoteCommandCenter | 等价 |
| 本地曲库扫描 | Documents 目录枚举 + AVURLAsset 元数据 | 等价（无全盘扫描） |
