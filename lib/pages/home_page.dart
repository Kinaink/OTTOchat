import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_colors.dart';
import '../keepalive.dart';
import '../local_prefs.dart';
import '../nav.dart';
import '../notification_service.dart';
import '../push_service.dart';
import '../home_tab.dart';
import '../self_profile.dart';
import '../sound_store.dart';
import '../unread_store.dart';
import '../update_checker.dart';
import 'conversations_page.dart';
import 'keepalive_page.dart';
import 'me_page.dart';
import 'moments_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final PageController _pageController = PageController();
  int _index = 0;
  int _unread = 0;
  int _lastAlert = 0;

  final _pages = const [
    ConversationsPage(),
    MomentsPage(),
    MePage(),
  ];

  @override
  void initState() {
    super.initState();
    _unread = UnreadStore.total.value;
    _lastAlert = UnreadStore.alert.value;
    HomeTab.index.value = 0;
    UnreadStore.total.addListener(_onTotal);
    UnreadStore.alert.addListener(_onAlert);
    _applyTransparentSystemUi();
    KeepAliveHelper.startKeepAlive();
    SelfProfile.refresh();
    PushService.start();
    WidgetsBinding.instance.addObserver(this);
    _maybePromptKeepAlive();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkUpdate();
      AppNotifications.requestPermission();
      try {
        AppBadgePlus.updateBadge(_unread);
      } catch (_) {}
      final pending = AppNotifications.consumePendingPayload();
      if (pending != null && pending.isNotEmpty) {
        handleNotificationPayload(pending);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    UnreadStore.total.removeListener(_onTotal);
    UnreadStore.alert.removeListener(_onAlert);
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      AppState.foreground = true;
      _applyTransparentSystemUi();
      SelfProfile.refresh();
      KeepAliveHelper.startKeepAlive();
      PushService.start();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      AppState.foreground = false;
    }
  }

  void _applyTransparentSystemUi() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    ));
  }

  Future<void> _maybePromptKeepAlive() async {
    try {
      final shown = await LocalPrefs.get('keepalive_prompt_shown');
      if (shown == true) return;
      final ignoring = await KeepAliveHelper.isIgnoringBatteryOptimizations();
      if (!mounted) return;
      if (ignoring) {
        await LocalPrefs.set('keepalive_prompt_shown', true);
        return;
      }
      await LocalPrefs.set('keepalive_prompt_shown', true);
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('让消息更及时'),
          content: const Text(
              '为了及时收到新消息，建议把 OTTOchat 的电池策略设为「无限制」，并允许自启动和后台运行。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('以后再说'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const KeepAlivePage(),
                ));
              },
              child: const Text('去设置'),
            ),
          ],
        ),
      );
    } catch (_) {}
  }

  Future<void> _checkUpdate() async {
    final info = await UpdateChecker.fetch();
    if (!mounted || info == null) return;
    if (!UpdateChecker.isNewer(info.version, kAppVersion)) return;
    showDialog<void>(
      context: context,
      barrierDismissible: !info.force,
      builder: (ctx) => AlertDialog(
        title: Text('发现新版本 v${info.version}'),
        content: SingleChildScrollView(
          child: Text(info.notes.isEmpty ? '有可用的新版本' : info.notes),
        ),
        actions: [
          if (!info.force)
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('稍后'),
            ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              if (info.url.isNotEmpty) {
                launchUrl(Uri.parse(info.url),
                    mode: LaunchMode.externalApplication);
              }
            },
            child: const Text('去更新'),
          ),
        ],
      ),
    );
  }

  void _onTotal() {
    if (!mounted) return;
    final unread = UnreadStore.total.value;
    setState(() => _unread = unread);
    // 桌面应用角标
    try {
      AppBadgePlus.updateBadge(unread);
    } catch (_) {}
    if (unread == 0) {
      AppNotifications.cancelAll();
    }
  }

  void _onAlert() {
    if (!mounted) return;
    if (UnreadStore.alert.value == _lastAlert) return;
    _lastAlert = UnreadStore.alert.value;
    final title =
        UnreadStore.lastTitle.isEmpty ? 'OTTOchat' : UnreadStore.lastTitle;
    final body = UnreadStore.lastBody.isEmpty
        ? (_unread > 0 ? '你有 $_unread 条未读消息' : '收到新消息')
        : UnreadStore.lastBody;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    final inForeground = lifecycle == AppLifecycleState.resumed;
    if (!inForeground) {
      AppNotifications.showNewMessage(
        title,
        body,
        number: _unread,
        uid: UnreadStore.lastUid,
        avatarUrl: UnreadStore.lastAvatar,
        name: title,
      );
    }
    SoundStore.play();
    if (inForeground && SoundStore.vibrate) {
      HapticFeedback.vibrate();
    }
  }

  void _goTo(int i) {
    setState(() => _index = i);
    HomeTab.index.value = i;
    _pageController.animateToPage(
      i,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: PageView(
        controller: _pageController,
        onPageChanged: (i) {
          setState(() => _index = i);
          HomeTab.index.value = i;
        },
        children: _pages,
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(44, 0, 44, 10),
          child: RepaintBoundary(
            child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: Container(
                height: 58,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.93),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(
                      color: Colors.white.withValues(alpha: 0.55)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    _navItem(0, Icons.chat_bubble_outline,
                        Icons.chat_bubble, '消息',
                        badge: _unread),
                    _navItem(1, Icons.explore_outlined, Icons.explore, '动态'),
                    _navItem(2, Icons.person_outline, Icons.person, '我的'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(int i, IconData icon, IconData activeIcon, String label,
      {int badge = 0}) {
    final sel = _index == i;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _goTo(i),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(sel ? activeIcon : icon,
                    size: 22,
                    color: sel ? AppColors.primary : AppColors.greyAction),
                if (badge > 0)
                  Positioned(
                    right: -12,
                    top: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        badge > 99 ? '99+' : '$badge',
                        style:
                            const TextStyle(color: Colors.white, fontSize: 9),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: sel ? FontWeight.w600 : FontWeight.normal,
                color: sel ? AppColors.primary : AppColors.greyAction,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
