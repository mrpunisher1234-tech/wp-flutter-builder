import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'product_variations.dart';
import 'checkout_coupon.dart';
import 'checkout_screen.dart';
import 'commerce_rules.dart';
import 'main.dart';
import 'native_mode.dart';

/// مدل آیتم سبد خرید
class CartItem {
  final WpItem item;
  final WpVariation? variation;
  int quantity;

  CartItem({required this.item, this.quantity = 1, this.variation});

  String get key => variationCartKey(item.id, variation);
  int get variationId => variation?.id ?? 0;
  String get featuredImage => (variation?.image.isNotEmpty == true) ? variation!.image : item.featuredImage;
  String get sku => (variation?.sku.isNotEmpty == true) ? variation!.sku : item.sku;
  Map<String, String> get variationAttributes => variation?.attributes ?? const <String, String>{};

  int get unitPrice {
    final String raw = variation != null
        ? (variation!.onSale && variation!.salePrice.isNotEmpty ? variation!.salePrice : variation!.price)
        : (item.onSale && item.salePrice.isNotEmpty ? item.salePrice : item.price);
    // اعشار حذف میشود | «150000.00» نباید ۱۰۰ برابر قیمت شود.
    return int.tryParse(priceIntegerPart(raw)) ?? 0;
  }

  int get unitRegularPrice {
    final String raw = variation != null
        ? (variation!.regularPrice.isNotEmpty ? variation!.regularPrice : variation!.price)
        : (item.regularPrice.isNotEmpty ? item.regularPrice : item.price);
    return int.tryParse(priceIntegerPart(raw)) ?? unitPrice;
  }
}

/// مدیریت مرکزی سبد خرید با ذخیره دائمی در حافظه گوشی (shared_preferences)
class CartManager extends ChangeNotifier {
  static final CartManager instance = CartManager._();

  static const String _storageKey = 'wptf_persisted_cart';

  CartManager._() {
    _restoreFuture = _loadFromPrefs();
  }

  late final Future<void> _restoreFuture;
  bool _restored = false;
  final List<VoidCallback> _pendingMutations = <VoidCallback>[];
  Future<void> get ready => _restoreFuture;
  final List<CartItem> _items = <CartItem>[];
  List<CartItem> get items => List<CartItem>.unmodifiable(_items);

  // تنظیم ۲۹ | زمانسنج یادآور سبد رهاشده | اپوک میلیثانیه در prefs.
  static const String _updatedAtKey = 'wptf_cart_updated_at';
  static const String _remindedAtKey = 'wptf_cart_reminded_at';
  int? _lastUpdatedAt;
  int? _lastRemindedAt;
  int? get lastUpdatedAt => _lastUpdatedAt;
  int? get lastRemindedAt => _lastRemindedAt;

  int get totalCount =>
      _items.fold(0, (int sum, CartItem i) => sum + i.quantity);

  int get totalRegularPrice => _items.fold(
      0, (int sum, CartItem i) => sum + (i.unitRegularPrice * i.quantity));
  int get totalPrice =>
      _items.fold(0, (int sum, CartItem i) => sum + (i.unitPrice * i.quantity));
  int get totalDiscount =>
      (totalRegularPrice - totalPrice) > 0 ? (totalRegularPrice - totalPrice) : 0;

  bool addItem(WpItem item, {WpVariation? variation}) {
    if (item.isVariable && (variation == null || variation.id <= 0 || !variation.inStock || !variation.purchasable)) {
      return false;
    }
    final CartItem candidate = CartItem(item: item, variation: variation);
    _changeCart(() {
      final int index = _items.indexWhere((CartItem entry) => entry.key == candidate.key);
      if (index != -1) {
        _items[index].quantity++;
      } else {
        _items.add(candidate);
      }
    });
    return true;
  }

  void removeOne(WpItem item, {WpVariation? variation}) {
    final String key = variationCartKey(item.id, variation);
    _changeCart(() {
      final int index = _items.indexWhere((CartItem entry) => entry.key == key);
      if (index != -1) {
        if (_items[index].quantity > 1) {
          _items[index].quantity--;
        } else {
          _items.removeAt(index);
        }
      }
    });
  }

