import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

/// A reversible two-page transition. Chrome lives outside this widget.
class WorkspaceTransition extends StatefulWidget {
  const WorkspaceTransition({
    super.key,
    required this.page,
    required this.direction,
    required this.reducedMotion,
    required this.child,
    this.fadeOnly = false,
    this.avoidOpacityLayer = false,
  });

  final Object page;
  final double direction;
  final bool reducedMotion;
  final Widget child;
  final bool fadeOnly;

  /// When true (e.g. Liquid Glass enabled), avoids wrapping pages in an
  /// [Opacity] layer so nested [BackdropFilter] surfaces keep live backdrop
  /// sampling across every transition frame with zero saveLayer flash.
  final bool avoidOpacityLayer;

  @override
  State<WorkspaceTransition> createState() => _WorkspaceTransitionState();
}

class _WorkspaceTransitionState extends State<WorkspaceTransition>
    with SingleTickerProviderStateMixin {
  static const Duration _slideDuration = Duration(milliseconds: 220);
  static const Duration _fadeDuration = Duration(milliseconds: 260);

  late final AnimationController _progress = AnimationController(
    vsync: this,
    duration: widget.avoidOpacityLayer ? _slideDuration : _fadeDuration,
    value: 1,
  )..addStatusListener(_finish);
  late Object _inKey = widget.page;
  late Widget _incoming = widget.child;
  Object? _outKey;
  Widget? _outgoing;
  double _direction = 1;
  double _strength = 1;
  double _slideStart = 0;

  void _finish(AnimationStatus status) {
    if (status == AnimationStatus.completed && _outgoing != null) {
      setState(() {
        _outKey = null;
        _outgoing = null;
        _slideStart = 0;
      });
    }
  }

  @override
  void didUpdateWidget(covariant WorkspaceTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextDuration =
        widget.avoidOpacityLayer ? _slideDuration : _fadeDuration;
    if (_progress.duration != nextDuration) {
      _progress.duration = nextDuration;
    }
    if (widget.reducedMotion || (widget.avoidOpacityLayer && widget.fadeOnly)) {
      _outKey = null;
      _outgoing = null;
      _inKey = widget.page;
      _incoming = widget.child;
      _slideStart = 0;
      _progress.value = 1;
      return;
    }
    if (_inKey == widget.page) {
      _incoming = widget.child;
      return;
    }

    final current = _progress.value;
    if (widget.avoidOpacityLayer) {
      if (_outKey == widget.page) {
        final slide = _currentSlide(current);
        _outKey = _inKey;
        _outgoing = _incoming;
        _direction = -_direction;
        _inKey = widget.page;
        _incoming = widget.child;
        _strength = 1;
        _slideStart = 1.0 - slide;
        _progress.duration = Duration(
          milliseconds: (_slideDuration.inMilliseconds * slide)
              .round()
              .clamp(60, _slideDuration.inMilliseconds),
        );
        _progress.forward(from: 0);
        return;
      }
      _outKey = _inKey;
      _outgoing = _incoming;
      _strength = 1;
      _slideStart = 0;
      _direction = widget.direction;
      _inKey = widget.page;
      _incoming = widget.child;
      _progress.duration = _slideDuration;
      _progress.forward(from: 0);
      return;
    }

    if (_outKey == widget.page && _strength == 1) {
      // Swapping the entries and complementing progress keeps both layers
      // at the same position and opacity when the user reverses direction.
      _outKey = _inKey;
      _outgoing = _incoming;
      _direction = -_direction;
      _inKey = widget.page;
      _incoming = widget.child;
      _progress.forward(from: 1 - current);
      return;
    }

    final incomingAlpha = _incomingAlpha(current);
    final outgoingAlpha = _outgoingAlpha(current);
    if (_outgoing == null || incomingAlpha >= outgoingAlpha) {
      _outKey = _inKey;
      _outgoing = _incoming;
      _strength = incomingAlpha;
    } else {
      _strength = outgoingAlpha;
    }
    _direction = widget.direction;
    _inKey = widget.page;
    _incoming = widget.child;
    _progress.forward(from: 0);
  }

  double _currentSlide(double t) =>
      lerpDouble(_slideStart, 1.0, Curves.easeOutCubic.transform(t))!
          .clamp(0.0, 1.0);

  double _incomingAlpha(double t) => Curves.easeInOut.transform(t);
  double _outgoingAlpha(double t) => _strength * _incomingAlpha(1 - t);

  @override
  Widget build(BuildContext context) {
    if (widget.avoidOpacityLayer) {
      return ClipRect(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width =
                constraints.maxWidth.isFinite ? constraints.maxWidth : 0.0;
            return AnimatedBuilder(
              animation: _progress,
              builder: (context, _) {
                final slide = _currentSlide(_progress.value);
                final outgoingX = -_direction * slide * width;
                final incomingX = _direction * (1.0 - slide) * width;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_outgoing case final outgoing?)
                      _slideLayer(_outKey!, outgoing, outgoingX, false),
                    _slideLayer(_inKey, _incoming, incomingX, true),
                  ],
                );
              },
            );
          },
        ),
      );
    }

    return ClipRect(
      child: AnimatedBuilder(
        animation: _progress,
        builder: (context, _) {
          final t = _progress.value;
          final a = _incomingAlpha(t);
          return Stack(
            fit: StackFit.expand,
            children: [
              if (_outgoing case final outgoing?)
                _layer(_outKey!, outgoing, _outgoingAlpha(t),
                    -_direction * a * 22, false),
              _layer(_inKey, _incoming, a, _direction * lerpDouble(22, 0, a)!,
                  true),
            ],
          );
        },
      ),
    );
  }

  Widget _slideLayer(Object key, Widget child, double x, bool active) =>
      KeyedSubtree(
        key: ValueKey(key),
        child: ExcludeFocus(
          excluding: !active,
          child: ExcludeSemantics(
            excluding: !active,
            child: IgnorePointer(
              ignoring: !active,
              child: Transform.translate(
                offset: Offset(x, 0),
                child: child,
              ),
            ),
          ),
        ),
      );

  Widget _layer(
          Object key, Widget child, double opacity, double x, bool active) =>
      KeyedSubtree(
        key: ValueKey(key),
        child: ExcludeFocus(
          excluding: !active,
          child: ExcludeSemantics(
            excluding: !active,
            child: IgnorePointer(
              ignoring: !active,
              child: Transform.translate(
                offset: Offset(widget.fadeOnly ? 0 : x, 0),
                child: Opacity(opacity: opacity, child: child),
              ),
            ),
          ),
        ),
      );

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }
}
