import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';
import 'package:url_launcher/url_launcher.dart';

class LJWebViewPage extends StatefulWidget {
  final String url;
  final String? title;
  final Color progressColor;
  final Color backgroundColor;
  final List<String>? jsMethods;
  final Function(String method, JavaScriptMessage message)? jsCallback;
  final bool onlyView;

  /// 需要隐藏的 H5 元素 CSS 选择器（如 H5 自带导航栏）。
  /// 页面加载后注入 JS，配合 MutationObserver 持续生效，覆盖 SPA 内部路由切换。
  final List<String>? hideCssSelectors;

  const LJWebViewPage({
    Key? key,
    required this.url,
    this.title,
    this.progressColor = Colors.blue,
    this.backgroundColor = Colors.white,
    this.jsMethods,
    this.jsCallback,
    this.onlyView = false,
    this.hideCssSelectors,
  }) : super(key: key);

  @override
  State<LJWebViewPage> createState() => _LJWebViewPageState();
}

class _LJWebViewPageState extends State<LJWebViewPage> {
  bool _isHTML = false;
  String _content = '';

  late WebViewController _webViewController;

  late ValueNotifier<String> _titleNotifier;
  final ValueNotifier<double> _progressNotifier = ValueNotifier(0.0);

  @override
  void initState() {
    super.initState();

    _titleNotifier = ValueNotifier(widget.title ?? '');

    // 纯 URL 才按网页加载，富文本先拼接 HTML 外壳
    _isHTML = !widget.url.startsWith('http');
    _content = _isHTML ? _wrapHtml(widget.url) : widget.url;

    _configWebView();

    if (_isHTML) {
      _webViewController.loadHtmlString(_content);
    } else {
      _webViewController.loadRequest(Uri.parse(_content));
    }
  }

  /// 拼接富文本 HTML 外壳
  String _wrapHtml(String bodyHTML) {
    String head =
        "<head><meta name=\"viewport\" content=\"width=device-width, initial-scale=1.0, user-scalable=no\"> <style>img{max-width: 100%; width:auto; height:auto!important;}</style></head>";

    return "<html>$head<body>$bodyHTML</body></html>";
  }

  void _configWebView() {
    late final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }

    _webViewController = WebViewController.fromPlatformCreationParams(params);
    _webViewController.setBackgroundColor(widget.backgroundColor);
    _webViewController.setJavaScriptMode(JavaScriptMode.unrestricted);
    _webViewController.enableZoom(false);
    _webViewController.setNavigationDelegate(
      NavigationDelegate(
        onProgress: (int progress) {
          _progressNotifier.value = progress * 0.01;
        },
        onUrlChange: (UrlChange change) {
          _refreshTitle();
          Future.delayed(const Duration(milliseconds: 500), _refreshTitle);
        },
        onPageFinished: (String url) async {
          await _refreshTitle();
          _injectPageScript();
          // SPA 首屏 document.title 由 JS 异步设置，延迟补拉一次
          Future.delayed(const Duration(milliseconds: 500), _refreshTitle);
        },
        onNavigationRequest: (NavigationRequest request) async {
          if (_isHTML) {
            return NavigationDecision.navigate;
          } else if (!(request.url.startsWith("http:") ||
              request.url.startsWith("https:"))) {
            await launchUrl(Uri.parse(request.url));
            return NavigationDecision.prevent;
          }
          // else if (request.url.contains('#')) {
          //   var oldUrl = await _webViewController.currentUrl();
          //   var oldList = oldUrl?.split('#') ?? [];
          //   var list = request.url.split('#');
          //   if (oldList.isNotEmpty &&
          //       list.isNotEmpty &&
          //       oldList.length == list.length &&
          //       oldList.first == list.first && oldList.last != list.last) {
          //     _webViewController.reload();
          //     return NavigationDecision.prevent;
          //   }
          // }
          return NavigationDecision.navigate;
        },
      ),
    );

    if (_webViewController.platform is AndroidWebViewController) {
      AndroidWebViewController.enableDebugging(true);
      (_webViewController.platform as AndroidWebViewController)
          .setMediaPlaybackRequiresUserGesture(false);
      (_webViewController.platform as AndroidWebViewController)
          .setTextZoom(100);
    }

    widget.jsMethods?.forEach((method) {
      _webViewController.addJavaScriptChannel(
        method,
        onMessageReceived: (JavaScriptMessage message) {
          widget.jsCallback?.call(method, message);
        },
      );
    });
  }

  /// 刷新标题：优先网页标题，拿不到再用传入标题兜底。
  /// 页面跳转瞬间读取会抛 PlatformException，静默忽略
  Future<void> _refreshTitle() async {
    String title;
    try {
      title = await _webViewController.getTitle() ?? '';
    } catch (_) {
      return;
    }
    final String next = title.isNotEmpty ? title : (widget.title ?? '');
    if (next.isNotEmpty && next != _titleNotifier.value) {
      _titleNotifier.value = next;
    }
  }

  /// 注入页面增强脚本：
  /// 1. window.open 重定向为当前页导航 —— WKWebView/Android WebView 对
  ///    window.open 新建窗口的处理不稳定，会静默丢弃导致点击无反应；
  ///    转为 location.href 后走 onNavigationRequest（http(s) 页内打开，
  ///    自定义 scheme 走 launchUrl 外部打开）
  /// 2. 按 hideCssSelectors 隐藏 H5 指定元素（如网页自带导航栏），
  ///    MutationObserver 保证 SPA 路由切换重新渲染后仍持续隐藏
  Future<void> _injectPageScript() async {
    final selectors = widget.hideCssSelectors ?? const <String>[];
    final list = selectors.map((s) => "'$s'").join(',');
    try {
      await _webViewController.runJavaScript('''
(function() {
  if (!window.__ljOpenPatched) {
    window.__ljOpenPatched = true;
    window.open = function(url) {
      if (url) { window.location.href = url; }
      return null;
    };
  }
  var sels = [$list];
  function hide() {
    sels.forEach(function(sel) {
      document.querySelectorAll(sel).forEach(function(el) {
        el.style.display = 'none';
      });
    });
  }
  hide();
  if (sels.length === 0 || window.__ljHideObserver) return;
  window.__ljHideObserver = new MutationObserver(hide);
  window.__ljHideObserver.observe(document.body, { childList: true, subtree: true });
})();
''');
    } catch (_) {}
  }

  /// 智能返回：网页能后退就后退，退到头退出页面
  Future<void> _goBackOrExit() async {
    try {
      if (await _webViewController.canGoBack()) {
        await _webViewController.goBack();
      } else {
        if (mounted) Navigator.of(context).maybePop();
      }
    } catch (_) {
      if (mounted) Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onlyView) {
      return WebViewWidget(controller: _webViewController);
    }

    return Scaffold(
      backgroundColor: widget.backgroundColor,
      appBar: AppBar(
        leading: _isHTML ? null : BackButton(onPressed: _goBackOrExit),
        title: _isHTML
            ? null
            : ValueListenableBuilder(
                valueListenable: _titleNotifier,
                builder: (BuildContext context, String title, Widget? child) {
                  return Text(title);
                }),
        bottom: _isHTML
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(3.0), // 设置PreferredSize的高度
                child: ValueListenableBuilder(
                    valueListenable: _progressNotifier,
                    builder:
                        (BuildContext context, double progress, Widget? child) {
                      if (progress >= 1) return const SizedBox();

                      return LinearProgressIndicator(
                        value: progress,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(widget.progressColor),
                      );
                    }),
              ),
      ),
      body: WebViewWidget(controller: _webViewController),
    );
  }
}
