import 'dart:convert';

import 'package:m3e_core/m3e_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/build_flags.dart';
import '../../core/layout/page_layout.dart';
import '../../core/remote/tv_card_focus.dart';
import '../../core/remote/tv_reorder.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/utils/app_toast.dart';
import '../../providers/theme_provider.dart';
import '../../widgets/glass/glass_controls.dart';
import '../../widgets/studio_motion/studio_glass.dart';

enum DiscoverSection { personalFm, daily, newSongs, newAlbums, homeDiscover }

extension DiscoverTopCardInfo on DiscoverTopCardMode {
  String get label => switch (this) {
    DiscoverTopCardMode.studioOnly => '剧场主卡',
    DiscoverTopCardMode.personalFmOnly => '私人 FM',
    DiscoverTopCardMode.both => '全部',
    DiscoverTopCardMode.none => '隐藏',
  };

  bool get includesStudio =>
      this == DiscoverTopCardMode.studioOnly || this == DiscoverTopCardMode.both;
}

/// 顶栏、模块管理和外观设置共用同一个选项，不占用首屏的纵向空间。
class DiscoverTopCardPicker extends StatelessWidget {
  const DiscoverTopCardPicker({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final mode = context.select<ThemeProvider?, DiscoverTopCardMode?>(
      (theme) => theme?.discoverTopCardMode,
    );
    if (mode == null) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final studioEnabled = context.select<ThemeProvider?, bool>(
      (theme) => theme?.taoToneStudioEnabled ?? false,
    );
    final studio = studioSurfaceEnabled(context);
    final foreground = studio ? colors.primary : colors.onSecondaryContainer;
    final label = Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            mode.label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: foreground),
          ),
          Icon(Icons.expand_more, size: 16, color: foreground),
        ],
      ),
    );
    final pill = studio
        ? StudioGlassCard(borderRadius: BorderRadius.circular(24), child: label)
        : DecoratedBox(
            decoration: ShapeDecoration(
              color: colors.secondaryContainer.withValues(alpha: .65),
              shape: const StadiumBorder(),
            ),
            child: label,
          );
    return PopupMenuButton<DiscoverTopCardMode>(
      tooltip: '发现页顶部卡片',
      initialValue: mode,
      position: PopupMenuPosition.under,
      onSelected: (value) =>
          context.read<ThemeProvider?>()?.setDiscoverTopCardMode(value),
      itemBuilder: (_) => [
        for (final option in DiscoverTopCardMode.values)
          PopupMenuItem(
            value: option,
            child: Row(
              children: [
                Expanded(child: Text(option.label)),
                if (option == mode) Icon(Icons.check, color: colors.primary),
              ],
            ),
          ),
      ],
      child: compact
          ? SizedBox(
              height: 40,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: FittedBox(fit: BoxFit.scaleDown, child: pill),
              ),
            )
          : ListTile(
              title: const Text('发现页顶部卡片'),
              subtitle: mode.includesStudio && !studioEnabled
                  ? const Text('剧场主卡已随柔光剧场视觉关闭')
                  : null,
              trailing: FittedBox(fit: BoxFit.scaleDown, child: pill),
            ),
    );
  }
}

double discoverSectionManagerSheetHeight(double viewportHeight) =>
    (viewportHeight * 0.85).clamp(0.0, 440.0).toDouble();

extension DiscoverSectionInfo on DiscoverSection {
  String get label => switch (this) {
        DiscoverSection.personalFm => '私人 FM',
        DiscoverSection.daily => '每日推荐',
        DiscoverSection.homeDiscover => '刷歌推荐',
        DiscoverSection.newSongs => '新歌速递',
        DiscoverSection.newAlbums => '新碟上架',
      };

  IconData get icon => switch (this) {
        DiscoverSection.personalFm => Icons.radio_outlined,
        DiscoverSection.daily => Icons.today_outlined,
        DiscoverSection.homeDiscover => Icons.refresh,
        DiscoverSection.newSongs => Icons.music_note_outlined,
        DiscoverSection.newAlbums => Icons.album_outlined,
      };
}

/// 与导航栏的 Tab 配置独立；一个快照保存顺序和开关，避免两份设置互相覆盖。
class DiscoverSectionConfig {
  const DiscoverSectionConfig({
    this.order = DiscoverSection.values,
    this.hidden = const {},
  });

