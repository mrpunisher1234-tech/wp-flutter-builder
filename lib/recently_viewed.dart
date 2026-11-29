import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'favorites_screen.dart';
import 'main.dart';
import 'native_mode.dart';
import 'skeleton.dart';

/// تنظیم ۲۱ | بازدیدهای اخیر | کاملاً محلی روی دستگاه کاربر
/// (SharedPreferences) | بدون هیچ اندپوینت یا جدول تازهٔ وردپرس |
/// مدیریتش هم‌سبک FavoritesManager است (سینگلتون ChangeNotifier | صف تغییرها
/// قبل از پایان بازیابی | اسنپ‌شات کامل مشترک از wpItemSnapshot).
class RecentlyViewedManager extends ChangeNotifier {
  RecentlyViewedManager._() {
    _restoreFuture = _loadFromPrefs();
  }

  static final RecentlyViewedManager instance = RecentlyViewedManager._();

  static const String _storageKey = 'wptf_recently_viewed_v1';
  static const int _maxItems = 12;

  bool _uiEnabled = false;
  bool get uiEnabled => _uiEnabled;

  /// گیت نمایش ردیف | فقط با تغییر واقعی notify میکند تا ردیف با آمدن
  /// /config زنده، بدون ریبیلد اپ ظاهر یا غایب شود.
  void setUiEnabled(bool enabled) {
    if (_uiEnabled == enabled) return;
    _uiEnabled = enabled;
    notifyListeners();
  }

  late final Future<void> _restoreFuture;
  Future<void> get ready => _restoreFuture;

  // الگوی ریس FavoritesManager/CartManager | تغییرِ قبل از پایان بازیابی هم
  // اجرا میشود و هم در صف میماند تا روی دادهٔ بازیابی‌شده دوباره اعمال شود.
  bool _restored = false;
  bool get isReady => _restored;
  final List<VoidCallback> _pendingMutations = <VoidCallback>[];

  /// بهترتیب بازدید | قدیمیترین اول | getter معکوس میدهد تا تازهترین اول.
  final Map<int, Map<String, dynamic>> _snapshots =
      <int, Map<String, dynamic>>{};

  List<WpItem> get items => _snapshots.values
      .map(wpItemFromSnapshot)
      .toList(growable: false)
      .reversed
      .toList(growable: false);

  int get count => _snapshots.length;

  /// ثبت بازدید | فقط محصول و شناسهٔ معتبر | محصول دیده‌شده به تازه‌ترین
  /// میرود و از ۱۲ مورد بیشتر، قدیمیترینها حذف میشوند.
  void recordView(WpItem item) {
    if (!item.isProduct || item.id <= 0) return;
    final int viewedAt = DateTime.now().millisecondsSinceEpoch;
    _mutate(() {
      _snapshots.remove(item.id);
      _snapshots[item.id] = <String, dynamic>{
        ...wpItemSnapshot(item),
        'viewed_at': viewedAt,
      };
      while (_snapshots.length > _maxItems) {
        _snapshots.remove(_snapshots.keys.first);
      }
    });
  }

  String _seenLabel(int productId) {
    final Object? timestamp = _snapshots[productId]?['viewed_at'];
    if (timestamp is! int) return '';
    final Duration age = Duration(
      milliseconds: DateTime.now().millisecondsSinceEpoch - timestamp,
    );
    if (age.inMinutes < 1) return 'همین حالا';
    if (age.inHours < 1) {
      return '${toPersianDigits('${age.inMinutes}')} دقیقه پیش';
    }
    if (age.inDays < 1) return '${toPersianDigits('${age.inHours}')} ساعت پیش';
    if (age.inDays == 1) return 'دیروز';
    return '${toPersianDigits('${age.inDays}')} روز پیش';
  }

  void clearAll() => _mutate(() {
    _snapshots.clear();
  });

