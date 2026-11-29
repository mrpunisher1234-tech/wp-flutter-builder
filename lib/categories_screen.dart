import 'dart:convert';
import 'package:flutter/material.dart';

import 'api_page.dart';

import 'main.dart';
import 'native_mode.dart';
import 'skeleton.dart';

/// مدل داده داینامیک دسته‌بندی ووکامرس
class WpCategory {
  final int id;
  final String name;
  final String slug;
  final int count;
  final String image;

  WpCategory({
    required this.id,
    required this.name,
    required this.slug,
    required this.count,
    required this.image,
  });

  factory WpCategory.fromMap(Map<String, dynamic> map) {
    return WpCategory(
      id: (map['id'] as num?)?.toInt() ?? 0,
      name: ((map['name'] as String?) ?? '').trim(),
      slug: (map['slug'] as String?) ?? '',
      count: (map['count'] as num?)?.toInt() ?? 0,
      image: AppConfig.mapEmulatorUrl(((map['image'] as String?) ?? '').trim()),
    );
  }
}

/// صفحه اصلی تب دسته‌بندی‌ها با اسکرول بی‌نهایت و اسکلتون.
/// فقط دسته‌های فروشگاه (product_cat) | دسته‌های وبلاگ اینجا نیستند.
class CategoriesScreen extends StatefulWidget {
  final AppConfig config;

  const CategoriesScreen({super.key, required this.config});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  final ScrollController _scrollController = ScrollController();
  final List<WpCategory> _categories = <WpCategory>[];

  static const int _pageSize = 10;

  int _page = 1;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  bool _refreshing = false;
  String? _error;
  String? _pageError;

