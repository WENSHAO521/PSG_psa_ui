import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/context.dart';
import 'package:prism_ui/metrics.dart';
import 'package:prism_ui/scroll_behavior.dart';
import 'package:prism_ui/shape.dart';

import 'inherited.dart';
import 'sheet_navigator.dart';
import 'package:prism_ui/surface.dart';

class SheetDragHandle extends StatelessWidget {
  const SheetDragHandle({super.key});

  static const height = _topPadding + _thickness;

  static const _topPadding = 6.0;
  static const _thickness = 4.0;
  static const _width = 28.0;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: _topPadding),
      child: Container(
        alignment: Alignment.center,
        height: _thickness,
        width: _width,
        decoration: ShapeDecoration(
          color: context.colorScheme.onSurfaceVariant,
          shape: AppShape.all(_thickness / 2),
        ),
      ),
    );
  }
}

/// A drag handle, or its space, over [appBar], together exactly
/// [sheetAppBarHeight] tall.
class SheetToolBar extends StatelessWidget {
  const SheetToolBar({super.key, required this.appBar, this.dragHandle = true});

  static const _trailing =
      sheetAppBarHeight - SheetDragHandle.height - sheetToolbarHeight;

  final Widget appBar;
  final bool dragHandle;

  @override
  Widget build(BuildContext context) {
    final bar = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // A paged sheet holds its handle still over the pages it moves.
        dragHandle && !isSheetPage(context)
            ? const SheetDragHandle()
            : const SizedBox(height: SheetDragHandle.height),
        appBar,
        const SizedBox(height: _trailing),
      ],
    );
    return dragHandle
        ? GestureDetector(behavior: HitTestBehavior.opaque, child: bar)
        : bar;
  }
}

/// Tells a [FloatingHeader] in [child] how far the page under it has scrolled,
/// from 0 at the top to 1 once content is well under the bar.
class BarScrollScope extends StatefulWidget {
  const BarScrollScope({super.key, required this.child});

  final Widget child;

  static ValueListenable<double>? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_BarScroll>()?.under;

  @override
  State<BarScrollScope> createState() => _BarScrollScopeState();
}

class _BarScrollScopeState extends State<BarScrollScope> {
  static const _reach = 24.0;

  final _under = ValueNotifier(0.0);

  /// The scrollable with the tallest viewport heard from, which is the page's.
  BuildContext? _page;
  var _pageExtent = 0.0;

  @override
  void dispose() {
    _under.dispose();
    super.dispose();
  }

