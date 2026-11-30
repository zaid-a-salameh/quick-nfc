import 'dart:async';

import 'package:flutter/material.dart';

import '../../../domain/models/toast_message.dart';
import '../icons/app_svg_icons.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';

class ToastBannerOverlay extends StatefulWidget {
  const ToastBannerOverlay({
    super.key,
    required this.toast,
  });

  final ToastMessage? toast;

  @override
  State<ToastBannerOverlay> createState() => _ToastBannerOverlayState();
}

class _ToastBannerOverlayState extends State<ToastBannerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;
  late final Animation<Offset> _slideAnimation;

  ToastMessage? _displayedToast;
  ToastMessage? _pendingToast;
  bool _isRetractingForSwap = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _controller.addStatusListener(_handleAnimationStatus);

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
      reverseCurve: Curves.linear,
    );
    _scaleAnimation = Tween<double>(begin: 0.94, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.linear,
      ),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -0.55),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.linear,
      ),
    );

    _displayedToast = widget.toast;
    if (_displayedToast != null) {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleAnimationStatus);
    _controller.dispose();
    super.dispose();
  }

  Duration _enterDuration(BuildContext context) => AppMotion.duration(
        context,
        const Duration(milliseconds: 220),
      );

  Duration _exitDuration(BuildContext context) => AppMotion.duration(
        context,
        const Duration(milliseconds: 180),
      );

  Duration _swapRetractDuration(BuildContext context) => AppMotion.duration(
        context,
        const Duration(milliseconds: 110),
      );

  @override
  void didUpdateWidget(covariant ToastBannerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.toast;
    final reduced = AppMotion.isReduced(context);

    if (next == null) {
      _pendingToast = null;
      _isRetractingForSwap = false;
      if (_displayedToast == null) {
        return;
      }
      if (reduced || _controller.status == AnimationStatus.dismissed) {
        _controller.value = 0.0;
        _displayedToast = null;
      } else {
        unawaited(
          _controller.animateBack(
            0.0,
            duration: _exitDuration(context),
            curve: Curves.easeInCubic,
          ),
        );
      }
      return;
    }

    if (_displayedToast == null) {
      _displayedToast = next;
      _pendingToast = null;
      _isRetractingForSwap = false;
      if (reduced) {
        _controller.value = 1.0;
      } else {
        _controller.duration = _enterDuration(context);
        unawaited(_controller.forward(from: 0.0));
      }
      return;
    }

    if (next.id == _displayedToast!.id) {
      return;
    }

    _pendingToast = next;
    if (reduced) {
      _displayedToast = _pendingToast;
      _pendingToast = null;
      _isRetractingForSwap = false;
      _controller.value = 1.0;
      return;
    }

    if (_isRetractingForSwap) {
      return;
    }

    if (_controller.status == AnimationStatus.dismissed) {
      _displayedToast = _pendingToast;
      _pendingToast = null;
      _isRetractingForSwap = false;
      _controller.duration = _enterDuration(context);
      unawaited(_controller.forward(from: 0.0));
      return;
    }

    _isRetractingForSwap = true;
    unawaited(
      _controller.animateBack(
        0.0,
        duration: _swapRetractDuration(context),
        curve: Curves.easeInCubic,
      ),
    );
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.dismissed || !mounted) {
      return;
    }
    if (_pendingToast != null) {
      setState(() {
        _displayedToast = _pendingToast;
        _pendingToast = null;
        _isRetractingForSwap = false;
      });
      _controller.duration = _enterDuration(context);
      unawaited(_controller.forward(from: 0.0));
    } else if (_displayedToast != null) {
      setState(() {
        _displayedToast = null;
        _isRetractingForSwap = false;
      });
    }
  }

  Color _accentColor(ToastType type) {
    switch (type) {
      case ToastType.success:
        return AppColors.success;
      case ToastType.warn:
        return AppColors.amberWifiLight;
      case ToastType.error:
      case ToastType.trash:
        return AppColors.dangerLight;
      case ToastType.copy:
      case ToastType.paste:
      case ToastType.info:
        return AppColors.primaryLight;
    }
  }

  Widget _buildIcon(ToastType type, Color accent) {
    switch (type) {
      case ToastType.success:
        return AppSvgIcons.checkmark(size: 16, color: accent);
      case ToastType.warn:
        return AppSvgIcons.warningTriangle(size: 16, color: accent);
      case ToastType.error:
        return AppSvgIcons.closeX(size: 16, color: accent);
      case ToastType.trash:
        return AppSvgIcons.trash(size: 16, color: accent);
      case ToastType.copy:
        return AppSvgIcons.copyIcon(size: 15, color: accent);
      case ToastType.paste:
        return AppSvgIcons.clipboardPaste(size: 15, color: accent);
      case ToastType.info:
        return AppSvgIcons.infoCircle(size: 16, color: accent);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top + 12;
    final item = _displayedToast;

    return Positioned(
      top: topPadding,
      left: 18,
      right: 18,
      child: IgnorePointer(
        child: Center(
          child: item == null
              ? const SizedBox.shrink()
              : FadeTransition(
                  opacity: _fadeAnimation,
                  child: SlideTransition(
                    position: _slideAnimation,
                    child: ScaleTransition(
                      scale: _scaleAnimation,
                      child: _buildBanner(context, item),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildBanner(BuildContext context, ToastMessage item) {
    final accent = _accentColor(item.type);
    return Material(
      key: ValueKey<int>(item.id),
      color: Colors.transparent,
      type: MaterialType.transparency,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 400),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: AppColors.toastBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: accent.withValues(alpha: 0.38),
            width: 1,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: AppColors.isLight
                  ? const Color(0x22000000)
                  : const Color(0x75000000),
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _buildIcon(item.type, accent),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                item.message,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                  decoration: TextDecoration.none,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