  @override
  void initState() {
    super.initState();
    _fetchCategories();
    _scrollController.addListener(_autoFillViewport);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// نزدیک انتهای لیست (یا صفحه‌ی پرنشده) صفحه بعدی می‌آید.
  /// موقع رفرش غیرفعال است تا دو fetch هم‌زمان و دو اسپینر روی هم نیفتد.
  void _autoFillViewport() {
    if (!_scrollController.hasClients) return;
    if (_refreshing || _isLoadingMore || _isLoading) return;
    if (_scrollController.position.extentAfter >= 400) return;
    if (_hasMore) {
      _fetchMoreCategories();
    }
  }

  Future<void> _fetchCategories({bool refresh = false}) async {
    if (_isLoadingMore || _refreshing) return;
    if (refresh) {
      _refreshing = true;
      setState(() {
        _page = 1;
        _hasMore = true;
        _error = null;
      });
    } else {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final Uri uri = Uri.parse(
        '${widget.config.effectiveApiBaseUrl}categories',
      ).replace(
        queryParameters: <String, String>{
          'per_page': '$_pageSize',
          'page': '1',
          'taxonomy': 'product_cat',
          'orderby': 'count',
          'order': 'DESC',
        },
      );
      final ApiPage response = await fetchApiPage(uri);

      if (response.statusCode == 200) {
        final String body = response.body;
        final List<dynamic> list = jsonDecode(body) as List<dynamic>;

        if (!mounted) return;
        setState(() {
          _categories.clear();
          _categories.addAll(
            list.whereType<Map<String, dynamic>>().map(WpCategory.fromMap),
          );
          _page = 1;
          _hasMore = response.hasNextPage(1);
          _isLoading = false;
          _refreshing = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => _autoFillViewport());
      } else {
        if (!mounted) return;
        setState(() {
          _error = 'خطا در بارگذاری دسته‌بندی‌ها (${response.statusCode})';
          _isLoading = false;
          _refreshing = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'خطا در اتصال به سایت';
        _isLoading = false;
        _refreshing = false;
      });
    }
  }

  Future<void> _fetchMoreCategories() async {
    if (_isLoadingMore || !_hasMore || _isLoading || _refreshing) return;

    setState(() => _isLoadingMore = true);
    final int nextPage = _page + 1;

    try {
      final Uri uri = Uri.parse(
        '${widget.config.effectiveApiBaseUrl}categories',
      ).replace(
        queryParameters: <String, String>{
          'per_page': '$_pageSize',
          'page': '$nextPage',
          'taxonomy': 'product_cat',
          'orderby': 'count',
          'order': 'DESC',
        },
      );
      final ApiPage response = await fetchApiPage(uri);

      if (response.statusCode == 200) {
        final String body = response.body;
        final List<dynamic> list = jsonDecode(body) as List<dynamic>;

        if (!mounted) return;
        setState(() {
          _pageError = null;
          if (list.isEmpty) {
            _hasMore = false;
          } else {
            _categories.addAll(
              list.whereType<Map<String, dynamic>>().map(WpCategory.fromMap),
            );
            _page = nextPage;
            _hasMore = response.hasNextPage(nextPage);
          }
          _isLoadingMore = false;
        });
      } else {
        if (!mounted) return;
        setState(() {
          _isLoadingMore = false;
          _pageError = 'دریافت صفحه بعدی انجام نشد. دوباره تلاش کنید.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingMore = false;
        _pageError = 'ارتباط برای دریافت صفحه بعدی برقرار نشد.';
      });
    }
  }

  void _openCategoryProducts(WpCategory category) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CategoryProductsScreen(
          category: category,
          config: widget.config,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const _CategoriesSkeletonGrid();
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 12),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: widget.config.primaryColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () => _fetchCategories(),
              child: const Text('تلاش مجدد'),
            ),
          ],
        ),
      );
    }

    if (_categories.isEmpty) {
      return const Center(
        child: Text(
          'هیچ دسته‌بندی در فروشگاه تعریف نشده است.',
          style: TextStyle(color: Dk.text3, fontSize: 13),
        ),
      );
    }

    return CustomScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverPadding(
            padding: const EdgeInsets.all(12),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 0.88,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              ),
              delegate: SliverChildBuilderDelegate(
                (BuildContext context, int index) {
                  final WpCategory cat = _categories[index];
                  return _CategoryItemCard(
                    category: cat,
                    primaryColor: widget.config.primaryColor,
                    onTap: () => _openCategoryProducts(cat),
                  );
                },
                childCount: _categories.length,
              ),
            ),
          ),
          if (_pageError != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  children: <Widget>[
                    Text(_pageError!, style: const TextStyle(color: Dk.discount, fontSize: 12)),
                    TextButton(
                      onPressed: () {
                        setState(() => _pageError = null);
                        _fetchMoreCategories();
                      },
                      child: const Text('تلاش مجدد صفحه بعدی'),
                    ),
                  ],
                ),
              ),
            ),
          if (_isLoadingMore)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            ),
        ],
    );
  }
}

/// کارت تک دسته‌بندی (ریسپانسیو با فال‌بک تصویر)
class _CategoryItemCard extends StatelessWidget {
  final WpCategory category;
  final Color primaryColor;
  final VoidCallback onTap;