  bool _handle(Notification notification) {
    final (metrics, source) = switch (notification) {
      ScrollNotification(:final metrics, :final context) => (metrics, context),
      ScrollMetricsNotification(:final metrics, :final context) => (
        metrics,
        context,
      ),
      _ => (null, null),
    };
    if (metrics == null ||
        metrics.axis != Axis.vertical ||
        !metrics.hasViewportDimension ||
        !metrics.hasContentDimensions ||
        !metrics.hasPixels) {
      return false;
    }
    final extent = metrics.viewportDimension;
    if (source == _page || _page?.mounted != true || extent >= _pageExtent) {
      _page = source;
      _pageExtent = extent;
    }
    // A strip or a short list inside the page is not what scrolls under it.
    if (extent > _pageExtent / 3) {
      final above = metrics.axisDirection == AxisDirection.up
          ? metrics.extentAfter
          : metrics.extentBefore;
      _under.value = clampDouble(above / _reach, 0, 1);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => _BarScroll(
    under: _under,
    child: NotificationListener<Notification>(
      onNotification: _handle,
      child: widget.child,
    ),
  );
}

class _BarScroll extends InheritedWidget {
  const _BarScroll({required this.under, required super.child});

  final ValueListenable<double> under;

  @override
  bool updateShouldNotify(_BarScroll oldWidget) => false;
}

/// Fades the surface behind [child] toward its foot so content reads through,
/// easing out over [overhang] past the foot so the fade shows no edge. Once
/// content scrolls under, the surface holds to past the title's foot, so
/// nothing shows through the title.
class FloatingHeader extends StatelessWidget {
  const FloatingHeader({
    super.key,
    required this.backgroundColor,
    this.fadeStart = 0.5,
    this.overhang = 0,
    required this.child,
  });

  final Color backgroundColor;

  /// Where the fade starts with nothing under the bar.
  final double fadeStart;
  final double overhang;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          bottom: -overhang,
          child: IgnorePointer(
            child: CustomPaint(
              painter: HeaderScrimPainter(
                color: backgroundColor,
                fadeStart: fadeStart,
                overhang: overhang,
                under: BarScrollScope.maybeOf(context),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Painted from [under], which may change while the page lays out.
class HeaderScrimPainter extends CustomPainter {
  HeaderScrimPainter({
    required this.color,
    required this.fadeStart,
    required this.overhang,
    required this.under,
  }) : super(repaint: under);

  static const _alpha = 0.9;
  static const _alphaUnder = 0.96;

  /// The share of the fading part that holds once content is under it.
  static const _holdUnder = 0.72;
  static const _fadeSteps = 8;

  final Color color;
  final double fadeStart;
  final double overhang;
  final ValueListenable<double>? under;

  /// The fade over a bar [height] tall, its overhang included.
  Gradient gradientOf(double height) {
    final t = under?.value ?? 0;
    final alpha = lerpDouble(_alpha, _alphaUnder, t)!;
    final hold = fadeStart + (1 - fadeStart) * _holdUnder * t;
    final start = (height - overhang) * hold / height;
    final stops = <double>[0];
    final colors = <Color>[color.withValues(alpha: alpha)];
    for (var i = 0; i <= _fadeSteps; i++) {
      final step = i / _fadeSteps;
      stops.add(start + (1 - start) * step);
      colors.add(
        color.withValues(alpha: alpha * (1 - Curves.easeInOut.transform(step))),
      );
    }
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: stops,
      colors: colors,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()..shader = gradientOf(size.height).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(HeaderScrimPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.fadeStart != fadeStart ||
      oldDelegate.overhang != overhang ||
      oldDelegate.under != under;
}

/// Floats [header] over [body], fading it out so content reads through it
/// as it scrolls past; [footer] sits on its own surface.
class FloatingHeaderBody extends StatelessWidget {
  const FloatingHeaderBody({
    super.key,
    required this.backgroundColor,
    required this.header,
    required this.body,
    this.footer,
  });

  final Color backgroundColor;
  final Widget header;
  final Widget body;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        RepaintBoundary(
          child: ScrollConfiguration(
            behavior: const ShowBarScrollBehavior(),
            child: body,
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: RepaintBoundary(
            child: FloatingHeader(
              backgroundColor: backgroundColor,
              child: header,
            ),
          ),
        ),
        if (footer != null)
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: RepaintBoundary(
              child: SheetOverhangLift(
                child: RepaintBoundary(
                  child: Surface.transparent(child: footer!),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Holds its child clear of the part of the sheet that hangs below the screen
/// while the sheet is dragged below its shortest detent.
class SheetOverhangLift extends SingleChildRenderObjectWidget {
  const SheetOverhangLift({super.key, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderSheetOverhangLift(overhang: SheetOverhangScope.of(context));
  }

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderSheetOverhangLift).overhang = SheetOverhangScope.of(
      context,
    );
  }
}

class _RenderSheetOverhangLift extends RenderTransform {
  _RenderSheetOverhangLift({required ValueListenable<double>? overhang})
    : _overhang = overhang,
      super(transform: Matrix4.identity(), transformHitTests: true) {
    _overhang?.addListener(_syncTransform);
  }

  ValueListenable<double>? _overhang;

  set overhang(ValueListenable<double>? value) {
    if (_overhang == value) {
      return;
    }
    _overhang?.removeListener(_syncTransform);
    _overhang = value;
    _overhang?.addListener(_syncTransform);
    _syncTransform();
  }

  @override
  void performLayout() {
    super.performLayout();
    _syncTransform();
  }

  @override
  void dispose() {
    _overhang?.removeListener(_syncTransform);
    super.dispose();
  }

  void _syncTransform() {
    transform = Matrix4.translationValues(0, -(_overhang?.value ?? 0), 0);
  }
}
