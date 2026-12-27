import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../keepalive.dart';

import '../api.dart';
import '../app_colors.dart';
import '../self_profile.dart';
import '../session.dart';
import 'blocks_page.dart';
import 'keepalive_page.dart';
import 'sound_settings_page.dart';
import 'emoji_market_page.dart';
import 'favorites_page.dart';
import 'login_page.dart';

class MePage extends StatefulWidget {
  const MePage({super.key});

  @override
  State<MePage> createState() => _MePageState();
}

class _MePageState extends State<MePage> with AutomaticKeepAliveClientMixin {
  bool _loading = false;
  bool _keepAliveIgnoring = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _refreshProfile();
    SelfProfile.refresh();
    _checkKeepAlive();
  }

  Future<void> _checkKeepAlive() async {
    final v = await KeepAliveHelper.isIgnoringBatteryOptimizations();
    if (mounted) setState(() => _keepAliveIgnoring = v);
  }

  Future<void> _refreshProfile() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final res = await Api.profile();
      final d = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      await session.updateProfile(
        username: '${d['username'] ?? d['user_name'] ?? ''}',
        avatarUrl: '${d['avatar_url'] ?? ''}',
      );
    } catch (_) {
      // 忽略，显示本地缓存
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openOfficial() async {
    await launchUrl(Uri.parse('https://www.ottohub.cn'),
        mode: LaunchMode.externalApplication);
  }

  Future<void> _showAbout() async {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('公告'),
        content: SizedBox(
          width: double.maxFinite,
          child: FutureBuilder<String>(
            future: Api.fetchSayText(),
            builder: (c, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snap.hasError) {
                return Text('加载失败：${snap.error}',
                    style: const TextStyle(color: Colors.grey));
              }
              return SingleChildScrollView(
                child: SelectableText(snap.data ?? ''),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出登录'),
        content: const Text('确定要退出当前账号吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('退出'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await session.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('我的'),
        actions: [
          IconButton(
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            tooltip: '刷新资料',
            onPressed: _loading ? null : _refreshProfile,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
        children: [
          // 保活必设置卡片
          GestureDetector(
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const KeepAlivePage(),
              ));
              if (mounted) _checkKeepAlive();
            },
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: _keepAliveIgnoring
                        ? AppColors.primary.withValues(alpha: 0.25)
                        : const Color(0xFFFFD9D9)),
              ),
              child: Row(
                children: [
                  Icon(
                    _keepAliveIgnoring
                        ? Icons.verified_user_outlined
                        : Icons.battery_alert_outlined,
                    color: _keepAliveIgnoring
                        ? AppColors.primary
                        : Colors.redAccent,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('后台保活',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 3),
                        Text(
                          _keepAliveIgnoring
                              ? '已设置电池无限制，消息接收更稳定'
                              : '必设置：设为电池无限制，否则后台可能收不到消息',
                          style: TextStyle(
                              fontSize: 12,
                              color: _keepAliveIgnoring
                                  ? AppColors.textSub
                                  : Colors.redAccent),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right,
                      color: AppColors.greyAction),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                _tile(Icons.star_border, '我的收藏', () {
                  Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const FavoritesPage(),
                  ));
                }),
                const Divider(height: 1, indent: 52),
                _tile(Icons.emoji_emotions_outlined, '表情市场', () {
                  Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const EmojiMarketPage(),
                  ));
                }),
                const Divider(height: 1, indent: 52),
                _tile(Icons.notifications_none, '提示音设置', () {
                  Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const SoundSettingsPage(),
                  ));
                }),
                const Divider(height: 1, indent: 52),
                _tile(Icons.block, '聊天室黑名单', () {
                  Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const BlocksPage(),
                  ));
                }),
                const Divider(height: 1, indent: 52),
                _tile(Icons.campaign_outlined, '公告', _showAbout),
                const Divider(height: 1, indent: 52),
                _tile(Icons.public, '官网', _openOfficial),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              onPressed: _logout,
              icon: const Icon(Icons.logout, color: Colors.redAccent),
              label: const Text('退出登录',
                  style: TextStyle(color: Colors.redAccent)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFF3D0D0)),
                backgroundColor: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(IconData icon, String title, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right, color: AppColors.greyAction),
      onTap: onTap,
    );
  }
}