  void deleteItem(int itemId, {int variationId = 0}) {
    _changeCart(
      () => _items.removeWhere((CartItem item) => item.item.id == itemId && item.variationId == variationId),
    );
  }

  void deleteCartItem(CartItem target) {
    _changeCart(() => _items.removeWhere((CartItem item) => item.key == target.key));
  }

  void clearCart() {
    _changeCart(_items.clear);
  }

  void _changeCart(VoidCallback mutation) {
    if (!_restored) _pendingMutations.add(mutation);
    mutation();
    // تنظیم ۲۹ | هر تغییر، زمانسنج سبد را بهروز میکند | سبد خالی = صفر
    // و یادآوریِ چرخهٔ قبلی هم ریست میشود تا چرخهٔ تازه تمیز شروع کند.
    if (_items.isEmpty) {
      _lastUpdatedAt = null;
      _lastRemindedAt = null;
    } else {
      _lastUpdatedAt = DateTime.now().millisecondsSinceEpoch;
    }
    _saveToPrefs();
    notifyListeners();
  }

  /// تنظیم ۲۹ | ثبت زمان آخرین یادآوری | هر چرخه فقط یک بار | بدون notify.
  void recordCartReminder() {
    _lastRemindedAt = DateTime.now().millisecondsSinceEpoch;
    _persistRemindedAt();
  }

  Future<void> _persistRemindedAt() async {
    try {
      await _restoreFuture;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      if (_lastRemindedAt == null) {
        await prefs.remove(_remindedAtKey);
      } else {
        await prefs.setInt(_remindedAtKey, _lastRemindedAt!);
      }
    } catch (_) {}
  }

  // --- ذخیره و بازیابی دائمی ---
  // نکته: ساختار ذخیره باید دقیقاً با انتظارات WpItem.fromMap بخواند |
  // فیلدهای قیمت زیر کلید product هستند وگرنه حراج بعد از ری‌استارت می‌پرد.

  Future<void> _saveToPrefs() async {
    try {
      await _restoreFuture;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<Map<String, dynamic>> rawList = _items
              .map((CartItem cartItem) => <String, dynamic>{
                'quantity': cartItem.quantity,
                'variation': cartItem.variation?.toMap(),
                'item': <String, dynamic>{
                  'id': cartItem.item.id,
                  'title': cartItem.item.title,
                  'type': cartItem.item.type,
                  'url': cartItem.item.url,
                  'featured_image': cartItem.item.featuredImage,
                  'product': <String, dynamic>{
                    'product_type': cartItem.item.productType,
                    'price': cartItem.item.price,
                    'regular_price': cartItem.item.regularPrice,
                    'sale_price': cartItem.item.salePrice,
                    'sku': cartItem.item.sku,
                    'on_sale': cartItem.item.onSale,
                    'in_stock': cartItem.item.inStock,
                    'purchasable': cartItem.item.purchasable,
                  },
                },
              })
          .toList();
      await prefs.setString(_storageKey, jsonEncode(rawList));
      // تنظیم ۲۹ | زمانسنجهای یادآور.
      if (_lastUpdatedAt == null) {
        await prefs.remove(_updatedAtKey);
      } else {
        await prefs.setInt(_updatedAtKey, _lastUpdatedAt!);
      }
      if (_lastRemindedAt == null) {
        await prefs.remove(_remindedAtKey);
      } else {
        await prefs.setInt(_remindedAtKey, _lastRemindedAt!);
      }
    } catch (_) {
      // خطای ذخیره | سبد حافظه‌ای سر جایش می‌ماند
    }
  }

