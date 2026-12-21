# Third-Party Vendored Forks & Pinned Dependencies

本文件汇总 `third_party/` 下的本地 fork 补丁以及 `pubspec.yaml` 中钉死版本的依赖，便于在 Flutter / Dart 升级时快速评估是否可以回归上游。

## 1. Vendored Forks (`third_party/`)

| 包名 | 基于上游版本 | 本地改动摘要 | 可移除条件 |
| :--- | :--- | :--- | :--- |
| `just_audio` | `0.10.6` | 注入可拦截 `AudioSink` 的 `RenderersFactory`，支持 Android USB 独占输出 | 上游支持自定义 `RenderersFactory` / `AudioSink` 注入 |
| `just_audio_windows` | `0.2.3` | 增加 `mediaPlayer.CommandManager().IsEnabled(false)`，禁用自动 SMTC 避免播控中心出现重复空白卡片 | 上游包含该修复的新版本发布到 pub.dev |
| `ort_dart` | `onnxruntime_plus 1.5.0` (`lib/src`) | 仅保留纯 Dart ONNX Runtime FFI 绑定（非 Flutter plugin），用于 Windows 3D 封面推理，避免向 Android 注入 `onnxruntime.so` | 上游拆分纯 Dart FFI 包或本端改用独立推理方案 |
| `prism_ui` | `0.1.0` / `0.1.2` | 修改 `navigation_dock.dart` 中 `_Lens` 选中态 platter 为透明，保留图标/文字与抬升折射焦点表现 | 上游提供选中态 platter 透明度/颜色配置项 |

## 2. Pinned Dependencies (`pubspec.yaml`)

| 包名 | 钉死版本 | 原因 | 可解除条件 |
| :--- | :--- | :--- | :--- |
| `shared_preferences_android` | `2.4.28` | `2.5.0` 改用 JNI 后无法解码旧原生 Integer 偏好，覆盖安装会在首帧前白屏 | 上游修复旧偏好兼容或完成历史用户数据迁移 |
| `material_ui` (`dependency_overrides`) | `1.7.0` | `1.8.0` 导出 `RoundedPolygon` / `CornerRounding`，与 `m3e_core 1.1.4` 同名符号冲突导致编译失败 | `material_ui` 与 `m3e_core` 解决符号冲突后移除 override |
