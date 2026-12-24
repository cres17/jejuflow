import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/constants/colors.dart';
import '../../core/utils/flow_planner.dart';

/// 겹쳐 놓은 추천 카드. 오른쪽으로 넘기면 일정에 넣고, 왼쪽으로 넘기면 건너뛴다.
class SwipeCards extends StatefulWidget {
  const SwipeCards({
    super.key,
    required this.cards,
    required this.addLabel,
    required this.skipLabel,
    required this.onOpen,
    required this.onAdd,
    required this.onSkip,
    required this.builder,
  });

  /// 맨 앞이 맨 위에 놓인다.
  final List<RankedSpot> cards;
  final String addLabel;
  final String skipLabel;
  final ValueChanged<RankedSpot> onOpen;

  /// 넣을지 묻고, 넣기로 하면 저장하는 일을 돌려준다. 그만두면 null이다.
  final Future<Future<void> Function()?> Function(RankedSpot card) onAdd;
  final ValueChanged<RankedSpot> onSkip;
  final Widget Function(RankedSpot card) builder;

  @override
  State<SwipeCards> createState() => SwipeCardsState();
}

class SwipeCardsState extends State<SwipeCards>
    with SingleTickerProviderStateMixin {
  /// 이만큼 끌거나 이 빠르기로 튕기면 넘긴 것으로 본다.
  static const _farEnough = 90.0;
  static const _fastEnough = 700.0;
  static const _step = 8.0;

  late final AnimationController _settle;

  double _dx = 0;
  double _from = 0;
  double _to = 0;
  bool _busy = false;

  /// 넘겼지만 목록에서 아직 빠지지 않은 카드
  String? _gone;

  List<RankedSpot> get _shown => [
        for (final card in widget.cards)
          if (card.spot.id != _gone) card,
      ];

  @override
  void initState() {
    super.initState();
    _settle = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 230),
    )..addListener(() => setState(() => _dx = _from +
        (_to - _from) * Curves.easeOutCubic.transform(_settle.value)));
  }

  @override
  void didUpdateWidget(SwipeCards oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 목록에서 빠졌으면 나중에 다시 추천받을 때 보여야 한다
    if (!widget.cards.any((card) => card.spot.id == _gone)) _gone = null;
  }

  @override
  void dispose() {
    _settle.dispose();
    super.dispose();
  }

  Future<void> _slideTo(double target) async {
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _dx = target);
      return;
    }
    _from = _dx;
    _to = target;
    await _settle.forward(from: 0).orCancel.catchError((_) {});
  }

  /// 맨 위 카드를 화면 밖으로 넘긴다.
  Future<void> _leave(RankedSpot card, double direction) async {
    await _slideTo(direction * MediaQuery.sizeOf(context).width * 1.15);
    if (!mounted) return;
    setState(() {
      _gone = card.spot.id;
      _dx = 0;
    });
  }

  Future<void> skip() async {
    final card = _shown.firstOrNull;
    if (card == null || _busy) return;
    _busy = true;
    try {
      await _leave(card, -1);
      if (mounted) widget.onSkip(card);
    } finally {
      _busy = false;
    }
  }

  Future<void> add() async {
    final card = _shown.firstOrNull;
    if (card == null || _busy) return;
    _busy = true;
    try {
      unawaited(_slideTo(0));
      final save = await widget.onAdd(card);
      if (save == null) return;
      // 묻는 사이에 추천이 바뀌어 카드가 사라졌어도 넣기로 한 곳은 저장한다
      if (mounted) await _leave(card, 1);
      await save();
    } catch (_) {
      // 저장하지 못한 카드는 다시 보여 준다
      if (mounted) setState(() => _gone = null);
      rethrow;
    } finally {
      _busy = false;
    }
  }

  void _release(DragEndDetails details) {
    final speed = details.velocity.pixelsPerSecond.dx;
    if (_dx > _farEnough || (speed > _fastEnough && _dx > 0)) {
      add();
    } else if (_dx < -_farEnough || (speed < -_fastEnough && _dx < 0)) {
      skip();
    } else {
      _slideTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var depth = shown.length - 1; depth >= 0; depth--)
          AnimatedPositioned(
            key: ValueKey(shown[depth].spot.id),
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            top: depth * _step,
            bottom: (2 - depth) * _step,
            left: depth * _step,
            right: depth * _step,
            child: depth == 0
                ? _topCard(shown[depth])
                : ExcludeSemantics(
                    child: Opacity(
                      opacity: depth == 1 ? 1 : 0.6,
                      child: widget.builder(shown[depth]),
                    ),
                  ),
          ),
      ],
    );
  }

  Widget _topCard(RankedSpot card) {
    final pull = (_dx.abs() / _farEnough).clamp(0.0, 1.0);
    return GestureDetector(
      onTap: () => widget.onOpen(card),
      onHorizontalDragUpdate: (details) {
        if (_busy) return;
        _settle.stop();
        setState(() => _dx += details.delta.dx);
      },
      onHorizontalDragEnd: (details) {
        if (!_busy) _release(details);
      },
      onHorizontalDragCancel: () {
        if (!_busy && _dx != 0) _slideTo(0);
      },
      child: Transform.translate(
        offset: Offset(_dx, _dx.abs() * 0.05),
        child: Transform.rotate(
          angle: _dx * 0.0004,
          child: Stack(
            fit: StackFit.expand,
            children: [
              widget.builder(card),
              if (_dx != 0)
                Positioned(
                  top: 24,
                  left: _dx > 0 ? 24 : null,
                  right: _dx < 0 ? 24 : null,
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: pull,
                      child: _Stamp(
                        label: _dx > 0 ? widget.addLabel : widget.skipLabel,
                        color:
                            _dx > 0 ? AppColors.accent : AppColors.text2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 끄는 동안 무엇을 하게 되는지 알려 준다.
class _Stamp extends StatelessWidget {
  const _Stamp({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      );
}
