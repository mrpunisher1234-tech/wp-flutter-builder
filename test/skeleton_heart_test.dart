import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wp_flutter_app/skeleton.dart';

void main() {
  for (final TextDirection direction in TextDirection.values) {
    testWidgets('32x32 heart stays inside the product image in $direction', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: direction,
          child: const Center(
            child: SizedBox(
              width: 200,
              height: 320,
              child: SkeletonProductCard(),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));

      final Finder heart = find.byKey(SkeletonProductCard.favoriteHeartKey);
      final Finder image = find.byKey(SkeletonProductCard.imagePlaceholderKey);
      final Rect heartRect = tester.getRect(heart);
      final Rect imageRect = tester.getRect(image);
      final Rect cardRect = tester.getRect(find.byType(SkeletonProductCard));

      expect(heartRect.size, const Size(32, 32));
      expect(heartRect.top, imageRect.top + 4);
      expect(heartRect.bottom, lessThan(imageRect.bottom));
      expect(heartRect.left, greaterThan(imageRect.left));
      expect(heartRect.right, lessThan(imageRect.right));
      if (direction == TextDirection.rtl) {
        expect(heartRect.left, imageRect.left + 4);
      } else {
        expect(heartRect.right, imageRect.right - 4);
      }
      expect(imageRect.left, cardRect.left + 10);
      expect(imageRect.right, cardRect.right - 10);
      expect(imageRect.top, cardRect.top + 10);
    });
  }

  testWidgets('heart does not overflow a small image placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.rtl,
        child: Center(
          child: SizedBox(width: 56, height: 120, child: SkeletonProductCard()),
        ),
      ),
    );

    expect(find.byKey(SkeletonProductCard.imagePlaceholderKey), findsOneWidget);
    expect(find.byKey(SkeletonProductCard.favoriteHeartKey), findsNothing);
  });
}
