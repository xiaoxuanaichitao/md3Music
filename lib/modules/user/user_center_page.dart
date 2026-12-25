import 'dart:async';

import 'package:dpad/dpad.dart';

import '../../core/glass/glass_mode.dart';
import '../../widgets/studio_motion/studio_motion.dart';
import '../../core/services/audio_micro_cache_service.dart';
import '../settings/cached_audio_page.dart';
import '../../core/build_flags.dart';
import '../../core/layout/glass_dock_raise.dart';
import '../../core/layout/page_layout.dart';
import '../../core/layout/adaptive_navigator.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3e_core/m3e_core.dart';
import '../../widgets/glass/glass_controls.dart';
import '../../widgets/glass/glass_dialog.dart';
import '../../widgets/glass/glass_sheet.dart';
import '../../widgets/md3_pull_to_refresh.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_dimens.dart';
import '../../core/utils/app_toast.dart';
import '../../data/models/kugou_account.dart';
import '../../providers/favorites_provider.dart';
import '../../providers/kugou_provider.dart';
import '../../services/kugou_api/kugou_models.dart';
import '../../widgets/scroll_aware_app_bar.dart';
import '../crystal_ui/crystal_discover_widgets.dart';
import '../crystal_ui/crystal_ui_kit.dart';
import '../login/login_page.dart';
import 'kugou_account_expired_dialog.dart';
import '../settings/settings_page.dart';
import 'cloud_music_page.dart';
import 'collection_covers.dart';
import 'listen_ranking_page.dart';
import 'listen_stats_page.dart';
import 'listen_wrapped_page.dart';
import 'blacklist_page.dart';
import 'login_devices_page.dart';
import 'music_preference_page.dart';
import 'play_history_page.dart';
import 'profile_edit_page.dart';
import 'purchased_page.dart';
import 'sign_in_calendar_page.dart';
import 'vip_status.dart';

class UserCenterPage extends StatefulWidget {
  /// 可选扩展：用户中心快捷操作网格的额外条目（默认关闭，由宿主注入）。
  /// 返回的 Widget 追加在操作网格末尾。
  static List<Widget> Function(BuildContext context, ColorScheme cs)?
      extraActionItemsBuilder;

  const UserCenterPage({super.key});

  @override
  State<UserCenterPage> createState() => _UserCenterPageState();
}

class _UserCenterPageState extends State<UserCenterPage> {
  /// 顶栏渐变 ScrollController：与 ScrollAwareAppBar 共享
  final ScrollController _scrollController = ScrollController();

  /// 「同步云端时长」按钮的进行中状态（防重复点击）。
  bool _syncingGrade = false;
  bool _accountActionInProgress = false;

  /// 上次感知到的登录态：用于侦测「未登录 → 已登录」跃迁。
  ///
  /// 首次下载场景：页面挂载时未登录（initState 的 postFrame 不会加载数据），
  /// 登录页登录成功后 pop 回来，initState 不会重跑 —— 不在这里补一次跃迁监听，
  /// 「我的」页就只有骨架，要手动下拉刷新才有数据（用户反馈的缺陷）。
  bool _wasLoggedIn = false;

  /// initState 里捕获的 KugouProvider 引用：listener 增删必须用同一个引用，
  /// dispose 阶段 context 已 detach，不能用 context.read 再取。
  KugouProvider? _kugou;

  /// 登录态跃迁时触发一次完整数据加载（与下拉刷新一致）。
  ///
  /// 只在「未登录 → 已登录」这个方向加载：登出方向由 KugouProvider 自身的
  /// notifyListeners 驱动 UI 切回未登录态，无需这里重复拉取。
  void _onKugouChanged() {
    if (!mounted) return;
    final kugou = _kugou;
    if (kugou == null) return;
    final now = kugou.isLoggedIn;
    final rising = now && !_wasLoggedIn;
    // 先落盘本次登录态再触发加载：refreshUserInfo 等内部会 notifyListeners 递归
    // 进入本方法，若 _wasLoggedIn 仍是旧值会把同一跃迁重复消费。
    _wasLoggedIn = now;
    if (rising) {
      unawaited(_loadUserCenterData(kugou));
    }
  }

