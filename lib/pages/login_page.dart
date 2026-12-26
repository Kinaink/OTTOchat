import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets/avatar.dart';
import 'home_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _account = TextEditingController();
  final _password = TextEditingController();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _regPassword = TextEditingController();
  final _regConfirm = TextEditingController();

  bool _registerMode = false;
  bool _busy = false;
  int _countdown = 0;
  Timer? _timer;
  String _error = '';

  @override
  void dispose() {
    _timer?.cancel();
    _account.dispose();
    _password.dispose();
    _email.dispose();
    _code.dispose();
    _regPassword.dispose();
    _regConfirm.dispose();
    super.dispose();
  }

  void _setError(String msg) {
    if (!mounted) return;
    setState(() => _error = msg);
  }

  Future<void> _login() async {
    final account = _account.text.trim();
    final pw = _password.text;
    if (account.isEmpty || pw.isEmpty) {
      _setError('请填写账号和密码');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final res = await Api.login(account, pw);
      final data = res['data'] is Map<String, dynamic>
          ? res['data'] as Map<String, dynamic>
          : res;
      await session.save(data);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomePage()),
        (route) => false,
      );
    } catch (e) {
      _setError('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      _setError('请填写 QQ 邮箱');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await Api.sendRegisterCode(email);
      if (!mounted) return;
      setState(() {
        _countdown = 60;
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        setState(() => _countdown--);
        if (_countdown <= 0) t.cancel();
      });
      showToast(context, '验证码已发送');
    } catch (e) {
      _setError('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _register() async {
    final email = _email.text.trim();
    final code = _code.text.trim();
    final pw = _regPassword.text;
    final confirm = _regConfirm.text;
    if (email.isEmpty || code.isEmpty || pw.isEmpty) {
      _setError('请填写完整注册信息');
      return;
    }
    if (pw != confirm) {
      _setError('两次输入的密码不一致');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await Api.register(email, code, pw, confirm);
      if (!mounted) return;
      setState(() {
        _registerMode = false;
        _error = '';
      });
      showToast(context, '注册成功，请登录');
    } catch (e) {
      _setError('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Image.asset(
                    'assets/img/login_logo.png',
                    width: 150,
                    height: 150,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _registerMode ? '注册新账号' : '登录你的账号',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 24),
                if (!_registerMode) ...[
                  TextField(
                    controller: _account,
                    decoration: const InputDecoration(
                      labelText: 'UID / QQ 邮箱',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: '密码',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                    onSubmitted: (_) => _busy ? null : _login(),
                  ),
                ] else ...[
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'QQ 邮箱',
                      prefixIcon: Icon(Icons.mail_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _code,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '验证码',
                            prefixIcon: Icon(Icons.verified_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        height: 48,
                        child: OutlinedButton(
                          onPressed:
                              (_busy || _countdown > 0) ? null : _sendCode,
                          child: Text(
                              _countdown > 0 ? '${_countdown}s' : '发送验证码'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _regPassword,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: '密码',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _regConfirm,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: '确认密码',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed:
                        _busy ? null : (_registerMode ? _register : _login),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(_registerMode ? '注册' : '登录'),
                  ),
                ),
                const SizedBox(height: 8),
                if (_error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error,
                      textAlign: TextAlign.center,
                      style:
                          const TextStyle(color: Colors.redAccent, fontSize: 13),
                    ),
                  ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _registerMode = !_registerMode;
                            _error = '';
                          }),
                  child: Text(_registerMode ? '已有账号？去登录' : '还没有账号？去注册'),
                ),
                const SizedBox(height: 8),
                Text(
                  '由 OTTOhub.cn 驱动',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
