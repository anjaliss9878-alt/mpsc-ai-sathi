import 'package:flutter/material.dart';
import 'package:mpsc_combine_ai/theme/app_colors.dart';

/// Tab bar for dark navy [AppBar] headers: every label sits in its own white
/// box with bold navy text, so it stays readable whether selected or not.
/// The selected box is pure white with a gold border; the others are light
/// grey-white.
class HeaderTabBar extends StatelessWidget implements PreferredSizeWidget {
  const HeaderTabBar({super.key, required this.labels, this.controller});

  static const textColor = Color(0xFF0B1E3D);
  static const _unselectedFill = Color(0xFFF1F5F9);
  static const _tabHeight = 44.0;

  /// One label widget per tab (usually a [Text] or `CourseText`).
  final List<Widget> labels;
  final TabController? controller;

  @override
  Size get preferredSize => const Size.fromHeight(_tabHeight + 14);

  @override
  Widget build(BuildContext context) {
    final tabController = controller ?? DefaultTabController.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: AnimatedBuilder(
        animation: tabController.animation ?? tabController,
        builder: (context, _) {
          final selected =
              (tabController.animation?.value ?? tabController.index.toDouble())
                  .round();
          return TabBar(
            controller: tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            labelColor: textColor,
            unselectedLabelColor: textColor,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
            indicatorColor: Colors.transparent,
            indicator: const BoxDecoration(),
            dividerColor: Colors.transparent,
            overlayColor: WidgetStateProperty.all(Colors.transparent),
            tabs: [
              for (var i = 0; i < labels.length; i++)
                Tab(
                  height: _tabHeight,
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: i == selected ? Colors.white : _unselectedFill,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: i == selected ? AppColors.gold : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: labels[i],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