  void _mutate(VoidCallback mutation) {
    if (!_restored) _pendingMutations.add(mutation);
    mutation();
    _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      await _restoreFuture;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _storageKey,
        jsonEncode(_snapshots.values.toList(growable: false)),
      );
    } catch (_) {
      // خطای ذخیره | دادهٔ حافظهای سر جایش میماند.
    }
  }

  Future<void> _loadFromPrefs() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String raw = prefs.getString(_storageKey) ?? '';
      final dynamic decoded = raw.isEmpty ? null : jsonDecode(raw);
      if (decoded is List) {
        for (final dynamic row in decoded) {
          if (row is Map) {
            final Map<String, dynamic> snapshot = row.cast<String, dynamic>();
            final int id = (snapshot['id'] as num?)?.toInt() ?? 0;
            if (id > 0) _snapshots[id] = snapshot;
          }
        }
      }
    } catch (_) {
      // دادهٔ خراب | بیصدا خالی میشود | بازدیدهای اخیر هرگز اپ را نمیشکند.
    } finally {
      _restored = true;
      for (final VoidCallback mutation in _pendingMutations) {
        mutation();
      }
      _pendingMutations.clear();
      notifyListeners();
    }
  }
}

// ─────────── ثابت‌های ظاهری ───────────
const Color _albumBlack = Color(0xFF111113);
const Color _albumMeta = Color(0xFF7D8088);
const Color _albumBand = Color(0xFFF8F9FB);
const Color _albumBorder = Color(0xFFC2C6D0);
const Color _albumPinAccent = Color(0xFFE03A5F);
const double _boxRadius = 12;
const double _boxStroke = 1.2;
const double _edgeFade = 14;

class RecentlyViewedShelf extends StatelessWidget {
  const RecentlyViewedShelf({
    super.key,
    required this.config,
    this.loading = false,
  });

  final AppConfig config;
  final bool loading;

  static const List<double> _angles = <double>[
    -0.026,
    0.021,
    -0.014,
    0.018,
    -0.020,
    0.012,
  ];