  const _CategoryItemCard({
    required this.category,
    required this.primaryColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Dk.border),
        ),
        padding: const EdgeInsets.all(8),
        child: Column(
          children: <Widget>[
            // عکس دسته یا آیکون فال‌بک تمیز
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Dk.surface2,
                  borderRadius: BorderRadius.circular(8),
                ),
                width: double.infinity,
                child: category.image.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          category.image,
                          fit: BoxFit.contain,
                          errorBuilder: (_, Object? error, StackTrace? trace) =>
                              const Icon(
                            Icons.category_outlined,
                            size: 36,
                            color: Dk.text4,
                          ),
                        ),
                      )
                    : const Icon(
                        Icons.category_outlined,
                        size: 36,
                        color: Dk.text4,
                      ),
              ),
            ),
            const SizedBox(height: 8),

            // عنوان دسته
            Text(
              category.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Dk.text1,
              ),
            ),
            const SizedBox(height: 4),

            Row(
              children: <Widget>[
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      '${toPersianDigits('${category.count}')} کالا',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Dk.text1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// اسکلتون ۲ ستونه بارگذاری دسته‌ها
class _CategoriesSkeletonGrid extends StatelessWidget {
  const _CategoriesSkeletonGrid();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 0.88,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
        ),
        itemCount: 6,
        itemBuilder: (BuildContext context, int index) {
          return Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Dk.border),
            ),
            padding: const EdgeInsets.all(8),
            child: const Column(
              children: <Widget>[
                Expanded(child: SkeletonBox(radius: 8)),
                SizedBox(height: 10),
                SkeletonBox(width: 80, height: 12, radius: 4),
                SizedBox(height: 6),
                SkeletonBox(width: 45, height: 10, radius: 4),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// صفحه محصولات دسته‌بندی انتخاب‌شده | با slug و صفحه‌بندی واقعی
class CategoryProductsScreen extends StatefulWidget {
  final WpCategory category;
  final AppConfig config;
  final List<WpItem>? localItems;

  const CategoryProductsScreen({
    super.key,
    required this.category,
    required this.config,
    this.localItems,
  });

  @override
  State<CategoryProductsScreen> createState() =>
      _CategoryProductsScreenState();
}

class _CategoryProductsScreenState extends State<CategoryProductsScreen> {
  final ScrollController _scroll = ScrollController();

  static const int _pageSize = 10;

  List<WpItem> _items = <WpItem>[];
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _error;
  String? _pageError;

  // تنظیم ۲۳ | وضعیت مرتب‌سازی/فیلتر | با تغییر، فهرست از صفحهٔ ۱ ریست میشود.
  String _sort = 'newest';
  bool _inStockOnly = false;

  // گارد ریس | اگر کاربر سریع بین چیپ‌ها جابه‌جا شود، جواب چرخهٔ کهنه دور
  // ریخته میشود و هرگز لیست چرخهٔ جدید را خراب نمیکند.
  int _fetchSeq = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_autoFillViewport);
    final List<WpItem>? localItems = widget.localItems;
    if (localItems == null) {
      _fetchProducts();
    } else {
      _items = localItems;
      _loading = false;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _autoFillViewport() {
    if (!_scroll.hasClients) return;
    if (_scroll.position.extentAfter >= 400) return;
    if (_hasMore && !_loadingMore && !_loading) {
      _loadMore();
    }
  }

  Future<void> _fetchProducts() async {
    final int seq = ++_fetchSeq;
    setState(() {
      _loading = true;
      _error = null;
      _items = <WpItem>[];
      _page = 1;
      _hasMore = false;
      _loadingMore = false;
    });

    final List<WpItem>? fetched = await _fetchPage(1, seq);
    if (!mounted || seq != _fetchSeq) return; // جواب چرخهٔ کهنه دور ریخته میشود
    if (fetched == null) return; // خطا نمایش داده شد
    setState(() {
      _items = fetched;
      _loading = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoFillViewport());
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading) return;
    final int seq = _fetchSeq;
    setState(() => _loadingMore = true);

    final List<WpItem>? fetched = await _fetchPage(_page + 1, seq);
    if (!mounted || seq != _fetchSeq) return; // چرخه عوض شده | بیصدا کنار
    if (fetched == null) {
      setState(() {
        _loadingMore = false;
        _pageError = 'دریافت صفحه بعدی انجام نشد. دوباره تلاش کنید.';
      });
      return;
    }
    setState(() {
      _items = <WpItem>[..._items, ...fetched];
      _page++;
      _loadingMore = false;
      _pageError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoFillViewport());
  }

  /// یک صفحه محصول با slug واقعی دسته (نه نام!) | taxonomy=product_cat
  Future<List<WpItem>?> _fetchPage(int page, int seq) async {
    try {
      final Uri uri = Uri.parse(
        '${widget.config.effectiveApiBaseUrl}posts',
      ).replace(
        queryParameters: <String, String>{
          'per_page': '$_pageSize',
          'type': 'product',
          'category': widget.category.slug,
          'page': '$page',
          // تنظیم ۲۳ | مرتب‌سازی/فیلتر فقط وقتی تیک ادمین روشن باشد.
          if (widget.config.sortFilterEnabled && _sort != 'newest')
            'sort': _sort,
          if (widget.config.sortFilterEnabled && _inStockOnly)
            'in_stock': '1',
        },
      );
      final ApiPage response = await fetchApiPage(uri);

      if (!mounted || seq != _fetchSeq) return null;

      if (response.statusCode != 200) {
        setState(() {
          if (_items.isEmpty) {
            _error = 'خطا در بارگذاری محصولات';
          } else {
            _pageError = 'خطا در بارگذاری صفحه بعدی محصولات';
          }
          _loading = false;
        });
        return null;
      }
      final String body = response.body;
      final List<dynamic> list = jsonDecode(body) as List<dynamic>;
      if (!mounted) return null;
      if (seq == _fetchSeq) {
        _hasMore = response.hasNextPage(page);
      }
      return list
          .whereType<Map<String, dynamic>>()
          .map(WpItem.fromMap)
          .toList();
    } catch (_) {
      if (!mounted || seq != _fetchSeq) return null;
      setState(() {
        if (_items.isEmpty) {
          _error = 'خطا در اتصال به اینترنت';
        } else {
          _pageError = 'ارتباط برای دریافت صفحه بعدی برقرار نشد';
        }
        _loading = false;
      });
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Dk.canvas,
        appBar: AppBar(
          title: Text(
            widget.category.name,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Dk.text1,
            ),
          ),
          elevation: 0.5,
          backgroundColor: Colors.white,
          foregroundColor: Dk.text1,
        ),
        body: Column(
          children: <Widget>[
            // تنظیم ۲۳ | نوار بالای همهٔ حالتها ثابت است (لودینگ/خطا/خالی/
            // گرید) تا با نتیجهٔ خالیِ فیلتر، کاربر قفل نشود.
            if (widget.config.sortFilterEnabled && widget.localItems == null)
              SortFilterBar(
                sort: _sort,
                inStockOnly: _inStockOnly,
                primaryColor: widget.config.primaryColor,
                onChanged: (String sort, bool inStockOnly) {
                  setState(() {
                    _sort = sort;
                    _inStockOnly = inStockOnly;
                  });
                  _fetchProducts();
                },
              ),
            Expanded(
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(10),
                      child: SkeletonProductGrid(),
                    )
                  : _error != null
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(_error!,
                                  style: const TextStyle(color: Colors.red)),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: widget.config.primaryColor,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => _fetchProducts(),
                                child: const Text('تلاش مجدد'),
                              ),
                            ],
                          ),
                        )
                      : _items.isEmpty
                          ? const Center(
                              child: Text(
                                'محصولی در این دسته‌بندی یافت نشد.',
                                style: TextStyle(color: Dk.text3),
                              ),
                            )
                          : Column(
                              children: <Widget>[
                                Expanded(
                                  child: GridView.builder(
                                    controller: _scroll,
                                    padding: const EdgeInsets.all(10),
                                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 2,
                                      childAspectRatio: 0.62,
                                      mainAxisSpacing: 8,
                                      crossAxisSpacing: 8,
                                    ),
                                    itemCount: _items.length,
                                    itemBuilder: (BuildContext context, int index) {
                                      final WpItem item = _items[index];
                                      return ProductGridCard(
                                        item: item,
                                        primaryColor: widget.config.primaryColor,
                                        onTap: () => Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) => NativeDetailScreen(
                                              item: item,
                                              config: widget.config,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                // لودر اسکرول بی‌نهایت | زیر گرید، وسط صفحه
                                if (_pageError != null)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    child: Column(
                                      children: <Widget>[
                                        Text(_pageError!, style: const TextStyle(color: Dk.discount, fontSize: 12)),
                                        TextButton(
                                          onPressed: () {
                                            setState(() => _pageError = null);
                                            _loadMore();
                                          },
                                          child: const Text('تلاش مجدد صفحه بعدی'),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (_loadingMore)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 16),
                                    child: Center(
                                      child: SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
