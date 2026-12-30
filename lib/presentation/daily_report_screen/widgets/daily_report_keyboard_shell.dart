import 'package:flutter/material.dart';

class DailyReportKeyboardShell extends StatelessWidget {
  final PreferredSizeWidget appBar;
  final Widget formBody;
  final Widget? bottomNavigationBar;
  final Widget? floatingActionButton;
  final Color backgroundColor;
  final bool hideBottomBarWhenKeyboardOpen;
  final ScrollController? scrollController;

  const DailyReportKeyboardShell({
    super.key,
    required this.appBar,
    required this.formBody,
    this.bottomNavigationBar,
    this.floatingActionButton,
    this.backgroundColor = const Color(0xFFF4F6FA),
    this.hideBottomBarWhenKeyboardOpen = true,
    this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final isKeyboardOpen = viewInsetsBottom > 0;
    final showBottomBar =
        bottomNavigationBar != null &&
        (!hideBottomBarWhenKeyboardOpen || !isKeyboardOpen);

    return Scaffold(
      backgroundColor: backgroundColor,
      // Prevent iOS Safari Web from collapsing the WebGL/CanvasKit surface to 0
      // and painting a solid white block over Deposit & Finance inputs.
      resizeToAvoidBottomInset: false,
      appBar: appBar,
      bottomNavigationBar: showBottomBar ? bottomNavigationBar : null,
      floatingActionButton: !isKeyboardOpen ? floatingActionButton : null,
      body: ColoredBox(
        color: backgroundColor,
        child: SafeArea(
          bottom: false,
          child: CustomScrollView(
            controller: scrollController,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const ClampingScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  isKeyboardOpen ? 280 : 48,
                ),
                sliver: SliverToBoxAdapter(
                  child: formBody,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
