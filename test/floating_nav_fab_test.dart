import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/core/ui/ds.dart';

void main() {
  testWidgets('زر الشاشة العائم يرتفع فوق شريط التنقّل داخل الهيكل',
      (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(bottom: 34 * 3);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34 * 3);
    addTearDown(tester.view.reset);

    // نفس بنية الهياكل: Scaffold بشريط عائم، وفيه شاشة بـ Scaffold وزرها.
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        extendBody: true,
        body: Scaffold(
          floatingActionButton: AboveFloatingNav(
            child: FloatingActionButton.extended(
              key: const Key('fab'),
              onPressed: () {},
              label: const Text('منتج جديد'),
            ),
          ),
          body: const SizedBox.expand(),
        ),
        bottomNavigationBar: FloatingNavBar(
          key: const Key('nav'),
          selectedIndex: 0,
          onSelected: (_) {},
          items: const [
            FloatingNavItem(
                icon: Icons.home, activeIcon: Icons.home, label: 'الرئيسية'),
            FloatingNavItem(
                icon: Icons.person, activeIcon: Icons.person, label: 'حسابي'),
          ],
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final fab = tester.getRect(find.byKey(const Key('fab')));
    final nav = tester.getRect(find.byKey(const Key('nav')));
    expect(fab.bottom, lessThanOrEqualTo(nav.top));
  });
}