  /// 全平台默认五个区块全部显示（新档案与「重置」），已保存过配置的用户不受影响。
  static DiscoverSectionConfig platformDefaults() =>
      const DiscoverSectionConfig();

  // settings_ 前缀确保「还原所有设置」会清除布局，但不涉及账号数据。
  static const preferenceKey = 'settings_discover_sections';
  final List<DiscoverSection> order;
  final Set<DiscoverSection> hidden;

  List<DiscoverSection> get visible =>
      order.where((section) => !hidden.contains(section)).toList();

  /// 仅投影本次显示的模块，切回「全部」时仍沿用用户保存的顺序和开关。
  DiscoverSectionConfig forTopCardMode(DiscoverTopCardMode mode) {
    const fm = DiscoverSection.personalFm;
    return switch (mode) {
      DiscoverTopCardMode.both => this,
      DiscoverTopCardMode.personalFmOnly => DiscoverSectionConfig(
        order: [fm, ...order.where((section) => section != fm)],
        hidden: hidden.difference(const {fm}),
      ),
      DiscoverTopCardMode.studioOnly || DiscoverTopCardMode.none =>
        DiscoverSectionConfig(order: order, hidden: {...hidden, fm}),
    };
  }

  static Future<DiscoverSectionConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(preferenceKey);
    if (saved == null) return platformDefaults();
    try {
      final data = jsonDecode(saved);
      if (data is! Map<String, dynamic>) return platformDefaults();
      final byId = {for (final section in DiscoverSection.values) section.name: section};
      final order = <DiscoverSection>[];
      for (final id in (data['order'] is List ? data['order'] as List : const [])) {
        final section = byId[id];
        if (section != null && !order.contains(section)) order.add(section);
      }
      // 去重、忽略旧 ID；将将来新增的区块补到末尾，不重置用户已有顺序。
      order.addAll(DiscoverSection.values.where((section) => !order.contains(section)));
      final hidden = <DiscoverSection>{
        for (final id in (data['hidden'] is List ? data['hidden'] as List : const []))
          if (byId[id] != null) byId[id]!,
      };
      return DiscoverSectionConfig(
        order: List.unmodifiable(order), hidden: Set.unmodifiable(hidden));
    } catch (_) {
      return platformDefaults();
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(preferenceKey, jsonEncode({
      'order': order.map((section) => section.name).toList(),
      'hidden': hidden.map((section) => section.name).toList(),
    }));
    if (!saved) throw StateError('保存发现页布局失败');
  }

  DiscoverSectionConfig toggle(DiscoverSection section) {
    final next = {...hidden};
    if (!next.remove(section)) next.add(section);
    return DiscoverSectionConfig(order: order, hidden: Set.unmodifiable(next));
  }

  /// 与现成的 M3E / TV 排序组件使用相同下标语义，向下拖动时 newIndex 含 +1。
  DiscoverSectionConfig reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= order.length || newIndex < 0 || newIndex > order.length) return this;
    final next = [...order];
    final section = next.removeAt(oldIndex);
    next.insert(newIndex > oldIndex ? newIndex - 1 : newIndex, section);
    return DiscoverSectionConfig(order: List.unmodifiable(next), hidden: hidden);
  }
}

/// 宽屏按可见顺序两两等宽排列；FM 始终占整行，排序不会改变其卡片比例。
/// 编辑按钮是最后一个普通 sliver，不吸底、不悬浮，滚动到底才可见。
class DiscoverSectionsSliver extends StatelessWidget {
  const DiscoverSectionsSliver({
    super.key, required this.config, required this.sectionBuilder,
    required this.onEdit, this.status, this.pairSections = true,
  });