  /// 拉取「我的」页全部数据（用户资料 + 会员 + 等级 + 月记录）。
  ///
  /// 刚登录的那几秒凭证可能还没在服务端生效：`getUserDetail` 会返回空
  /// （KugouProvider 里「getUserDetail 失败时 _userInfo 残留旧账号」同一个坑），
  /// 一次性拉取会全部落空 —— 表现为「我的」页只有骨架、头像要杀进程重开才出。
  /// 这里重试到拿到用户资料为止，最多 3 次，避免用户还得手动下拉刷新。
  Future<void> _loadUserCenterData(KugouProvider kugou) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      if (!mounted) return;
      await kugou.refreshUserInfo();
      await kugou.getVipDetail();
      await kugou.getVipMonthRecord();
      await kugou.getGradeInfo();
      if (kugou.userInfo != null) return;
      await Future<void>.delayed(const Duration(milliseconds: 800));
    }
  }

  /// 从云端同步听歌时长：拉取服务器权威 d_sec 并抬升本地基准。
  ///
  /// 与 App 打开时的自动同步（`KugouProvider._autoConnect`）走同一条链路；
  /// 这里额外给出成功/失败反馈，故需要 `getGradeInfo` 返回真实结果。
  Future<void> _syncGradeFromCloud(KugouProvider kugou) async {
    if (_syncingGrade) return;
    setState(() => _syncingGrade = true);
    var ok = false;
    try {
      ok = await kugou.getGradeInfo();
    } finally {
      if (mounted) setState(() => _syncingGrade = false);
    }
    if (!mounted) return;
    // 用全局 toast（Android 上为原生 Toast）而非 SnackBar —— 与本项目其余提示一致
    showToast(ok ? '已从云端同步听歌时长' : '同步失败，请稍后重试');
  }

  @override
  void initState() {
    super.initState();
    _kugou = context.read<KugouProvider>();
    final kugou = _kugou!;
    // 记录挂载时的初始登录态，并注册跃迁监听：首次下载登录后 pop 回本页
    // 能自动加载数据（见 _onKugouChanged）。
    _wasLoggedIn = kugou.isLoggedIn;
    kugou.addListener(_onKugouChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (kugou.isLoggedIn) {
        unawaited(_loadUserCenterData(kugou));
      }
    });
  }

  @override
  void dispose() {
    _kugou?.removeListener(_onKugouChanged);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: kLiquidGlassEnabled,
    builder: (context, _) => _buildPage(context, studioSurfaceEnabled(context)),
  );

  Widget _buildPage(BuildContext context, bool studio) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final expressive = studioExpressiveSurfaceEnabled(context);
    Widget action(IconData icon, String label, VoidCallback onPressed) {
      return studio
          ? Padding(
              padding: const EdgeInsets.only(right: 10),
              child: StudioGlassCircleButton(
                icon: icon, tooltip: label, onPressed: onPressed,
              ),
            )
          : AppIconButton(icon: Icon(icon), tooltip: label, onPressed: onPressed);
    }

    final actions = <Widget>[
      action(
        studio ? Icons.settings_outlined : Icons.settings,
        '设置',
        () => Navigator.of(
          context,
          rootNavigator: true,
        ).push(MaterialPageRoute(builder: (_) => const SettingsPage())),
      ),
      Consumer<KugouProvider>(
        builder: (context, kugou, _) => action(
          kugou.isLoggedIn ? Icons.logout : Icons.login,
          kugou.isLoggedIn ? '退出登录' : '登录',
          kugou.isLoggedIn
              ? () => _confirmLogout(context, kugou)
              : () => Navigator.of(context, rootNavigator: true).push(
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                ),
        ),
      ),
    ];
    final masthead = StudioMasthead(
      '我的',
      actions: actions,
    );
    return Scaffold(
      extendBodyBehindAppBar: glassAppBarFloats(),
      appBar: studio ? null : ScrollAwareAppBar(
        title: '我的',
        // 有壁纸时顶栏完全透明（与发现页一致），无壁纸时恒不透明 surface
        opaque: true,
        tabId: 'user',
        scrollController: _scrollController,
        titleTrailing: isCrystalUi(context)
            ? const CrystalDiscoverStatusPill()
            : null,
        actions: actions,
      ),
      body: studioPageBody(studio, ContentWidth(
        child: Consumer<KugouProvider>(
        builder: (context, kugou, _) {
          if (!kugou.isLoggedIn) {
            final guest = _buildNotLoggedIn(cs, tt, studio);
            if (!studio) return guest;
            return CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverToBoxAdapter(child: masthead),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
                    child: guest,
                  ),
                ),
              ],
            );
          }
          return Md3PullToRefresh(
            onRefresh: () async {
              await kugou.getVipDetail();
              await kugou.getVipMonthRecord();
              await kugou.getGradeInfo();
            },
            child: CustomScrollView(
              controller: _scrollController,
              // 内容不满屏时也允许下拉触发刷新
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (studio) SliverToBoxAdapter(child: masthead),
                // 液态玻璃：CustomScrollView 不自动消费 padding，先让出顶栏高度；
                // 头部头像向上溢出卡片 18dp，再补这一段，头像才不压到标题栏。
                SliverToBoxAdapter(
                  child: SizedBox(
                    height:
                        glassTopContentInset(context) +
                        (glassAppBarFloats() ? _kAvatarOverhangY : 0),
                  ),
                ),
                if (expressive && MediaQuery.sizeOf(context).width >= 760)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 11,
                              child: _buildExpressiveProfileCard(
                                context,
                                cs,
                                tt,
                                kugou,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              flex: 10,
                              child: StudioLiveCacheStorage(
                                service: AudioMicroCacheService.instance,
                                onOpen: () => AdaptiveNav.openDetail(
                                  context,
                                  (_) => const CachedAudioPage(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else ...[
                  _buildUserHeader(context, cs, tt, kugou, studio),
                  if (expressive)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: StudioLiveCacheStorage(
                          service: AudioMicroCacheService.instance,
                          onOpen: () => AdaptiveNav.openDetail(
                            context,
                            (_) => const CachedAudioPage(),
                          ),
                        ),
                      ),
                    ),
                ],
                const SliverToBoxAdapter(child: Gap(AppSpacing.lg)),
                    if (studioExpressiveSurfaceEnabled(context))
                      CollectionCoversBuilder(
                        builder: (ctx, covers) => _buildActionGrid(ctx, cs, studio, covers),
                      )
                    else
                      _buildActionGrid(context, cs, studio),
                const SliverToBoxAdapter(child: Gap(AppSpacing.lg)),
                    _buildVipCard(context, cs, tt, kugou, studio),

                // 登录设备管理 / 黑名单管理 / 听歌偏好只保留在「账号管理」
                // 底部面板内（点用户卡片其余区域打开），主页不再重复展示。
                // 80 之上叠加系统手势条（小横条）高度，避免末项被压住；
                // 玻璃模式再叠加悬浮胶囊的 Dock 抬升量（胶囊顶随 Dock 升高）。
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: (studio ? 24.0 : 80.0) +
                        MediaQuery.paddingOf(context).bottom +
                        floatingPlayerBottomAvoidance(context),
                  ),
                ),
              ],
            ),
          );
        },
        ),
        ),
        fade: expressive,
      ),
    );
  }

  void _openLocalArchive() {
    AdaptiveNav.openDetail(
      context,
      (_) => const ListenStatsPage(initialSource: ListenStatsSource.local),
    );
  }

  Widget _buildNotLoggedIn(ColorScheme cs, TextTheme tt, bool studio) {
    final archive = TextButton.icon(
      onPressed: _openLocalArchive,
      icon: const Icon(Icons.insights_outlined, size: 18),
      label: const Text('查看本地听歌档案'),
    );
    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.xxl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.person_outline,
            size: 80,
            color: cs.onSurfaceVariant.withValues(alpha: 0.4),
          ),
          const Gap(AppSpacing.lg),
          Text(
            '登录后享受更多精彩',
            style: tt.titleMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          const Gap(AppSpacing.sm),
          Text(
            '同步歌单、收藏、云盘等',
            style: tt.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ),
          const Gap(AppSpacing.xl),
          FilledButton.icon(
            icon: const Icon(Icons.person),
            label: const Text('登录'),
            onPressed: () => Navigator.of(
              context,
              rootNavigator: true,
            ).push(MaterialPageRoute(builder: (_) => const LoginPage())),
          ),
          const Gap(AppSpacing.sm),
          if (kTvBuild)
            DpadFocusable(
              debugLabel: 'user-center/local-archive',
              onSelect: _openLocalArchive,
              child: archive,
            )
          else
            archive,
        ],
      ),
    );
    return Center(child: studio ? content : SingleChildScrollView(child: content));
  }

  Widget _buildUserAvatar(KugouProvider kugou, ColorScheme cs) {
    final avatarUrl = kugou.userInfo?.avatar;
    final userId = kugou.userid ?? 'default';
    const double radius = 32;

    if (avatarUrl == null || avatarUrl.isEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: cs.primary.withValues(alpha: 0.2),
        child: Icon(
          Icons.person,
          size: 32,
          color: cs.onPrimaryContainer,
        ),
      );
    }

    // 修复：使用更安全的缓存键，避免 userId 为 null 导致的问题。
    // 键带 URL 派生：同一账号换头像后 URL 变化即换键，
    // 避免固定键命中旧缓存导致「头像已更新但我的页不变」。
    final safeUserId = userId.toString().replaceAll(
      RegExp(r'[^a-zA-Z0-9]'),
      '_',
    );
    final cacheKey = 'avatar_${safeUserId}_${avatarUrl.hashCode}';

    return CircleAvatar(
      radius: radius,
      backgroundColor: cs.primary.withValues(alpha: 0.2),
      child: ClipOval(
        child: CachedNetworkImage(
          imageUrl: avatarUrl,
          memCacheWidth: 192,
          memCacheHeight: 192,
          cacheKey: cacheKey,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          placeholder: (context, url) =>
              Icon(Icons.person, size: 32, color: cs.onPrimaryContainer),
          errorWidget: (context, url, error) =>
              Icon(Icons.person, size: 32, color: cs.onPrimaryContainer),
        ),
      ),
    );
  }

  // ── 用户卡片版式基准值 ──
  // 头像：直径 64 + 3 描边 = 70，左上角外移 (-8, -18)，圆心落在卡片内 (27, 17)。
  static const double _kAvatarRadius = 32;
  static const double _kAvatarOverhangX = 8;
  static const double _kAvatarOverhangY = 18;
  static const double _kAvatarRing = 3;
  /// 头像让位宽度：内容左缘 = 20 + 52 = 72，与头像右缘（62）留 10 呼吸位。
  /// 这条线同时是 LV 文字与进度条的左对齐基准。
  static const double _kAvatarGutter = 52;
  static const double _kCardPadH = 20;

  Widget _buildExpressiveProfileCard(
    BuildContext context,
    ColorScheme cs,
    TextTheme tt,
    KugouProvider kugou,
  ) {
    final grade = kugou.gradeInfo;
    return Material(
      color: cs.primaryContainer,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        focusColor: Colors.transparent,
        onTap: () => _showAccountManager(context, kugou),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cs.onPrimaryContainer,
                  border: Border.all(color: cs.primary, width: 3),
                ),
                child: _buildAvatarEntry(
                  kugou,
                  cs,
                  _kAvatarRing,
                  studio: true,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kugou.userInfo?.nickname ?? '用户',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.titleLarge?.copyWith(
                        color: cs.onPrimaryContainer,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      'ID: ${kugou.userid ?? ""}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: cs.onPrimaryContainer),
                    ),
                    if (grade != null)
                      _buildGradeInfo(
                        context,
                        cs,
                        tt,
                        grade,
                        kugou,
                        studio: true,
                      ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: cs.onPrimaryContainer,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserHeader(
    BuildContext context,
    ColorScheme cs,
    TextTheme tt,
    KugouProvider kugou,
    bool studio,
  ) {
    final grade = kugou.gradeInfo;
    if (studio) {
      if (studioExpressiveSurfaceEnabled(context)) {
        return SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: _buildExpressiveProfileCard(context, cs, tt, kugou),
          ),
        );
      }
      final palette = StudioGlassPalette.of(context);
      return SliverToBoxAdapter(
        child: StudioGlassCard(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          emphasized: true,
          child: StudioGlareCard(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => _showAccountManager(context, kugou),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                  child: Row(children: [
                    Semantics(
                      button: true,
                      label: '编辑资料',
                      child: _buildAvatarEntry(kugou, cs, _kAvatarRing, studio: true),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(kugou.userInfo?.nickname ?? '用户',
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: tt.titleLarge?.copyWith(
                                  color: cs.onSurface, fontWeight: FontWeight.w800)),
                          Text('ID: ${kugou.userid ?? ''}',
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: tt.labelSmall?.copyWith(color: palette.inkMuted)),
                          if (grade != null) ...[
                            const SizedBox(height: 10),
                              _buildGradeInfo(
                                context,
                                cs,
                                tt,
                                grade,
                                kugou,
                                studio: true,
                              ),
                          ],
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 18, color: palette.inkMuted),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final bool crystal = isCrystalUi(context);
    final Color gold = crystalGoldColor(context);
    final ring = _kAvatarRing;
    final overhangX = _kAvatarOverhangX;
    final overhangY = _kAvatarOverhangY;
    final gutter = _kAvatarGutter;
    // 头像圆心（相对卡片左上角），供光环定位
    final haloCx = _kAvatarRadius + ring - overhangX;
    final haloCy = _kAvatarRadius + ring - overhangY;
    final Color cardTextColor = crystal ? cs.onSurface : cs.onPrimaryContainer;
    const crystalCardShape = BeveledRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
    );

    final card = Material(
      color: crystal
          ? crystalCardSurface(context, emphasized: true)
          : cs.primaryContainer,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: crystal
          ? crystalCardShape.copyWith(
              side: BorderSide(
                color: gold.withValues(alpha: 0.48),
                width: 0.9,
              ),
            )
          : null,
      borderRadius: crystal
          ? null
          : const BorderRadius.only(
              topLeft: Radius.circular(AppRadius.xl),
              topRight: Radius.circular(AppRadius.lg),
              bottomLeft: Radius.circular(AppRadius.lg),
              bottomRight: Radius.circular(AppRadius.xl),
            ),
      child: Stack(
        children: [
          // 与头像同心的两道弧，被卡片裁去大半，只在左上留下扩散感
          _buildAvatarHalo(
            cs,
            cx: haloCx,
            cy: haloCy,
            radius: 98,
            alpha: crystal ? 0.22 : 0.11,
            colorOverride: crystal ? gold : null,
          ),
          _buildAvatarHalo(
            cs,
            cx: haloCx,
            cy: haloCy,
            radius: 146,
            alpha: crystal ? 0.14 : 0.06,
            colorOverride: crystal ? gold : null,
          ),
          InkWell(
            onTap: () => _showAccountManager(context, kugou),
            customBorder: crystal ? crystalCardShape : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                _kCardPadH,
                18,
                _kCardPadH,
                AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: gutter),
                      Expanded(
                        // 无等级数据时占住等级行的高度，避免卡片塌到头像里
                        child: grade == null
                            ? SizedBox(height: 38)
                            : _buildGradeInfo(
                                context,
                                cs,
                                tt,
                                grade,
                                kugou,
                                crystal: crystal,
                              ),
                      ),
                      Padding(
                        // 下移至与等级数字视觉中心齐平
                        padding: const EdgeInsets.only(top: 7),
                        child: Icon(
                          Icons.chevron_right,
                          size: 20,
                          color: cardTextColor.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                  if (grade != null) ...[
                    const SizedBox(height: 14),
                    // 进度条故意不满宽：左缘咬住等级文字，右缘咬住昵称
                    Padding(
                      padding: EdgeInsets.only(left: gutter),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          crystal ? 2 : 99,
                        ),
                        child: M3ELinearProgressIndicator(
                          value: _gradeProgress(grade),
                          minHeight: crystal ? 4 : 6,
                          backgroundColor: (crystal ? gold : cardTextColor)
                              .withValues(alpha: crystal ? 0.22 : 0.15),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            cs.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Gap(AppSpacing.md),
                  if (crystal) ...[
                    const CrystalHairlineDivider(alpha: 0.30),
                    const SizedBox(height: 10),
                  ],
                  Text(
                    kugou.userInfo?.nickname ?? '用户',
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tt.titleLarge?.copyWith(
                      fontWeight: crystal
                          ? FontWeight.w500
                          : FontWeight.w600,
                      letterSpacing: crystal ? 1.2 : null,
                      height: 1.15,
                      color: cardTextColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    crystal
                        ? 'UID // ${kugou.userid ?? ''}'
                        : 'ID: ${kugou.userid ?? ''}',
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tt.labelSmall?.copyWith(
                      letterSpacing: crystal ? 1.0 : 0.4,
                      color: cardTextColor.withValues(alpha: 0.62),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return SliverToBoxAdapter(
      child: Padding(
        // 顶部留出空间容纳超出卡片的头像
        padding: EdgeInsets.fromLTRB(AppSpacing.lg, 28, AppSpacing.lg, AppSpacing.lg),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            card,
            Positioned(
              left: -overhangX,
              top: -overhangY,
              child: _buildAvatarEntry(kugou, cs, ring, crystal: crystal),
            ),
          ],
        ),
      ),
    );
  }

  /// 头像入口：点击跳转「编辑资料」子页（卡片其余区域仍走账号管理）。
  /// TV：GestureDetector 在焦点系统里不是节点，包 DpadFocusable 单停点。
  Widget _buildAvatarEntry(
    KugouProvider kugou,
    ColorScheme cs,
    double ring, {
    bool studio = false,
    bool crystal = false,
  }) {
    final Color gold = crystalGoldColor(context);
    final avatar = Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: studio ? Colors.white : crystal ? gold.withValues(alpha: 0.72) : cs.surface,
          width: crystal ? 1.6 : ring,
        ),
        boxShadow: crystal
            ? null
            : [
                BoxShadow(
                  color: studio
                      ? cs.primary.withValues(alpha: .26)
                      : cs.shadow.withValues(alpha: .16),
                  blurRadius: studio ? 18 : 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: _buildUserAvatar(kugou, cs),
    );
    void openProfileEdit() {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const ProfileEditPage()),
      );
    }

    if (kTvBuild) {
      return DpadFocusable(
        debugLabel: 'user-center/avatar',
        onSelect: openProfileEdit,
        child: InkWell(
          onTap: openProfileEdit,
          customBorder: const CircleBorder(),
          child: avatar,
        ),
      );
    }
    return GestureDetector(onTap: openProfileEdit, child: avatar);
  }

  /// 与头像同心的装饰圆环，超出卡片的部分由卡片裁掉
  Widget _buildAvatarHalo(
    ColorScheme cs, {
    required double cx,
    required double cy,
    required double radius,
    required double alpha,
    Color? colorOverride,
  }) {
    return Positioned(
      left: cx - radius,
      top: cy - radius,
      width: radius * 2,
      height: radius * 2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: (colorOverride ?? cs.onPrimaryContainer).withValues(
              alpha: alpha,
            ),
            width: colorOverride != null ? 0.9 : 1.5,
          ),
        ),
      ),
    );
  }

  /// 升级进度：当前经验 / 下一等级经验
  double _gradeProgress(KugouGradeInfo grade) {
    final cur = (grade.pCurrentPoint ?? 0).toDouble();
    final next = (grade.pNextGradePoint ?? 1).toDouble();
    return next > 0 ? (cur / next).clamp(0.0, 1.0) : 0.0;
  }

  /// 听歌等级信息：LV + 累计时长 + 云端同步入口。
  Widget _buildGradeInfo(
    BuildContext context,
    ColorScheme cs,
    TextTheme tt,
    KugouGradeInfo grade,
    KugouProvider kugou, {
    bool crystal = false,
    bool studio = false,
  }) {
    final sec = grade.dSec ?? grade.duration ?? 0;
    final gradeNum = grade.pGrade ?? 0;
    final Color fg = crystal || studio ? cs.onSurface : cs.onPrimaryContainer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (studio) ...[
          Text('LV $gradeNum · ${_formatGradeSeconds(sec)}',
              style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: M3ELinearProgressIndicator(
              value: _gradeProgress(grade),
              minHeight: 5,
              backgroundColor: StudioGlassPalette.of(context).pillFill,
              valueColor: AlwaysStoppedAnimation<Color>(cs.primary),
            ),
          ),
          const SizedBox(height: 4),
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                'LV',
                style: tt.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.6,
                  color: crystal ? cs.primary : fg.withValues(alpha: 0.55),
                ),
              ),
              const Gap(AppSpacing.xs),
              Text(
                '$gradeNum',
                style: tt.titleLarge?.copyWith(
                  fontWeight: crystal ? FontWeight.w600 : FontWeight.w800,
                  color: crystal ? cs.primary : fg,
                ),
              ),
              const Gap(AppSpacing.md),
              Flexible(
                child: Text(
                  _formatGradeSeconds(sec),
                  style: tt.labelMedium?.copyWith(
                    color: fg.withValues(alpha: 0.75),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        TextButton.icon(
          onPressed: _syncingGrade ? null : () => _syncGradeFromCloud(kugou),
          icon: _syncingGrade
              ? SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: fg.withValues(alpha: 0.7),
                  ),
                )
              : Icon(
                  Icons.cloud_sync_outlined,
                  size: 14,
                  color: (studio || crystal ? cs.primary : fg).withValues(alpha: 0.8),
                ),
          label: Text(
            _syncingGrade ? '同步中…' : '同步云端时长',
            style: tt.labelSmall?.copyWith(
              color: fg.withValues(alpha: 0.78),
            ),
          ),
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            foregroundColor: fg,
          ),
        ),
      ],
    );
  }

  /// 秒数 → 可读时长，精确到分钟：X天Y小时Z分 / X小时Y分 / X分钟。
  String _formatGradeSeconds(int sec) {
    if (sec <= 0) return '0分钟';
    final d = sec ~/ 86400;
    final h = (sec % 86400) ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    if (d > 0) return '$d天$h小时$m分';
    if (h > 0) return '$h小时$m分';
    return '$m分钟';
  }

  // ==================== 多账号管理 ====================

  /// 登出确认（多账号感知：有其他账号时提示会自动切换）
  Future<void> _confirmLogout(BuildContext context, KugouProvider kugou) async {
    final hasOthers = kugou.savedAccounts.length > 1;
    final confirmed = await showGlassConfirmDialog(
      context: context,
      title: '退出当前账号',
      content: hasOthers ? '将退出当前账号，并自动切换到其他账号。确定？' : '确定要退出登录吗？',
      confirmText: '确定',
      filled: false,
    );
    if (confirmed != true || !context.mounted) return;
    await kugou.logout();
    if (!context.mounted) return;
    // 退出/切换后重新同步「我喜欢的」
    context.read<FavoritesProvider>().loadFavorites();
  }

  /// 打开「账号管理」底部面板：展示已保存账号、支持切换/删除/登录新账号
  void _showAccountManager(BuildContext context, KugouProvider kugou) {
    showGlassM3EModalSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
            child: Consumer<KugouProvider>(
              builder: (context, provider, _) {
                final cs = Theme.of(context).colorScheme;
                final tt = Theme.of(context).textTheme;
                final accounts = provider.savedAccounts;
                return ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.7,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            '账号管理',
                            style: tt.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          if (accounts.length > 1)
                            Text(
                              '${accounts.length} 个账号',
                              style: tt.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                      const Gap(AppSpacing.sm),
                      if (accounts.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                          child: Column(
                            children: [
                              Icon(
                                Icons.person_outline,
                                size: 48,
                                color: cs.onSurfaceVariant.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                              const Gap(AppSpacing.sm),
                              Text(
                                '暂无已保存的账号',
                                style: tt.bodyMedium?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: accounts.length,
                            separatorBuilder: (_, index) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) => _buildAccountTile(
                              context,
                              accounts[index],
                              provider,
                            ),
                          ),
                        ),
                      // 登录态作用域的管理入口：仅当前登录账号（接口按当前
                      // token/userid 作用域，与已保存的其他账号无关），未登录时不出现。
                      if (provider.isLoggedIn) ...[
                        const Divider(),
                        _buildDeviceManagerEntry(context),
                        _buildBlacklistEntry(context),
                        _buildPreferenceEntry(context),
                        const Gap(AppSpacing.xs),
                      ],
                      const Gap(AppSpacing.md),
                      FilledButton.icon(
                        onPressed: () => Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute(builder: (_) => const LoginPage(),
                              ),
                        ),
                        icon: const Icon(Icons.add),
                        label: const Text('登录新账号'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  /// 账号管理面板里的「登录设备管理」入口：仅管理当前登录账号的设备
  /// （/login/device 系列接口按当前 token/userid 作用域，与其他已保存账号无关）。
  Widget _buildDeviceManagerEntry(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    void open() {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const LoginDevicesPage()),
      );
    }

    final tile = ListTile(
      // 与上方会员卡的 16dp 左缘对齐（原来 xs=4，比卡片更靠左，视觉上参差）
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      leading: Icon(Icons.devices_other, color: cs.primary),
      title: Text(
        '登录设备管理',
        style: tt.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '查看并下线当前账号的登录设备',
        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
      ),
      onTap: open,
    );

    // TV：ListTile 在遥控焦点系统里可达性不稳，按项目约定包 DpadFocusable
    // 单停点；OK 经 onSelect 走同一 open。正常构建走裸 ListTile，触屏零变化。
    if (kTvBuild) {
      return DpadFocusable(
        debugLabel: 'user-center/account-device-manage',
        onSelect: open,
        child: tile,
      );
    }

    return tile;
  }

  /// 账号管理面板里的「黑名单管理」入口：管理当前登录账号的内容黑名单
  /// （歌曲「不感兴趣」/ 歌手「屏蔽」，推荐场景由服务端排除）。
  Widget _buildBlacklistEntry(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    void open() {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const BlacklistPage()),
      );
    }

    final tile = ListTile(
      // 与上方会员卡的 16dp 左缘对齐（原来 xs=4，比卡片更靠左，视觉上参差）
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      leading: Icon(Icons.block_outlined, color: cs.primary),
      title: Text(
        '黑名单管理',
        style: tt.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '管理推荐中不想看到的歌曲和歌手',
        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
      ),
      onTap: open,
    );

    if (kTvBuild) {
      return DpadFocusable(
        debugLabel: 'user-center/account-blacklist',
        onSelect: open,
        child: tile,
      );
    }

    return tile;
  }

  /// 账号管理面板里的「听歌偏好」入口：设置当前登录账号的听歌偏好
  /// （推荐模式/性别/年龄段/语言/风格/歌曲推荐强度，接口按当前 token/userid 作用域）。
  Widget _buildPreferenceEntry(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    void open() {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => const MusicPreferencePage()),
      );
    }

    final tile = ListTile(
      // 与上方会员卡的 16dp 左缘对齐（原来 xs=4，比卡片更靠左，视觉上参差）
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      leading: Icon(Icons.tune, color: cs.primary),
      title: Text(
        '听歌偏好',
        style: tt.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '设置性别、年龄、语言与风格，优化每日推荐',
        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
      ),
      onTap: open,
    );

    if (kTvBuild) {
      return DpadFocusable(
        debugLabel: 'user-center/account-preference',
        onSelect: open,
        child: tile,
      );
    }

    return tile;
  }

  /// 单个已保存账号的行
  Widget _buildAccountTile(
    BuildContext context,
    KugouAccount account,
    KugouProvider kugou,
  ) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isCurrent = account.userid == kugou.userid;
    final displayName = (account.nickname != null && account.nickname!.isNotEmpty)
        ? account.nickname!
        : '用户 ${account.userid}';
    return ListTile(
      // 与上方会员卡的 16dp 左缘对齐（原来 xs=4，比卡片更靠左，视觉上参差）
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      leading: _accountAvatar(account, cs),
      title: Row(
        children: [
          Flexible(
            child: Text(
              displayName,
              style: tt.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
                // 过期账号的昵称置灰
                color: account.expired ? cs.onSurfaceVariant : null,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (account.expired) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: cs.errorContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '登录已过期',
                style: tt.labelSmall?.copyWith(
                  color: cs.onErrorContainer,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Text('ID: ${account.userid}', style: tt.bodySmall),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isCurrent)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: Icon(Icons.check_circle, color: cs.primary, size: 20),
            ),
          AppIconButton(
            tooltip: '删除账号',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _confirmRemoveAccount(context, account, kugou),
          ),
        ],
      ),
      // 过期账号点击直接引导重新登录/删除，不再走切换（凭证已失效）
      onTap: account.expired
          ? () => _handleExpiredAccount(context, account, kugou)
          : (isCurrent ? null : () => _switchToAccount(context, account, kugou)),
    );
  }

  /// 账号头像：有头像用缓存图，无则显示昵称首字
  Widget _accountAvatar(KugouAccount account, ColorScheme cs) {
    final avatarUrl = account.avatar;
    final nickname = account.nickname;
    final fallback = Text(
      (nickname != null && nickname.isNotEmpty)
          ? nickname.characters.first
          : '?',
      style: TextStyle(color: cs.onPrimaryContainer, fontSize: 16),
    );
    if (avatarUrl == null || avatarUrl.isEmpty) {
      return CircleAvatar(
        radius: 20,
        backgroundColor: cs.primary.withValues(alpha: 0.15),
        child: fallback,
      );
    }
    final safeUserId = account.userid.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    return CircleAvatar(
      radius: 20,
      backgroundColor: cs.primary.withValues(alpha: 0.15),
      child: ClipOval(
        child: CachedNetworkImage(
          imageUrl: avatarUrl,
          memCacheWidth: 96,
          memCacheHeight: 96,
          cacheKey: 'avatar_$safeUserId',
          width: 40,
          height: 40,
          fit: BoxFit.cover,
          errorWidget: (c, u, e) => fallback,
        ),
      ),
    );
  }

  /// 切换账号（确认 → 切换 + 过期检测 → 重载收藏 → 关闭面板）
  Future<void> _switchToAccount(
    BuildContext context,
    KugouAccount account,
    KugouProvider kugou,
  ) async {
    if (_accountActionInProgress) return;
    _accountActionInProgress = true;
    final pageContext = this.context;
    final sheetNavigator = Navigator.of(context);
    final sheetRoute = ModalRoute.of(context);
    try {
      final confirmed = await showGlassConfirmDialog(
        context: context,
        title: '切换账号',
        content: '切换到「${account.nickname ?? account.userid}」？',
        confirmText: '切换',
        filled: false,
      );
      if (confirmed != true || !context.mounted) return;

      final result = await kugou.switchAccount(account.userid);
      switch (result) {
        case SwitchAccountResult.success:
          if (pageContext.mounted) {
            pageContext.read<FavoritesProvider>().loadFavorites();
          }
          if (context.mounted) {
            _closeAccountSheet(context, sheetNavigator, sheetRoute);
          }
          showToast('已切换到 ${account.nickname ?? account.userid}', long: true);
        case SwitchAccountResult.tokenExpired:
          // 关闭面板后只用仍有效的用户中心 context 显示过期引导。
          if (context.mounted) {
            _closeAccountSheet(context, sheetNavigator, sheetRoute);
          }
          if (pageContext.mounted) {
            await _handleExpiredAccount(pageContext, account, kugou);
          }
        case SwitchAccountResult.noCredentials:
          showToast('切换失败，该账号凭证已失效', long: true);
      }
    } finally {
      _accountActionInProgress = false;
    }
  }

  bool _closeAccountSheet(
    BuildContext context,
    NavigatorState navigator,
    ModalRoute<dynamic>? route,
  ) {
    if (!context.mounted ||
        route == null ||
        !route.isActive ||
        !route.isCurrent) {
      return false;
    }
    navigator.pop();
    return true;
  }

  /// 账号登录态已过期：提示并引导重新登录 / 删除该账号。
  /// 弹窗实现已抽到 [showExpiredAccountDialog]，后台定时检查也复用同一处。
  Future<void> _handleExpiredAccount(
    BuildContext context,
    KugouAccount account,
    KugouProvider kugou,
  ) async {
    // 弹窗实现已抽到共享的 showExpiredAccountDialog（防重入，后台检查同源复用）。
    return showExpiredAccountDialog(context, account, kugou);
  }

  /// 删除账号（确认 → 删除 → 若为当前账号则重载收藏 → 关闭面板）
  Future<void> _confirmRemoveAccount(
    BuildContext context,
    KugouAccount account,
    KugouProvider kugou,
  ) async {
    if (_accountActionInProgress) return;
    _accountActionInProgress = true;
    final pageContext = this.context;
    final sheetNavigator = Navigator.of(context);
    final sheetRoute = ModalRoute.of(context);
    try {
      final isCurrent = account.userid == kugou.userid;
      final confirmed = await showGlassConfirmDialog(
        context: context,
        title: '删除账号',
        content: isCurrent
            ? '将删除当前账号并退出登录（若有其他账号会自动切换）。确定？'
            : '确定删除该账号？其登录态将被清除。',
        confirmText: '删除',
        destructive: true,
        filled: false,
      );
      if (confirmed != true || !context.mounted) return;

      await kugou.removeAccount(account.userid);
      if (!context.mounted) return;
      if (isCurrent) {
        if (pageContext.mounted) {
          pageContext.read<FavoritesProvider>().loadFavorites();
        }
      }
      _closeAccountSheet(context, sheetNavigator, sheetRoute);
      showToast('已删除账号 ${account.nickname ?? account.userid}', long: true);
    } finally {
      _accountActionInProgress = false;
    }
  }

  /// 会员卡片：左侧签到日历入口 + 右侧两种会员紧凑排布。
  ///
  /// 日历本体已移到 [SignInCalendarPage]（原来直接挂在本页底部）。
  Widget _buildVipCard(
    BuildContext context,
    ColorScheme cs,
    TextTheme tt,
    KugouProvider kugou,
    bool studio,
  ) {
    final palette = studio ? StudioGlassPalette.of(context) : null;
    final vip = kugou.vipInfo;
    final busiList = vip?.busiVipList;
    final tvip = findActiveBusiVip(busiList, 'tvip');
    final svip = findActiveBusiVip(busiList, 'svip');
    final bool crystal = isCrystalUi(context);

    final Widget inner = Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildCalendarEntry(cs, tt, crystal: crystal, palette: palette),
            const Gap(AppSpacing.md),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildVipRow(
                    cs: cs,
                    tt: tt,
                    active: tvip,
                    title: '畅听会员',
                    icon: Icons.headphones,
                    palette: palette,
                    iconBg: cs.secondaryContainer,
                    iconFg: cs.onSecondaryContainer,
                    crystal: crystal,
                  ),
                  const Gap(AppSpacing.sm),
                  _buildVipRow(
                    cs: cs,
                    tt: tt,
                    active: svip,
                    title: '概念会员',
                    icon: Icons.workspace_premium,
                    palette: palette,
                    iconBg: cs.primaryContainer,
                    iconFg: cs.onPrimaryContainer,
                    crystal: crystal,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (studio) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: StudioGlassCard(
            child: Material(color: Colors.transparent, child: inner),
          ),
        ),
      );
    }
    if (crystal) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CrystalSectionHeader(
                title: '会员与签到',
                enTag: 'PRIVILEGE',
                padding: EdgeInsets.only(bottom: AppSpacing.md),
              ),
              CrystalBeveledCard(bevel: 10, child: inner),
            ],
          ),
        ),
      );
    }

    return SliverToBoxAdapter(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        decoration: BoxDecoration(
          borderRadius: AppRadius.lgAll,
          // 实心纯色圆角矩形：不描边
          color: cs.surfaceContainer,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(color: Colors.transparent, child: inner),
      ),
    );
  }

  /// 签到日历入口：自己接管点击（此前靠整张会员卡的 InkWell 兜底，
  /// 导致会员两行也被一起带进签到页）。现在它是独立可点目标。
  Widget _buildCalendarEntry(
    ColorScheme cs,
    TextTheme tt, {
    bool crystal = false,
    StudioGlassPalette? palette,
  }) {
    void openCalendar() => Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => const SignInCalendarPage()),
    );
    final Widget body = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.event_available, color: palette?.accent ?? cs.primary),
        const Gap(AppSpacing.xs),
        Text(
          '签到日历',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: tt.labelMedium?.copyWith(
            fontWeight: crystal ? FontWeight.w500 : FontWeight.w600,
            letterSpacing: crystal ? 0.5 : null,
            color: cs.onSurface,
          ),
        ),
      ],
    );
    if (crystal) {
      return SizedBox(
        width: 80,
        child: CrystalBeveledCard(
          onTap: openCalendar,
          active: true,
          bevel: 7,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: body,
        ),
      );
    }
    return Container(
      width: 76,
      decoration: BoxDecoration(
        color: palette?.pillFill ?? cs.surfaceContainerHighest,
        borderRadius: AppRadius.mdAll,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(onTap: openCalendar, child: body),
      ),
    );
  }

  Widget _buildVipRow({
    required ColorScheme cs,
    required TextTheme tt,
    required Map<String, dynamic>? active,
    required String title,
    required IconData icon,
    required StudioGlassPalette? palette,
    required Color iconBg,
    required Color iconFg,
    bool crystal = false,
  }) {
    final endTime = active?['vip_end_time']?.toString();
    final relText = active != null ? formatVipExpireText(endTime) : null;
    final absText = active != null ? formatVipDateTime(endTime) : null;
    final dimmed = active == null;
    final status = dimmed ? '未开通' : (relText ?? '$absText');
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.xs),
          decoration: crystal
              ? ShapeDecoration(
                  color: dimmed
                      ? cs.surfaceContainerHigh
                      : cs.primaryContainer.withValues(alpha: 0.55),
                  shape: BeveledRectangleBorder(
                    borderRadius: const BorderRadius.all(Radius.circular(5)),
                    side: BorderSide(
                      color: (dimmed ? cs.outlineVariant : crystalGoldColor(context))
                          .withValues(alpha: 0.45),
                      width: 0.75,
                    ),
                  ),
                )
              : BoxDecoration(
                  borderRadius: AppRadius.smAll,
                  color: palette?.pillFill ?? (dimmed ? cs.surfaceContainerHighest : iconBg),
                ),
          child: Icon(
            icon,
            size: 16,
            color: palette?.accent ?? (dimmed ? cs.onSurfaceVariant : (crystal ? cs.primary : iconFg)),
          ),
        ),
        const Gap(AppSpacing.sm),
        Text(
          title,
          style: tt.labelLarge?.copyWith(
            fontWeight: crystal ? FontWeight.w500 : FontWeight.w600,
            letterSpacing: crystal ? 0.5 : null,
            color: dimmed ? cs.onSurfaceVariant : null,
          ),
        ),
        const Gap(AppSpacing.sm),
        Expanded(
          child: Text(
            status,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tt.bodySmall?.copyWith(
              color: dimmed
                  ? cs.onSurfaceVariant.withValues(alpha: 0.7)
                  : cs.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActionGrid(BuildContext context, ColorScheme cs, bool studio, [CollectionCovers? covers]) {
    final bool crystal = isCrystalUi(context);
    final actions = <Widget>[
      _actionItem(context, cs, studio, Icons.history, '历史', () {
        AdaptiveNav.openDetail(context, (_) => const PlayHistoryPage());
      }, covers: covers, kind: StudioOrganicCoverKind.recent),
      _actionItem(context, cs, studio, Icons.bar_chart, '排行', () {
        AdaptiveNav.openDetail(context, (_) => const ListenRankingPage());
      }),
      _actionItem(
        context,
        cs,
        studio,
        Icons.insights_outlined,
        '听歌档案',
        _openLocalArchive,
        covers: covers, kind: StudioOrganicCoverKind.archive,
      ),
      _actionItem(context, cs, studio, Icons.auto_awesome, '年度总结', () {
        AdaptiveNav.openDetail(context, (_) => const ListenWrappedPage());
      }),
      _actionItem(context, cs, studio, Icons.cloud, '云盘', () {
        AdaptiveNav.openDetail(context, (_) => const CloudMusicPage());
      }, covers: covers, kind: StudioOrganicCoverKind.cloud),
      _actionItem(context, cs, studio, Icons.shopping_bag_outlined, '已购', () {
        AdaptiveNav.openDetail(context, (_) => const PurchasedPage());
      }),
      // 可选扩展：宿主注入的额外操作项（默认无）
      ...?UserCenterPage.extraActionItemsBuilder?.call(context, cs),
    ];
    final expressive = studioExpressiveSurfaceEnabled(context);
    final grid = LayoutBuilder(
      builder: (context, constraints) {
        // 窄屏按三列排齐两行，宽屏单行排齐所有快捷入口，告别超大空白灰砖。
        final width = constraints.maxWidth;
        final compact = expressive
            ? width < 640
            : width < actions.length * (studio ? 72 : 64);
        final columns = compact ? 3 : actions.length;
        return Wrap(
          alignment: WrapAlignment.spaceAround,
          runSpacing: studio ? 10 : AppSpacing.lg,
          children: [
            for (final action in actions)
              if (studio)
                SizedBox(
                  width: (width / columns).floorToDouble(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: action,
                  ),
                )
              else if (compact)
                SizedBox(width: (width / 3).floorToDouble(), child: action)
              else
                action,
          ],
        );
      },
    );

    return SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: studio ? 0 : crystal ? AppSpacing.sm : AppSpacing.lg,
        ),
        child: crystal
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CrystalSectionHeader(
                    title: '快捷入口',
                    enTag: 'PORTAL',
                    padding: EdgeInsets.only(bottom: AppSpacing.md),
                  ),
                  grid,
                ],
              )
            : grid,
      ),
    );
  }

  Widget _actionItem(
    BuildContext context,
    ColorScheme cs,
    bool studio,
    IconData icon,
    String label,
    VoidCallback onTap, {
    CollectionCovers? covers,
    StudioOrganicCoverKind? kind,
  }) {
    final bool crystal = isCrystalUi(context);
    final Color gold = crystalGoldColor(context);
    if (studioExpressiveSurfaceEnabled(context)) {
      return Material(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          onLongPress: covers != null && kind != null
              ? () => covers.pick(context, kind, label)
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              children: [
                if (covers != null && kind != null)
                  SizedBox.square(dimension: 40, child: covers.tile(kind))
                else CircleAvatar(
                  backgroundColor: cs.primaryContainer,
                  foregroundColor: cs.onPrimaryContainer,
                  child: Icon(icon, size: 22),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      );
    }
    // 图标 + 文字：触摸与 TV 共用同一份视觉。
    if (studio) {
      final palette = StudioGlassPalette.of(context);
      return StudioClickSpark(
        child: StudioGlassCard(
          blur: false,
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
          child: Column(children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: palette.pillFill,
              child: Icon(icon, size: 22, color: palette.accent),
            ),
            const SizedBox(height: 7),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: palette.ink,
              )),
            ),
          ]),
        ),
      );
    }

    final visual = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: crystal
              ? ShapeDecoration(
                  color: crystalCardSurface(context),
                  shape: BeveledRectangleBorder(
                    borderRadius: const BorderRadius.all(Radius.circular(10)),
                    side: BorderSide(
                      color: gold.withValues(alpha: 0.44),
                      width: 0.85,
                    ),
                  ),
                )
              : BoxDecoration(
                  shape: BoxShape.circle,
                  color: cs.surfaceContainerHighest,
                ),
          child: Icon(
            icon,
            size: crystal ? 20 : 24,
            color: crystal ? cs.primary : cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            letterSpacing: crystal ? 0.6 : null,
            color: crystal ? cs.onSurface : cs.onSurfaceVariant,
          ),
        ),
      ],
    );

    // TV：纯 GestureDetector 在焦点系统里不是节点，遥控永远落不上去
    // （2026-10-04 实测：历史/排行/云盘/已购 四个入口方向键都不可达）。
    // 改用 Material + InkWell（自带可聚焦的 InkResponse）+ DpadFocusable
    // 单停点；OK 经 onSelect 走同一 onTap。正常构建走原 GestureDetector，
    // 触屏路径零变化。
    if (kTvBuild) {
      return DpadFocusable(
        debugLabel: 'user-center/action-$label',
        onSelect: onTap,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.lgAll,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            child: visual,
          ),
        ),
      );
    }

    return GestureDetector(onTap: onTap, child: visual);
  }
}