  @override
  Widget build(BuildContext context) {
    final RecentlyViewedManager history = RecentlyViewedManager.instance;
    final FavoritesManager favorites = FavoritesManager.instance;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        history,
        if (config.favoritesEnabled) favorites,
      ]),
      builder: (BuildContext context, Widget? child) {
        if (!history.uiEnabled || (history.isReady && history.count == 0)) {
          return const SizedBox.shrink();
        }
        final bool showHeart = config.favoritesEnabled && favorites.uiEnabled;
        final bool busy =
            loading || !history.isReady || (showHeart && !favorites.isReady);
        final List<WpItem> items = busy ? const <WpItem>[] : history.items;
        final int count = history.isReady ? history.count : 3;
        final bool showSeen =
            busy ||
            items.any((WpItem item) => history._seenLabel(item.id).isNotEmpty);
        final _PolaroidSize size = _PolaroidSize(
          MediaQuery.textScalerOf(context),
        );
        final double cardHeight = size.height(showSeen);

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            // ۱) کادر صافِ foreground روی محتوا
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.all(Radius.circular(_boxRadius)),
                border: Border.fromBorderSide(
                  BorderSide(color: _albumBorder, width: _boxStroke),
                ),
              ),
              // ۲) تورفتگی محتوا به اندازه ضخامت بوردر + کلیپ داخل کادر
              child: Padding(
                padding: const EdgeInsets.all(_boxStroke),
                child: ClipRRect(
                  borderRadius: const BorderRadius.all(
                    Radius.circular(_boxRadius - _boxStroke),
                  ),
                  child: ColoredBox(
                    color: _albumBand,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 14, 0, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          _header(busy, history.clearAll),
                          const SizedBox(height: 12),
                          SizedBox(
                            // فضای اضافه‌ی بالا/پایین برای تاب‌خوردن کارت
                            // و پرواز پین
                            height: cardHeight + 34,
                            // ۳) محو نرمِ کارت‌ها پیش از رسیدن به بوردر چپ و راست
                            child: ShaderMask(
                              blendMode: BlendMode.dstIn,
                              shaderCallback: (Rect bounds) {
                                final double f = bounds.width <= 0
                                    ? 0
                                    : (_edgeFade / bounds.width).clamp(
                                        0.0,
                                        0.45,
                                      );
                                return LinearGradient(
                                  colors: const <Color>[
                                    Colors.transparent,
                                    Colors.black,
                                    Colors.black,
                                    Colors.transparent,
                                  ],
                                  stops: <double>[0, f, 1 - f, 1],
                                ).createShader(bounds);
                              },
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                clipBehavior: Clip.none,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                itemCount: count,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 12),
                                itemBuilder: (BuildContext context, int index) {
                                  final WpItem? item = busy
                                      ? null
                                      : items[index];
                                  void openProduct() {
                                    if (item == null) return;
                                    Navigator.of(context).push<void>(
                                      MaterialPageRoute<void>(
                                        builder: (_) => NativeDetailScreen(
                                          config: config,
                                          item: item,
                                        ),
                                      ),
                                    );
                                  }

                                  return Center(
                                    child: _Polaroid(
                                      key: item == null
                                          ? null
                                          : ValueKey<int>(item.id),
                                      size: size,
                                      item: item,
                                      index: index,
                                      baseAngle:
                                          _angles[index % _angles.length],
                                      seen: item == null
                                          ? ''
                                          : history._seenLabel(item.id),
                                      showSeen: showSeen,
                                      showHeart: showHeart,
                                      saved:
                                          item != null &&
                                          favorites.isFavorite(item.id),
                                      primaryColor: config.primaryColor,
                                      onOpen: openProduct,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _header(bool loading, VoidCallback onClear) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (loading)
                  const SkeletonBox(width: 84, height: 17, radius: 2)
                else
                  Semantics(
                    header: true,
                    child: const Text(
                      'بازدیدهای اخیر',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: _albumBlack,
                        height: 1.3,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (loading)
            const SizedBox(
              width: 58,
              height: 44,
              child: Center(
                child: SkeletonBox(width: 42, height: 11, radius: 2),
              ),
            )
          else
            TextButton(
              onPressed: onClear,
              style: TextButton.styleFrom(
                foregroundColor: _albumBlack,
                minimumSize: const Size(58, 44),
                padding: const EdgeInsets.symmetric(horizontal: 2),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'پاک کردن',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: _albumBlack,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PolaroidSize {
  _PolaroidSize(TextScaler scale)
    : title = (scale.scale(11) * 2.7).ceilToDouble(),
      price = math.max(22, (scale.scale(12) * 1.2).ceilToDouble()),
      seen = (scale.scale(9.5) * 1.2).ceilToDouble();

  final double title, price, seen;
  static const double photo = 106;
  static const double footer = 28;

  double height(bool showSeen) =>
      9 +
      8 +
      photo +
      8 +
      title +
      5 +
      price +
      (showSeen ? 4 + seen : 0) +
      6 +
      footer +
      10;
}

// ════════════════════════════════════════════════════════════
//  کارت پلاروید با پین سه‌بعدی متحرک
//  ورود پله‌ای ← افتادن پین ← له‌شدن + موج ← تاب میرا ← درخشش
//  لمس: فرورفتن پین + تاب‌خوردن کارت (جهت هر بار عوض می‌شود)
// ════════════════════════════════════════════════════════════
class _Polaroid extends StatefulWidget {
  const _Polaroid({
    super.key,
    required this.size,
    required this.item,
    required this.index,
    required this.baseAngle,
    required this.seen,
    required this.showSeen,
    required this.showHeart,
    required this.saved,
    required this.primaryColor,
    required this.onOpen,
  });

  final _PolaroidSize size;
  final WpItem? item;
  final int index;
  final double baseAngle;
  final String seen;
  final bool showSeen, showHeart, saved;
  final Color primaryColor;
  final VoidCallback onOpen;

  @override
  State<_Polaroid> createState() => _PolaroidState();
}

class _PolaroidState extends State<_Polaroid>
    with TickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  static const double _width = 148;
  static const double _cardTop = 9; // فاصله‌ی کارت از بالای SizedBox
  static const double _pinY = 12; // مرکز پین (مرکز چرخش کارت)
  static const double _impact = 0.26; // لحظه‌ی برخورد پین

  late final AnimationController _enter;
  late final AnimationController _tap;
  late final AnimationController _press;
  late final AnimationController _shine;
  Timer? _entranceTimer;

  double _tapDir = 1;
  bool _reduceMotion = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _enter = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    _tap = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _press = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 110),
      reverseDuration: const Duration(milliseconds: 240),
    );
    _shine = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 756),
    );

    if (widget.item == null) return; // اسکلتون | بدون انیمیشن

    _enter.addStatusListener((AnimationStatus s) {
      if (s == AnimationStatus.completed && mounted && !_reduceMotion) {
        _shine.forward();
      }
    });
    _entranceTimer = Timer(
      Duration(milliseconds: 140 * math.min(widget.index, 3)),
      () {
        if (!mounted) return;
        _reduceMotion = MediaQuery.disableAnimationsOf(context);
        if (_reduceMotion) {
          _enter.value = 1;
        } else {
          _enter.forward();
        }
      },
    );
  }

  @override
  void dispose() {
    _entranceTimer?.cancel();
    _enter.dispose();
    _tap.dispose();
    _press.dispose();
    _shine.dispose();
    super.dispose();
  }

  void _handleTap() {
    final WpItem? product = widget.item;
    if (product == null) return;
    _press.reverse();
    if (!_reduceMotion) {
      _tapDir = -_tapDir;
      _tap.forward(from: 0);
    }
    FavoritesManager.instance.refreshSnapshot(product);
    widget.onOpen();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final WpItem? product = widget.item;
    final double height = widget.size.height(widget.showSeen);
    final Widget face = _face(product);

    // ── حالت اسکلتون: کارت ثابت + دایره‌ی خاکستری به‌جای پین ──
    if (product == null) {
      return Transform.rotate(
        angle: widget.baseAngle,
        child: SizedBox(
          width: _width,
          height: height,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned(top: _cardTop, left: 3, right: 3, child: face),
              const Positioned(
                left: _width / 2 - 7,
                top: _pinY - 7,
                width: 14,
                height: 14,
                child: IgnorePointer(child: SkeletonCircle(size: 14)),
              ),
            ],
          ),
        ),
      );
    }

    final double pivotY = -1 + 2 * (_pinY / height);

    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_enter, _tap, _press, _shine]),
      child: face,
      builder: (BuildContext context, Widget? faceChild) {
        final double t = _enter.value;

        // کارت
        final double cardP = Curves.easeOutCubic.transform(
          (t / _impact).clamp(0.0, 1.0),
        );
        final double cardOpacity = (t / 0.12).clamp(0.0, 1.0);
        final double cardScale = 1 + 0.07 * (1 - cardP);

        // پین
        final double pinP = ((t - 0.05) / (_impact - 0.05)).clamp(0.0, 1.0);
        final double lift = 1 - Curves.easeInQuad.transform(pinP);
        final double pinOpacity = (pinP * 4).clamp(0.0, 1.0);
        final double squash = math.sin(
          math.pi * ((t - _impact) / 0.09).clamp(0.0, 1.0),
        );

        // تاب خوردن بعد از برخورد (نوسان میرا)
        final double s = ((t - _impact) / (1 - _impact)).clamp(0.0, 1.0);
        final double enterDir = widget.index.isEven ? 1 : -1;
        final double enterSwing = t <= _impact
            ? 0
            : enterDir *
                  0.10 *
                  math.exp(-4.0 * s) *
                  math.sin(2 * math.pi * 2.25 * s);

        final double u = _tap.value;
        final double tapSwing = (u <= 0 || u >= 1)
            ? 0
            : _tapDir *
                  0.075 *
                  math.exp(-4.2 * u) *
                  math.sin(2 * math.pi * 2 * u);

        final double angle = widget.baseAngle + enterSwing + tapSwing;

        // حلقه‌ی موج
        final double rk = ((t - _impact) / 0.35).clamp(0.0, 1.0);
        final bool showRipple = t > _impact && rk < 1;
        final double rippleSize = 18 + 46 * Curves.easeOutCubic.transform(rk);

        // درخشش
        final double shineK = _shine.isAnimating ? _shine.value : -1;

        return Transform(
          alignment: Alignment(0, pivotY),
          transform: Matrix4.rotationZ(angle),
          child: SizedBox(
            width: _width,
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Positioned(
                  top: _cardTop,
                  left: 3,
                  right: 3,
                  child: Opacity(
                    opacity: cardOpacity,
                    child: Transform.scale(
                      scale: cardScale,
                      alignment: Alignment.topCenter,
                      child: faceChild,
                    ),
                  ),
                ),
                if (showRipple)
                  Positioned(
                    left: _width / 2 - rippleSize / 2,
                    top: _pinY - rippleSize / 2,
                    width: rippleSize,
                    height: rippleSize,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _albumPinAccent.withValues(
                              alpha: 0.45 * (1 - rk),
                            ),
                            width: 1.6,
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: _width / 2 - 20,
                  top: _pinY - 20,
                  width: 40,
                  height: 40,
                  child: IgnorePointer(
                    child: Opacity(
                      opacity: pinOpacity,
                      child: CustomPaint(
                        painter: _PinPainter(
                          lift: lift,
                          press: _press.value,
                          squash: squash,
                          shine: shineK,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ───────── بدنه‌ی کارت ─────────
  Widget _face(WpItem? product) {
    final _PolaroidSize size = widget.size;
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(Radius.circular(2)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Color(0x18000000),
            blurRadius: 9,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(2)),
          side: BorderSide(color: Color(0xFFE2E4EA), width: 1),
        ),
        child: InkWell(
          onTap: product == null ? null : _handleTap,
          onTapDown: product == null ? null : (_) => _press.forward(),
          onTapCancel: product == null ? null : () => _press.reverse(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  key: const ValueKey<String>('recent-product-photo'),
                  height: _PolaroidSize.photo,
                  width: double.infinity,
                  child: _photo(product),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: size.title,
                  child: product == null
                      ? const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: <Widget>[
                            SkeletonBox(width: 108, height: 8, radius: 2),
                            SkeletonBox(width: 80, height: 8, radius: 2),
                          ],
                        )
                      : Text(
                          product.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                            color: _albumBlack,
                          ),
                        ),
                ),
                const SizedBox(height: 5),
                SizedBox(
                  height: size.price,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: product == null
                        ? const SkeletonBox(width: 75, height: 10, radius: 2)
                        : Text(
                            product.inStock
                                ? formatToman(
                                    product.onSale &&
                                            product.salePrice.isNotEmpty
                                        ? product.salePrice
                                        : product.price,
                                  )
                                : 'ناموجود',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                              color: product.inStock
                                  ? _albumBlack
                                  : Dk.discount,
                            ),
                          ),
                  ),
                ),
                if (widget.showSeen) ...<Widget>[
                  const SizedBox(height: 4),
                  SizedBox(
                    height: size.seen,
                    child: product == null
                        ? const Center(
                            widthFactor: 1,
                            child: SkeletonBox(width: 43, height: 7, radius: 2),
                          )
                        : Text(
                            widget.seen,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 9.5,
                              height: 1.2,
                              color: _albumMeta,
                            ),
                          ),
                  ),
                ],
                const SizedBox(height: 6),
                _purchaseFooter(product),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _purchaseFooter(WpItem? product) => SizedBox(
    height: _PolaroidSize.footer,
    child: Row(
      children: <Widget>[
        Expanded(
          child: FittedBox(
            alignment: AlignmentDirectional.centerStart,
            fit: BoxFit.scaleDown,
            child: product == null
                ? const SkeletonBox(width: 24, height: 12, radius: 2)
                : product.inStock && product.purchasable
                ? ProductCardCartAction(
                    item: product,
                    primaryColor: widget.primaryColor,
                    onTap: _handleTap,
                    compact: true,
                  )
                : const SizedBox.shrink(),
          ),
        ),
        if (widget.showHeart)
          SizedBox(
            width: _PolaroidSize.footer,
            height: _PolaroidSize.footer,
            child: product == null
                ? const Center(child: SkeletonCircle(size: 14))
                : IconButton(
                    tooltip: widget.saved
                        ? 'حذف از علاقه‌مندی‌ها'
                        : 'افزودن به علاقه‌مندی‌ها',
                    isSelected: widget.saved,
                    icon: const Icon(Icons.favorite_border_rounded),
                    selectedIcon: const Icon(Icons.favorite_rounded),
                    iconSize: 16,
                    color: widget.saved ? _albumPinAccent : _albumMeta,
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => FavoritesManager.instance.toggle(product),
                  ),
          ),
      ],
    ),
  );

  Widget _photo(WpItem? product) {
    if (product == null) return const SkeletonBox(radius: 0);
    const Widget fallback = ColoredBox(
      color: Color(0xFFF1F1F3),
      child: Center(
        child: Icon(Icons.image_outlined, size: 35, color: Color(0xFF5A5A60)),
      ),
    );
    final Widget image = product.featuredImage.isEmpty
        ? fallback
        : Image.network(
            product.featuredImage,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          );
    return product.inStock ? image : Opacity(opacity: .6, child: image);
  }
}

// ─────────── پین سه‌بعدی براق ───────────
class _PinPainter extends CustomPainter {
  const _PinPainter({
    required this.lift,
    required this.press,
    required this.squash,
    required this.shine,
  });

  final double lift; // ۱ = در هوا، ۰ = نشسته روی کارت
  final double press; // ۰..۱ فشرده شدن با لمس
  final double squash; // له‌شدن لحظه‌ی برخورد
  final double shine; // ۰..۱ جاروی نور | منفی = خاموش

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = Offset(size.width / 2, size.height / 2);
    const double r = 8.5;

    // ── سایه‌ی نرم پین روی کاغذ ──
    final Offset sOff = Offset(
      2.6 + 9 * lift - 1.2 * press,
      4.0 + 12 * lift - 1.5 * press,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: c + sOff,
        width: r * 2.1 * (1 + 0.1 * lift),
        height: r * 1.6 * (1 + 0.1 * lift),
      ),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.30 * (1 - 0.65 * lift))
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2.2 + 3.5 * lift),
    );
    // سایه‌ی تماس تیز (فقط وقتی نشسته)
    if (lift < 0.6) {
      canvas.drawCircle(
        c + const Offset(1.0, 1.6),
        r,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.35 * (1 - lift / 0.6))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
      );
    }

    // ── سر پین ──
    final double sc = (1 + 0.8 * lift) * (1 - 0.13 * press);
    canvas.save();
    canvas.translate(c.dx, c.dy - 20 * lift);
    canvas.scale(sc * (1 + 0.10 * squash), sc * (1 - 0.10 * squash));

    final Rect disc = Rect.fromCircle(center: Offset.zero, radius: r);

    // بدنه
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.4),
          radius: 1.0,
          colors: <Color>[
            Color(0xFFFF8CA1),
            Color(0xFFE03A5F),
            Color(0xFF8E1230),
          ],
          stops: <double>[0.0, 0.5, 1.0],
        ).createShader(disc),
    );

    // لبه
    canvas.drawCircle(
      Offset.zero,
      r - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x66460A19),
    );

    // گنبد داخلی
    final Rect dome = Rect.fromCircle(center: Offset.zero, radius: r * 0.62);
    canvas.drawCircle(
      Offset.zero,
      r * 0.62,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.4, -0.5),
          radius: 0.95,
          colors: <Color>[
            Color(0xFFFFB3C0),
            Color(0xFFEA4B6D),
            Color(0xFFB5203F),
          ],
          stops: <double>[0.0, 0.55, 1.0],
        ).createShader(dome),
    );

    // نور لبه‌ی پایین-راست (بازتاب محیط)
    canvas.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: r - 1.3),
      0.15,
      1.25,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.28),
    );

    // هایلایت اسپیکولار
    canvas.save();
    canvas.translate(-r * 0.30, -r * 0.40);
    canvas.rotate(-0.7);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: r * 0.8, height: r * 0.42),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: r * 0.55, height: r * 0.26),
      Paint()..color = Colors.white.withValues(alpha: 0.92),
    );
    canvas.restore();

    // جاروی نور
    if (shine >= 0 && shine <= 1) {
      canvas.save();
      canvas.clipPath(Path()..addOval(disc));
      canvas.rotate(0.6);
      canvas.translate(-r * 2 + shine * r * 4, 0);
      final Rect band = Rect.fromLTWH(-3.5, -r * 2, 7, r * 4);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            colors: <Color>[
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: 0.6),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(band),
      );
      canvas.restore();
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PinPainter old) =>
      old.lift != lift ||
      old.press != press ||
      old.squash != squash ||
      old.shine != shine;
}
