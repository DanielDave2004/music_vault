import 'package:flutter/material.dart';

final messengerKey = GlobalKey<ScaffoldMessengerState>();
final pageMessages = PageMessages();

class PageMessages extends NavigatorObserver {
  int _page = 0;
  int get page => _page;

  void _clear() {
    final messenger = messengerKey.currentState;
    messenger?.clearSnackBars();
    messenger?.removeCurrentSnackBar();
  }

  void changePage() {
    _page++;
    _clear();
  }

  void show(
    String text, {
    int? fromPage,
    SnackBarAction? action,
    Duration duration = const Duration(seconds: 4),
  }) {
    // Ignore late completions from a page the listener has left.
    if (fromPage != null && fromPage != _page) return;
    _clear();
    messengerKey.currentState?.showSnackBar(
      SnackBar(
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: action == null ? 19 : 6,
        ),
        duration: duration,
        content: Text(text),
        action: action,
      ),
    );
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute && previousRoute != null) changePage();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) changePage();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute is PageRoute || oldRoute is PageRoute) changePage();
  }
}