  Future<void> _loadFromPrefs() async {
    final List<CartItem> restored = <CartItem>[];
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      _lastUpdatedAt = prefs.getInt(_updatedAtKey);
      _lastRemindedAt = prefs.getInt(_remindedAtKey);
      final String? jsonString = prefs.getString(_storageKey);
      if (jsonString == null || jsonString.isEmpty) return;
      final dynamic decodedCart = jsonDecode(jsonString);
      final List<dynamic> decoded =
          decodedCart is List ? decodedCart : const <dynamic>[];
      for (final dynamic element in decoded) {
        if (element is! Map<String, dynamic>) continue;
        final Map<String, dynamic> itemMap =
            element['item'] as Map<String, dynamic>? ?? <String, dynamic>{};
        final int quantity = (element['quantity'] as num?)?.toInt() ?? 1;
        final WpVariation? variation = element['variation'] is Map
            ? WpVariation.fromMap(
                (element['variation'] as Map).cast<String, dynamic>(),
                mapUrl: AppConfig.mapEmulatorUrl,
              )
            : null;
        if (quantity < 1 || itemMap.isEmpty) continue;
        restored.add(
          CartItem(item: WpItem.fromMap(itemMap), quantity: quantity, variation: variation),
        );
      }
    } catch (_) {
    } finally {
      _items
        ..clear()
        ..addAll(restored);
      _restored = true;
      for (final VoidCallback mutation in _pendingMutations) {
        mutation();
      }
      _pendingMutations.clear();
      notifyListeners();
    }
  }
}

/// نمای اصلی سبد خرید
class CartView extends StatefulWidget {
  final AppConfig config;
  final VoidCallback onGoToShop;

  const CartView({
    super.key,
    required this.config,
    required this.onGoToShop,
  });

  @override
  State<CartView> createState() => _CartViewState();
}

class _CartViewState extends State<CartView> {
  bool _handingOff = false;
  bool _applyingPromo = false;
  int _promoRequest = 0;
  CheckoutCoupon? _promoCoupon;

  @override
  void initState() {
    super.initState();
    CartManager.instance.addListener(_update);
  }

