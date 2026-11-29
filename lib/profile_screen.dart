import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'main.dart';
import 'native_mode.dart';
import 'skeleton.dart';
import 'orders_screen.dart';
import 'favorites_screen.dart';
import 'about_screen.dart';
import 'addresses_screen.dart';
import 'support_screen.dart';
import 'product_reviews.dart';

/// تب پروفایل | ورود دومرحله‌ای با شماره موبایل (OTP) + نمای کاربر
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.config});

  final AppConfig config;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  int _step = 1; // ۱: شماره موبایل | ۲: کد تایید
  bool _isLoggedIn = false;

  /// تا پایان خواندن نشست ذخیرهشده | صفحه ورود نباید فلش بزند.
  bool _checking = true;
  bool _isLoading = false;
  String _userName = '';
  String _userPhone = '';
  int _orderCount = 0;
  int _orderCountRequest = 0;

  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restoreSession();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.config.effectiveApiBaseUrl !=
        widget.config.effectiveApiBaseUrl) {
      _orderCount = 0;
      unawaited(_refreshOrderCount());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshOrderCount());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _restoreSession() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? token = prefs.getString('wptf_auth_token');
      if (token != null && token.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _isLoggedIn = true;
          _userName = prefs.getString('wptf_user_name') ?? 'کاربر محترم';
          _userPhone = prefs.getString('wptf_user_phone') ?? '';
        });
        // نشست استاتیک دیدگاه‌ها هم تازه می‌شود | گیت کارت ۸ دقیق می‌ماند.
        UserSession.isLoggedIn = true;
        UserSession.displayName = _userName;
        unawaited(_refreshOrderCount());
      }
    } catch (_) {
      // نشست خوانده نشد | مهمان در نظر گرفته میشود.
    } finally {
      if (mounted) {
        setState(() => _checking = false);
      }
    }
  }

  Future<void> _refreshOrderCount() async {
    if (!_isLoggedIn) return;
    final int requestId = ++_orderCountRequest;
    HttpClient? client;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? token = prefs.getString('wptf_auth_token');
      if (!mounted ||
          requestId != _orderCountRequest ||
          token == null ||
          token.isEmpty) {
        return;
      }

      client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      const timeout = Duration(seconds: 15);
      final HttpClientRequest request = await client
          .postUrl(Uri.parse('${widget.config.effectiveApiBaseUrl}orders'))
          .timeout(timeout);
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.write(
        jsonEncode(<String, dynamic>{
          'auth_token': token,
          'page': 1,
          'per_page': 1,
        }),
      );
      final HttpClientResponse response = await request.close().timeout(
        timeout,
      );
      final int count;
      if (response.statusCode == HttpStatus.ok) {
        final String body = await response
            .transform(utf8.decoder)
            .join()
            .timeout(timeout);
        final dynamic decoded = jsonDecode(body);
        if (decoded is! Map<String, dynamic> || decoded['total'] is! int) return;
        count = decoded['total'] as int;
      } else if (response.statusCode == HttpStatus.unauthorized) {
        count = 0;
      } else {
        return;
      }
      if (mounted &&
          requestId == _orderCountRequest &&
          count >= 0 &&
          count != _orderCount) {
        setState(() => _orderCount = count);
      }
    } catch (_) {} finally {
      client?.close(force: true);
    }
  }

  Future<void> _openOrders() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrdersScreen(config: widget.config),
      ),
    );
    if (mounted) await _refreshOrderCount();
  }

  /// همه اعلان‌های این صفحه سیاه‌اند | بدون پس‌زمینه قهوه‌ای پیش‌فرض
  void _showNotice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: Colors.black,
        content: Text(message, style: const TextStyle(color: Colors.white)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _sendOtp() async {
    final String phone = _phoneController.text.trim();
    if (phone.length < 10) {
      _showNotice('لطفاً شماره موبایل معتبر وارد کنید');
      return;
    }

    setState(() => _isLoading = true);
    // تایم‌اوت و بستن قطعی اتصال | قطعی شبکه دکمه را گیر نمی‌اندازد و سوکت نشت نمیکند.
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final Uri uri = Uri.parse('${widget.config.effectiveApiBaseUrl}auth/send-otp');
      final HttpClientRequest request = await client
          .postUrl(uri)
          .timeout(const Duration(seconds: 15));
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.add(utf8.encode(jsonEncode(<String, String>{'phone': phone})));
      final HttpClientResponse response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      final String body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));
      final dynamic decoded = jsonDecode(body);
      final bool success = decoded is Map<String, dynamic> && decoded['success'] == true;
      if (!mounted) return;
      if (response.statusCode == 200 && success) {
        setState(() {
          _step = 2;
          _isLoading = false;
        });
        if (decoded['mock'] == true) {
          _showNotice('حالت آزمایشی: کد تایید شما 1234 است');
        }
      } else {
        setState(() => _isLoading = false);
        final String message =
            decoded is Map<String, dynamic> && decoded['message'] != null
                ? decoded['message'].toString()
                : 'خطا در ارسال کد';
        // محدودیت ارسال یعنی کد قبلی هنوز معتبر است | مستقیم به کادر کد برو
        if (response.statusCode == 429 || message.contains('معتبر')) {
          setState(() => _step = 2);
          _showNotice('کد قبلی هنوز معتبر است | همون کد رو در کادر زیر وارد کن');
        } else {
          _showNotice(message);
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showNotice('خطا در برقراری ارتباط با سرور');
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _verifyOtp() async {
    final String code = _otpController.text.trim();
    if (code.isEmpty) return;

    setState(() => _isLoading = true);
    // تایم‌اوت و بستن قطعی اتصال | قطعی شبکه دکمه را گیر نمی‌اندازد و سوکت نشت نمیکند.
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final Uri uri = Uri.parse('${widget.config.effectiveApiBaseUrl}auth/verify-otp');
      final HttpClientRequest request = await client
          .postUrl(uri)
          .timeout(const Duration(seconds: 15));
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.add(
        utf8.encode(
          jsonEncode(<String, String>{
            'phone': _phoneController.text.trim(),
            'code': code,
          }),
        ),
      );
      final HttpClientResponse response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      final String body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));
      final dynamic decoded = jsonDecode(body);
      final bool success = decoded is Map<String, dynamic> && decoded['success'] == true;
      if (!mounted) return;
      if (response.statusCode == 200 && success) {
        final Map<String, dynamic> data = decoded;
        final Map<String, dynamic> user =
            data['user'] as Map<String, dynamic>? ?? <String, dynamic>{};
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        await prefs.setString('wptf_auth_token', (data['token'] ?? '').toString());
        await prefs.setString('wptf_user_phone', (user['phone'] ?? '').toString());
        await prefs.setString('wptf_user_name', (user['name'] ?? '').toString());
        if (!mounted) return;
        setState(() {
          _isLoggedIn = true;
          _userPhone = (user['phone'] ?? '').toString();
          _userName = (user['name'] ?? '').toString();
          _isLoading = false;
        });
        // نشست استاتیک دیدگاه‌ها | از این لحظه ثبت دیدگاه با نام کاربر است.
        UserSession.isLoggedIn = true;
        UserSession.displayName = _userName;
        unawaited(_refreshOrderCount());
      } else {
        setState(() => _isLoading = false);
        _showNotice(
          decoded is Map<String, dynamic> && decoded['message'] != null
              ? decoded['message'].toString()
              : 'کد اشتباه است',
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showNotice('خطا در برقراری ارتباط با سرور');
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _logout() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove('wptf_auth_token');
    await prefs.remove('wptf_user_phone');
    await prefs.remove('wptf_user_name');
    if (!mounted) return;
    setState(() {
      _isLoggedIn = false;
      _orderCountRequest++;
      _orderCount = 0;
      _step = 1;
      _phoneController.clear();
      _otpController.clear();
    });
    UserSession.isLoggedIn = false;
    UserSession.displayName = '';
  }

  @override
  Widget build(BuildContext context) {
    // تا پایان بررسی نشست، اسکلتون | فلش شدن صفحه ورود برای کاربر واردشده باگ است.
    return _checking ? _buildSkeletonView() : _isLoggedIn ? _buildLoggedInView() : _buildLoginView();
  }

  /// اسکلتون پروفایل | هم‌چیدمان با نمای واردشده: کارت کاربر + کاشیهای منو.
  Widget _buildSkeletonView() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // کارت کاربر | آواتار + دو خط نام و شماره.
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Dk.border),
            ),
            child: Row(
              children: <Widget>[
                const SkeletonCircle(size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      // عرض ثابت | FractionallySizedBox داخل Row بی‌نهایت میشود.
                      SkeletonBox(width: 120, height: 13, radius: 4),
                      const SizedBox(height: 8),
                      SkeletonBox(width: 90, height: 11, radius: 4),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // کاشیهای منو | چهار ردیف با ارتفاع کاشی واقعی (۷۲).
          for (int i = 0; i < 4; i++) ...<Widget>[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Dk.border),
              ),
              child: Row(
                children: <Widget>[
                  SkeletonBox(width: 22, height: 22, radius: 6),
                  const SizedBox(width: 12),
                  SkeletonBox(width: 110, height: 12, radius: 4),
                ],
              ),
            ),
            if (i < 3) const SizedBox(height: 0),
          ],
        ],
      ),
    );
  }

  Widget _buildLoginView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Dk.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.lock_outline_rounded,
                size: 48,
                color: widget.config.primaryColor,
              ),
              const SizedBox(height: 12),
              Text(
                _step == 1
                    ? 'ورود / ثبت‌نام در ${widget.config.appName}'
                    : 'تایید شماره موبایل',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Dk.text1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _step == 1
                    ? 'برای دسترسی به سفارش‌ها، شماره موبایل خود را وارد کنید.'
                    : 'کد تایید ارسال‌شده به شماره ${_phoneController.text} را وارد کنید.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Dk.text3),
              ),
              const SizedBox(height: 20),
              if (_step == 1) ...<Widget>[
                TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    hintText: '۰۹۱۲۳۴۵۶۷۸۹',
                    hintStyle: const TextStyle(color: Dk.text4),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: widget.config.primaryColor,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: _isLoading ? null : _sendOtp,
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'دریافت کد تایید',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ] else ...<Widget>[
                TextField(
                  controller: _otpController,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  autofocus: true,
                  style: const TextStyle(
                    fontSize: 18,
                    letterSpacing: 8,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: InputDecoration(
                    hintText: '- - - -',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: widget.config.primaryColor,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: _isLoading ? null : _verifyOtp,
                  child: _isLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'تایید و ورود',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
                TextButton(
                  onPressed: () => setState(() => _step = 1),
                  child: const Text('ویرایش شماره موبایل', style: TextStyle(fontSize: 12)),
                ),
                // کد ۲ دقیقه اعتبار دارد | اگر منقضی شد دوباره بفرست
                TextButton(
                  onPressed: _isLoading ? null : _sendOtp,
                  child: const Text(
                    'ارسال مجدد کد تایید',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              // مهمان هم به علاقه‌مندی‌ها دسترسی دارد | ذخیره روی خود دستگاه است.
              if (widget.config.favoritesEnabled)
                ListenableBuilder(
                  listenable: FavoritesManager.instance,
                  builder: (BuildContext context, Widget? _) =>
                      _buildProfileTile(
                    Icons.favorite_border_rounded,
                    'علاقه‌مندی‌ها',
                    () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => FavoritesScreen(config: widget.config),
                      ),
                    ),
                    badgeCount: FavoritesManager.instance.count,
                  ),
                ),
              // مهمان هم به پشتیبانی و درباره دسترسی دارد | لاگین لازم نیست.
              _buildProfileTile(
                Icons.support_agent_outlined,
                'پشتیبانی و تماس با ما',
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SupportScreen(config: widget.config),
                  ),
                ),
              ),
              _buildProfileTile(
                Icons.info_outline,
                'درباره ${widget.config.appName}',
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AboutScreen(config: widget.config),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoggedInView() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Dk.border),
          ),
          child: Row(
            children: <Widget>[
              CircleAvatar(
                radius: 28,
                backgroundColor: widget.config.primaryColor.withValues(alpha: 0.12),
                child: Icon(
                  Icons.person,
                  size: 32,
                  color: widget.config.primaryColor,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _userName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Dk.text1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _userPhone,
                      style: const TextStyle(fontSize: 12.5, color: Dk.text3),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildProfileTile(
          Icons.shopping_bag_outlined,
          'سفارش‌های من',
          _openOrders,
          badgeCount: _orderCount,
        ),
        // تنظیم ۱۸ | علاقه‌مندی‌ها | با شمارندهٔ زنده | کاملاً محلی.
        if (widget.config.favoritesEnabled)
          ListenableBuilder(
            listenable: FavoritesManager.instance,
            builder: (BuildContext context, Widget? _) => _buildProfileTile(
              Icons.favorite_border_rounded,
              'علاقه‌مندی‌ها',
              () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => FavoritesScreen(config: widget.config),
                ),
              ),
              badgeCount: FavoritesManager.instance.count,
            ),
          ),
        _buildProfileTile(
          Icons.location_on_outlined,
          'آدرس‌های من',
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AddressesScreen(config: widget.config),
            ),
          ),
        ),
        _buildProfileTile(
          Icons.support_agent_outlined,
          'پشتیبانی و تماس با ما',
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SupportScreen(config: widget.config),
            ),
          ),
        ),
        _buildProfileTile(
          Icons.info_outline,
          'درباره ${widget.config.appName}',
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AboutScreen(config: widget.config),
            ),
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: Dk.discount,
            side: const BorderSide(color: Dk.discount),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: _logout,
          icon: const Icon(Icons.logout, size: 18),
          label: const Text(
            'خروج از حساب کاربری',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  Widget _buildProfileTile(
    IconData icon,
    String title,
    VoidCallback onTap, {
    int? badgeCount,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Dk.border),
      ),
      child: ListTile(
        leading: badgeCount == null
            ? Icon(icon, color: Dk.text2, size: 22)
            : Badge(
                isLabelVisible: badgeCount > 0,
                label: Text(
                  toPersianDigits('$badgeCount'),
                  style: const TextStyle(color: Colors.white, fontSize: 9),
                ),
                backgroundColor: Dk.discount,
                child: Icon(icon, color: Dk.text2, size: 22),
              ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Dk.text1,
          ),
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 14, color: Dk.text4),
        onTap: onTap,
      ),
    );
  }
}
