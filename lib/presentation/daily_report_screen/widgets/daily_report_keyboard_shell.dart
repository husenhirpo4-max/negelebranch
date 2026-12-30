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
    final mediaQuery = MediaQuery.of(context);
    final keyboardInset = mediaQuery.viewInsets.bottom;
    final showBottomBar =
        bottomNavigationBar != null &&
        (!hideBottomBarWhenKeyboardOpen || keyboardInset == 0);

    return Scaffold(
      backgroundColor: backgroundColor,
      resizeToAvoidBottomInset: true,
      appBar: appBar,
      bottomNavigationBar: showBottomBar ? bottomNavigationBar : null,
      floatingActionButton: keyboardInset == 0 ? floatingActionButton : null,
      body: ColoredBox(
        color: backgroundColor,
        child: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final minHeight =
                  constraints.maxHeight > 0 ? constraints.maxHeight : 0.0;

              return SingleChildScrollView(
                controller: scrollController,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                physics: const ClampingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  keyboardInset + 32,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minHeight),
                  child: RepaintBoundary(
                    child: formBody,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