  @override
  void didUpdateWidget(CartView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_canApplyPromo(widget.config) ||
        oldWidget.config.promoCouponCode != widget.config.promoCouponCode ||
        oldWidget.config.effectiveApiBaseUrl != widget.config.effectiveApiBaseUrl) {
      _resetPromoCoupon();
    }
  }

  @override
  void dispose() {
    CartManager.instance.removeListener(_update);
    super.dispose();
  }

  void _update() => setState(_resetPromoCoupon);

  bool _canApplyPromo(AppConfig config) =>
      config.promoBannerEnabled &&
      config.enableCoupons &&
      config.checkoutMode == 'native' &&
      config.paymentGateway != 'bazaar' &&
      config.promoCouponCode.trim().isNotEmpty;

  void _resetPromoCoupon() {
    _promoRequest++;
    _applyingPromo = false;
    _promoCoupon = null;
  }

  void _showCouponNotice(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: Colors.white)),
        backgroundColor: Colors.black,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _togglePromoCoupon() async {
    final AppConfig config = widget.config;
    final CartManager cart = CartManager.instance;
    if (_applyingPromo || !_canApplyPromo(config) || cart.items.isEmpty) return;
    if (_promoCoupon != null) {
      setState(_resetPromoCoupon);
      return;
    }

    final int request = ++_promoRequest;
    setState(() => _applyingPromo = true);
    try {
      final CheckoutCoupon coupon = await validateCheckoutCoupon(
        apiBaseUrl: config.effectiveApiBaseUrl,
        code: config.promoCouponCode.trim(),
        subtotal: cart.totalPrice,
        items: checkoutItemPayloads(cart.items),
      );
      if (!mounted || request != _promoRequest) return;
      if (coupon.discountAmount == 0) {
        _showCouponNotice('این کد تخفیفی برای این سبد ندارد');
        return;
      }
      setState(() => _promoCoupon = coupon);
    } on CouponRejected catch (error) {
      if (mounted && request == _promoRequest) _showCouponNotice(error.message);
    } catch (_) {
      if (mounted && request == _promoRequest) {
        _showCouponNotice('خطا در بررسی کد تخفیف');
      }
    } finally {
      if (mounted && request == _promoRequest) {
        setState(() => _applyingPromo = false);
      }
    }
  }

  void _showHandoffError() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('خطا در انتقال سبد به سایت | دوباره تلاش کنید'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  /// «ادامه فرایند خرید»: سبد فلاتر با یک توکن یک‌بارمصرف به سشن ووکامرس
  /// تزریق می‌شود و وب‌ویو مستقیم روی صفحه تسویه‌حسابِ پُر باز می‌شود.
  /// بدون این پل، وب‌ویو کوکی جدا دارد و «سبد خرید خالی» نشان می‌داد.
  Future<void> _proceedToCheckout() async {
    final List<CartItem> items = CartManager.instance.items;
    if (items.isEmpty || _handingOff || _applyingPromo) return;

    // تنظیم ۱۴ | حالت نیتیو: فرم خرید داخل اپ، فقط صفحه درگاه در مرورگر.
    final AppConfig config = widget.config;
    if (config.checkoutMode == 'native') {
      final CheckoutCoupon? appliedCoupon = _promoCoupon;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => NativeCheckoutScreen(
            config: config,
            initialCoupon: appliedCoupon,
          ),
        ),
      );
      return;
    }

    final String apiBase = widget.config.effectiveApiBaseUrl;
    final String siteBase = apiBase.contains('/wp-json/')
        ? apiBase.split('/wp-json/').first
        : widget.config.siteUrl;

    setState(() => _handingOff = true);
    HttpClient? client;
    try {
      // توکن ورود | اگر کاربر وارد باشد، سرور آدرس پیش‌فرضش را به فرم
      // تسویه‌حساب تزریق می‌کند؛ بدون توکن، همان مسیر مهمان قبلی.
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? authToken = prefs.getString('wptf_auth_token');

      final Uri uri = Uri.parse('${apiBase}cart-handoff');
      client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 5);
      final HttpClientRequest request = await client.postUrl(uri).timeout(const Duration(seconds: 15));
      request.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      request.add(
        utf8.encode(
          jsonEncode(<String, dynamic>{
            'items': checkoutItemPayloads(items),
            if (authToken != null && authToken.isNotEmpty) 'auth_token': authToken,
          }),
        ),
      );
      final HttpClientResponse response = await request.close().timeout(const Duration(seconds: 15));
      final String body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
      if (!mounted) return;
      final dynamic decoded = jsonDecode(body);
      final String? token = decoded is Map<String, dynamic>
          ? decoded['token'] as String?
          : null;
      if (response.statusCode != 200 || token == null || token.isEmpty) {
        _showHandoffError();
        setState(() => _handingOff = false);
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => NativeWebViewScreen(
            title: 'تسویه حساب و پرداخت',
            url: '$siteBase/?wptf_cart_token=$token',
          ),
        ),
      );
      setState(() => _handingOff = false);
    } catch (_) {
      if (!mounted) return;
      _showHandoffError();
      setState(() => _handingOff = false);
    } finally {
      client?.close(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final CartManager cart = CartManager.instance;

    if (cart.items.isEmpty) {
      return _EmptyCartState(
        primaryColor: widget.config.primaryColor,
        onGoToShop: widget.onGoToShop,
      );
    }

    final AppConfig config = widget.config;
    final int subtotal = cart.totalPrice;
    final int couponDiscount = _promoCoupon?.discountAmount ?? 0;
    final int? shipping =
        config.checkoutMode == 'native' && config.paymentGateway != 'bazaar'
        ? shippingCost(
            subtotal: subtotal,
            freeShippingEnabled: config.freeShippingBarEnabled,
            freeShippingThreshold: config.freeShippingThreshold,
            defaultShippingCost: config.defaultShippingCost,
          )
        : null;
    final int total = subtotal + (shipping ?? 0) - couponDiscount;

    return Column(
      children: <Widget>[
        // هدر بالای سبد
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          color: Colors.white,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Text(
                    'سبد خرید شما',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: Dk.text1,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Dk.surface2,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${toPersianDigits('${cart.totalCount}')} کالا',
                      style: const TextStyle(fontSize: 11, color: Dk.text2, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: () => cart.clearCart(),
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.delete_sweep_outlined, size: 18, color: Dk.text3),
                      SizedBox(width: 4),
                      Text('حذف همه', style: TextStyle(fontSize: 11.5, color: Dk.text3)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: Dk.border),

        // لیست کالاها و خلاصه فاکتور
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24, top: 8),
            children: <Widget>[
              ...cart.items.map((CartItem item) => _CartItemCard(
                    cartItem: item,
                    primaryColor: widget.config.primaryColor,
                  )),
              const SizedBox(height: 10),
              // تنظیم ۳۰ | بنر کد تخفیف ویژه | کپی با یک لمس.
              if (widget.config.promoBannerEnabled &&
                  cart.items.isNotEmpty &&
                  (widget.config.promoBannerText.isNotEmpty ||
                      widget.config.promoCouponCode.isNotEmpty))
                _PromoCouponStrip(
                  config: config,
                  applying: _applyingPromo,
                  applied: _promoCoupon != null,
                  onToggle: _canApplyPromo(config) ? _togglePromoCoupon : null,
                ),
              // تنظیم ۲۸ | نوار پیشرفت ارسال رایگان | آستانه از ادمین.
              if (widget.config.freeShippingBarEnabled &&
                  widget.config.freeShippingThreshold > 0 &&
                  cart.items.isNotEmpty)
                _FreeShippingBar(
                  subtotal: subtotal,
                  threshold: widget.config.freeShippingThreshold,
                  primaryColor: widget.config.primaryColor,
                ),
              _InvoiceCard(
                cart: cart,
                shipping: shipping,
                couponDiscount: couponDiscount,
                total: total,
              ),
              // تنظیم ۲۷ | نوار ظریف زمان ارسال | فقط با تیک ادمین و متن پر.
              if (widget.config.faqEnabled &&
                  widget.config.shippingEtaText.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Dk.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.local_shipping_outlined,
                        size: 16,
                        color: widget.config.primaryColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.config.shippingEtaText,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Dk.text2,
                            height: 1.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        // نوار ثابت چسبیده به پایین (ادامه فرایند خرید)
        _StickyBottomBar(
          totalPrice: total,
          hasCouponDiscount: couponDiscount > 0,
          primaryColor: widget.config.primaryColor,
          busy: _handingOff,
          onCheckout: _applyingPromo ? null : _proceedToCheckout,
        ),
      ],
    );
  }
}

/// تنظیم ۲۸ | نوار پیشرفت ارسال رایگان | آستانه باید با تنظیم حملونقل
/// رایگان ووکامرس یکی باشد تا موقع تسویهحساب همخوان بماند | صفر = خاموش.
class _FreeShippingBar extends StatelessWidget {
  const _FreeShippingBar({
    required this.subtotal,
    required this.threshold,
    required this.primaryColor,
  });

  final int subtotal;
  final int threshold;
  final Color primaryColor;

  @override
  Widget build(BuildContext context) {
    final int remaining = threshold - subtotal;
    final bool free = remaining <= 0;
    final double progress = threshold <= 0
        ? 0
        : (subtotal / threshold).clamp(0.0, 1.0);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Dk.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Dk.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                free
                    ? Icons.check_circle_rounded
                    : Icons.local_shipping_outlined,
                size: 16,
                color: free ? Dk.success : primaryColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  free
                      ? 'تبریک! سفارش شما مشمول ارسال رایگان شد 🎉'
                      : 'فقط ${formatToman('$remaining')} دیگر خرید کنید تا ارسال رایگان شود',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: free ? Dk.success : Dk.text1,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: free ? 1.0 : progress,
              minHeight: 8,
              backgroundColor: Dk.surface2,
              valueColor: AlwaysStoppedAnimation<Color>(
                free ? Dk.success : primaryColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const TextStyle _cartActionTextStyle = TextStyle(
  fontSize: 13.5,
  fontWeight: FontWeight.w800,
);

ButtonStyle _cartPrimaryButtonStyle(
  Color color, {
  double horizontalPadding = 24,
}) => ElevatedButton.styleFrom(
  backgroundColor: color,
  foregroundColor: Colors.white,
  padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 12),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  elevation: 0,
);

class _PromoCouponStrip extends StatelessWidget {
  const _PromoCouponStrip({
    required this.config,
    required this.applying,
    required this.applied,
    required this.onToggle,
  });

  final AppConfig config;
  final bool applying;
  final bool applied;
  final VoidCallback? onToggle;

  Future<void> _copyCode(BuildContext context, String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('کد تخفیف کپی شد', style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.black,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String code = config.promoCouponCode.trim();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: config.primaryColor.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (config.promoBannerText.isNotEmpty)
                  Text(
                    config.promoBannerText,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Dk.text1,
                    ),
                  ),
                if (code.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'کد: $code',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Dk.text3,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (code.isNotEmpty) ...<Widget>[
            const SizedBox(width: 8),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                children: <Widget>[
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: config.primaryColor,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () => _copyCode(context, code),
                    child: const Text('کپی کد', style: _cartActionTextStyle),
                  ),
                  if (onToggle != null)
                    ElevatedButton(
                      style: _cartPrimaryButtonStyle(
                        config.primaryColor,
                        horizontalPadding: 14,
                      ),
                      onPressed: applying ? null : onToggle,
                      child: Text(
                        applying ? 'در حال بررسی…' : (applied ? 'حذف کد' : 'اعمال'),
                        style: _cartActionTextStyle,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// کارت تک کالا با استپر تعداد و سطل زباله هوشمند
class _CartItemCard extends StatelessWidget {
  final CartItem cartItem;
  final Color primaryColor;

  const _CartItemCard({required this.cartItem, required this.primaryColor});

  @override
  Widget build(BuildContext context) {
    final WpItem item = cartItem.item;
    final CartManager manager = CartManager.instance;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Dk.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // تصویر کالا
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 86,
              height: 86,
              color: Dk.surface2,
              child: cartItem.featuredImage.isNotEmpty
                  ? Image.network(
                      cartItem.featuredImage,
                      fit: BoxFit.contain,
                      errorBuilder: (_, Object? error, StackTrace? trace) =>
                          const Icon(Icons.image, color: Dk.text4),
                    )
                  : const Icon(Icons.image, color: Dk.text4),
            ),
          ),
          const SizedBox(width: 12),

          // اطلاعات و قیمت و استپر
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Dk.text1,
                    height: 1.4,
                  ),
                ),
                if (cartItem.variationAttributes.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    cartItem.variationAttributes.values.join(' | '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Dk.text3),
                  ),
                ],
                const SizedBox(height: 6),
                const Row(
                  children: <Widget>[
                    Icon(Icons.check_circle_outline, size: 14, color: Dk.success),
                    SizedBox(width: 4),
                    Text('موجود در انبار', style: TextStyle(fontSize: 10.5, color: Dk.success)),
                  ],
                ),
                const SizedBox(height: 10),

                // قیمت و استپر در یک ردیف
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    // استپر تعداد
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Dk.border, width: 1.2),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Row(
                        children: <Widget>[
                          // دکمه مثبت
                          InkWell(
                            onTap: () => manager.addItem(item, variation: cartItem.variation),
                            borderRadius: BorderRadius.circular(6),
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(Icons.add, size: 16, color: Dk.text1),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              toPersianDigits('${cartItem.quantity}'),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Dk.text1),
                            ),
                          ),
                          // دکمه منفی یا سطل زباله
                          InkWell(
                            onTap: () => manager.removeOne(item, variation: cartItem.variation),
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                cartItem.quantity == 1 ? Icons.delete_outline : Icons.remove,
                                size: 16,
                                color: cartItem.quantity == 1 ? Dk.discount : Dk.text1,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // نمایش قیمت | ضربدر تعداد (استاندارد دیجی‌کالا)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        if (item.onSale && item.regularPrice.isNotEmpty)
                          Text(
                            formatToman(
                              '${cartItem.unitRegularPrice * cartItem.quantity}',
                            ),
                            style: const TextStyle(
                              fontSize: 10,
                              color: Dk.text4,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        Text(
                          formatToman(
                            '${cartItem.unitPrice * cartItem.quantity}',
                          ),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: Dk.text1,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// کارت فاکتور و ریز قیمت‌ها
class _InvoiceCard extends StatelessWidget {
  final CartManager cart;
  final int? shipping;
  final int couponDiscount;
  final int total;
  const _InvoiceCard({
    required this.cart,
    required this.shipping,
    required this.couponDiscount,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final int? cost = shipping;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Dk.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'جزئیات قیمت سفارش',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Dk.text1),
          ),
          const SizedBox(height: 14),
          _InvoiceRow(
            label: 'قیمت کالاها (${toPersianDigits('${cart.totalCount}')})',
            value: formatToman('${cart.totalRegularPrice}'),
          ),
          if (cart.totalDiscount > 0) ...<Widget>[
            const SizedBox(height: 10),
            _InvoiceRow(
              label: 'سود شما از خرید',
              value: formatToman('${cart.totalDiscount}'),
              valueColor: Dk.discount,
            ),
          ],
          const SizedBox(height: 10),
          _InvoiceRow(
            label: 'هزینه ارسال',
            value: cost == null
                ? 'محاسبه در مرحله بعد'
                : cost == 0
                ? 'رایگان'
                : formatToman('$cost'),
            valueColor: cost == 0 ? Dk.success : (cost == null ? Dk.text3 : null),
          ),
          if (couponDiscount > 0) ...<Widget>[
            const SizedBox(height: 10),
            _InvoiceRow(
              label: 'تخفیف اعمال‌شده',
              value: '- ${formatToman('$couponDiscount')}',
              valueColor: Dk.discount,
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: Dk.border),
          ),
          _InvoiceRow(
            label: 'مبلغ نهایی قابل پرداخت',
            value: formatToman('$total'),
            isBold: true,
          ),
        ],
      ),
    );
  }
}

class _InvoiceRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool isBold;

  const _InvoiceRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.isBold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            fontSize: isBold ? 13.5 : 12,
            fontWeight: isBold ? FontWeight.w800 : FontWeight.w500,
            color: isBold ? Dk.text1 : Dk.text2,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 14 : 12.5,
            fontWeight: FontWeight.w900,
            color: valueColor ?? Dk.text1,
          ),
        ),
      ],
    );
  }
}