  final DiscoverSectionConfig config;
  final Widget Function(DiscoverSection) sectionBuilder;
  final VoidCallback onEdit;
  final Widget? status;
  final bool pairSections;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
        builder: (context, constraints) {
          // 每块至少 360dp，新碟才能保持两列四行；不能沿用导航栏的 600dp
          // 断点，否则缩放或双栏后每块仅 300dp，新碟会变成一列八行。
          // crossAxisExtent 已是缩放后的局部逻辑宽度，不再按整屏或物理像素判断。
          final canPair = pairSections && constraints.crossAxisExtent >=
              (usesLargeScreenContentLayout(context) ? 720 : 600);
          final rows = <Widget>[];
          Widget? pending;
          void flush() {
            if (pending != null) rows.add(pending!);
            pending = null;
          }
          if (status != null && config.visible.isNotEmpty) {
            rows.add(SliverToBoxAdapter(child: status));
          } else {
            for (final section in config.visible) {
              final child = KeyedSubtree(
                key: ValueKey('discover-section-${section.name}'),
                child: sectionBuilder(section),
              );
              if (!canPair ||
                  section == DiscoverSection.personalFm) {
                flush();
                rows.add(child);
              } else if (pending == null) {
                pending = child;
              } else {
                rows.add(SliverCrossAxisGroup(slivers: [
                  SliverCrossAxisExpanded(flex: 1, sliver: pending!),
                  SliverCrossAxisExpanded(flex: 1, sliver: child),
                ]));
                pending = null;
              }
            }
            flush();
          }
          rows.add(SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 80),
              child: Center(
                child: TvCardFocus(
                  onSelect: onEdit, debugLabel: 'discover-edit',
                  child: M3ETextButton(
                    key: const ValueKey('discover-edit'), onPressed: onEdit,
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.edit_outlined), Gap(AppSpacing.sm), Text('编辑'),
                    ]),
                  ),
                ),
              ),
            ),
          ));
          return SliverMainAxisGroup(slivers: rows);
        },
      );
}

/// 沿用 LaunchPad 管理的 M3E 排序列表 + 开关 + 重置交互，不修改导航栏配置。
class DiscoverSectionManager extends StatefulWidget {
  const DiscoverSectionManager({super.key, required this.config, required this.onChanged});
  final DiscoverSectionConfig config;
  final ValueChanged<DiscoverSectionConfig> onChanged;

  @override
  State<DiscoverSectionManager> createState() => _DiscoverSectionManagerState();
}

class _DiscoverSectionManagerState extends State<DiscoverSectionManager> {
  late DiscoverSectionConfig _config = widget.config;
  late final TvReorderController _reorder = TvReorderController(
    itemCount: () => _config.order.length,
    onReorder: (from, to) => _apply(_config.reorder(from, to)),
    labelOf: (index) => _config.order[index].label,
    onToast: (message, {long = false}) => showToast(message, long: long),
  );

  void _apply(DiscoverSectionConfig next) {
    setState(() => _config = next);
    widget.onChanged(next);
  }

  @override
  void dispose() {
    _reorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Row(children: [
          Expanded(child: Text('发现页管理', style: Theme.of(context).textTheme.titleMedium)),
          TvCardFocus(
            onSelect: () => _apply(DiscoverSectionConfig.platformDefaults()),
            debugLabel: 'discover-reset',
            child: M3ETextButton(
              onPressed: () => _apply(DiscoverSectionConfig.platformDefaults()),
              child: const Text('重置'),
            ),
          ),
        ]),
      ),
      const DiscoverTopCardPicker(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text('拖拽排序，开关控制显示。私人 FM 的排序和开关仅在「全部」模式下生效。',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      ),
      Expanded(child: M3EReorderableDismissibleList(
        listPadding: const EdgeInsets.symmetric(horizontal: 8),
        itemCount: _config.order.length,
        keyBuilder: (index) => ValueKey(_config.order[index].name),
        onReorder: (from, to) => _apply(_config.reorder(from, to)),
        style: M3EDismissibleCardStyle(
          outerRadius: 0, innerRadius: 0, gap: 0, padding: EdgeInsets.zero,
          color: Colors.transparent, direction: DismissDirection.none,
          focusRingColor: kTvBuild ? Colors.transparent : null,
        ),
        itemBuilder: (context, index) {
          final section = _config.order[index];
          final visible = !_config.hidden.contains(section);
          void toggle() => _apply(_config.toggle(section));
          final row = ListTile(
            key: ValueKey('discover-manager-${section.name}'),
            leading: Icon(section.icon, color: visible ? cs.primary : cs.onSurfaceVariant),
            title: Text(section.label),
            subtitle: Text(section == DiscoverSection.personalFm
                ? (visible ? '「全部」模式下显示' : '「全部」模式下隐藏')
                : (visible ? '显示在发现页' : '未显示')),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              AppSwitch(value: visible, onChanged: (_) => toggle()),
              Icon(Icons.drag_handle, size: 20, color: cs.onSurfaceVariant),
            ]),
          );
          return kTvBuild
              ? TvReorderItem(index: index, controller: _reorder, onSelect: toggle, child: row)
              : row;
        },
      )),
    ]);
  }
}
