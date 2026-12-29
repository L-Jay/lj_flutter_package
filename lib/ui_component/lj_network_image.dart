import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lj_flutter_package/lj_flutter_package.dart';

class LJNetworkImage extends StatelessWidget {
  final double? width;
  final double? height;
  final double radius;
  final double borderWidth;
  final Color? borderColor;
  final Color? color;

  final String? url;
  final Widget? placeholderWidget;
  final Widget? errorWidget;

  final BoxFit fit;
  final Curve? fadeInCurve;
  final Curve? fadeOutCurve;
  final bool enableAnimation;

  const LJNetworkImage({
    Key? key,
    this.width,
    this.height,
    this.radius = 0,
    this.borderWidth = 0,
    this.borderColor,
    this.color,
    required this.url,
    this.placeholderWidget,
    this.errorWidget,
    this.fit = BoxFit.contain,
    this.fadeInCurve,
    this.fadeOutCurve,
    this.enableAnimation = true,
  }) : super(key: key);

  static Widget defaultPlaceholderWidget = Container();
  static Widget defaultErrorWidget = Container();

  static const Curve defaultFadeInCurve = Curves.easeIn;
  static const Curve defaultFadeOutCurve = Curves.easeOut;
  static const Duration defaultFadeInDuration = Duration(milliseconds: 500);
  static const Duration defaultFadeOutDuration = Duration(milliseconds: 500);

  @override
  Widget build(BuildContext context) {
    Widget widget = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url?.isNotEmpty == true
          ? CachedNetworkImage(
              imageUrl: url!,
              fit: fit,
              width: borderWidth > 0 ? null : width,
              height: borderWidth > 0 ? null : height,
              fadeInCurve: fadeInCurve ?? defaultFadeInCurve,
              fadeOutCurve: fadeOutCurve ?? defaultFadeOutCurve,
              fadeInDuration: enableAnimation
                  ? defaultFadeInDuration
                  : Duration.zero,
              fadeOutDuration: enableAnimation
                  ? defaultFadeOutDuration
                  : Duration.zero,
              placeholder: (context, url) {
                return placeholderWidget ?? defaultPlaceholderWidget;
              },
              errorWidget: (context, url, dynamic error) {
                return errorWidget ?? defaultErrorWidget;
              },
            )
          : SizedBox(
              width: width,
              height: height,
              child: placeholderWidget ?? defaultPlaceholderWidget,
            ),
    );

    widget = quickContainer(
      width: width,
      height: height,
      borderWidth: borderWidth,
      borderColor: borderColor,
      color: color,
      child: widget,
      alignment: null,
      circular: radius,
    );

    return widget;
  }
}