/// نوار ثابت پایینی جهت اتصال به تسویه حساب
class _StickyBottomBar extends StatelessWidget {
  final int totalPrice;
  final bool hasCouponDiscount;
  final Color primaryColor;
  final bool busy;
  final VoidCallback? onCheckout;

  const _StickyBottomBar({
    required this.totalPrice,
    required this.hasCouponDiscount,
    required this.primaryColor,
    required this.busy,
    required this.onCheckout,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: 12 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Dk.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          ElevatedButton(
            style: _cartPrimaryButtonStyle(primaryColor),
            onPressed: busy ? null : onCheckout,
            child: Text(
              busy ? 'در حال انتقال به سایت…' : 'ادامه فرایند خرید',
              style: _cartActionTextStyle,
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                hasCouponDiscount ? 'قیمت بعد از تخفیف' : 'مبلغ قابل پرداخت',
                style: TextStyle(
                  fontSize: 10.5,
                  color: hasCouponDiscount ? Dk.discount : Dk.text3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                formatToman('$totalPrice'),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: hasCouponDiscount ? Dk.discount : Dk.text1,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// وضعیت سبد خرید خالی (Empty State)
class _EmptyCartState extends StatelessWidget {
  final Color primaryColor;
  final VoidCallback onGoToShop;

  const _EmptyCartState({required this.primaryColor, required this.onGoToShop});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: Dk.surface2,
                shape: BoxShape.circle,
                border: Border.all(color: Dk.border),
              ),
              child: const Icon(
                Icons.shopping_bag_outlined,
                size: 48,
                color: Dk.text4,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'سبد خرید شما خالی است!',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Dk.text1),
            ),
            const SizedBox(height: 8),
            const Text(
              'می‌توانید برای مشاهده محصولات جدید به صفحه اصلی بازگردید.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Dk.text3, height: 1.5),
            ),
            const SizedBox(height: 24),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: primaryColor,
                side: BorderSide(color: primaryColor, width: 1.3),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: onGoToShop,
              child: const Text('شروع خرید از فروشگاه', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }
}
