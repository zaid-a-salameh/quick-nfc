import 'package:flutter/material.dart';

import '../../../../data/services/input_content_classifier.dart';
import '../../../../domain/models/link_mode_state.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../core/icons/app_svg_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/lang_roll_text.dart';
import '../../../core/widgets/pressable_scale.dart';
import '../../../core/widgets/sliding_segmented_control.dart';
import '../view_models/home_view_model.dart';

class ResultCard extends StatelessWidget {
  const ResultCard({
    super.key,
    required this.viewModel,
    required this.onWriteNfc,
    required this.onOpenQr,
  });

  final HomeViewModel viewModel;
  final VoidCallback onWriteNfc;
  final VoidCallback onOpenQr;

  TextDirection _resolvePreviewDirection(
    String value,
    bool isTextPayload,
  ) {
    if (!isTextPayload) {
      return TextDirection.ltr;
    }
    return RegExp(r'[\u0600-\u06FF]').hasMatch(value)
        ? TextDirection.rtl
        : TextDirection.ltr;
  }

  @override
  Widget build(BuildContext context) {
    final res = viewModel.currentResult;
    final activeUrl = res.activeUrl;
    if (!res.isResultActive || activeUrl == null || activeUrl.isEmpty) {
      return const SizedBox.shrink();
    }

    final l10n = AppLocalizations.of(context)!;
    final isLocationSelected =
        res.canSwitchLinkType && res.activeType == LinkOutputType.location;
    final isPlainText = res.contentKind == InputContentKind.plainText;
    final isMixedText = res.contentKind == InputContentKind.mixedText;
    final isReviewLink = !isPlainText &&
        !isMixedText &&
        !isLocationSelected &&
        (res.contentKind == InputContentKind.mapsPlace || res.isDirectReviewUrl);
    final headerColor = isPlainText
        ? AppColors.successLight
        : (isMixedText
            ? AppColors.amberWifiLight
            : (isLocationSelected
                ? AppColors.skyLocationLight
                : AppColors.primaryLight));
    final Widget headerIcon = isPlainText
        ? Icon(
            Icons.notes_rounded,
            key: const Key('result_header_icon_plain_text'),
            size: 17,
            color: headerColor,
          )
        : (isMixedText
            ? Icon(
                Icons.article_outlined,
                key: const Key('result_header_icon_mixed_text'),
                size: 17,
                color: headerColor,
              )
            : (isLocationSelected
                ? KeyedSubtree(
                    key: const Key('result_header_icon_location'),
                    child: AppSvgIcons.placePin(size: 17, color: headerColor),
                  )
                : (isReviewLink
                    ? Icon(
                        Icons.star_rounded,
                        key: const Key('result_header_icon_review'),
                        size: 18,
                        color: headerColor,
                      )
                    : KeyedSubtree(
                        key: const Key('result_header_icon_url'),
                        child:
                            AppSvgIcons.linkChain(size: 17, color: headerColor),
                      ))));
    final animatedHeaderIcon = AnimatedSwitcher(
      duration: AppMotion.duration(
        context,
        const Duration(milliseconds: 200),
      ),
      child: headerIcon,
    );
    final byteCount = res.ndefByteLength;
    final previewDirection =
        _resolvePreviewDirection(activeUrl, res.isTextPayload);
    final expanded = viewModel.isResultExpanded;

    return GlassCard(
      key: const Key('result_card'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // 1. Result Header Row with Collapse / Expand Control
          Row(
            children: <Widget>[
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: viewModel.toggleResultExpanded,
                  child: Row(
                    children: <Widget>[
                      animatedHeaderIcon,
                      const SizedBox(width: 7),
                      Expanded(
                        child: LangRollText(
                          viewModel.resultHeaderLabel(l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: headerColor,
                            fontSize: 13.8,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PressableScale(
                key: const Key('btn_toggle_result_expand'),
                onTap: viewModel.toggleResultExpanded,
                child: Tooltip(
                  message: expanded
                      ? l10n.resultCollapseTooltip
                      : l10n.resultExpandTooltip,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.subtleButtonBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.borderGlass),
                    ),
                    child: Center(
                      child: AnimatedRotation(
                        turns: expanded ? 0.0 : 0.5,
                        duration: AppMotion.duration(
                          context,
                          const Duration(milliseconds: 220),
                        ),
                        curve: Curves.easeOutCubic,
                        child: Icon(
                          Icons.keyboard_arrow_up_rounded,
                          size: 20,
                          color: AppColors.textSub,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

          AnimatedSize(
            duration: AppMotion.duration(
              context,
              const Duration(milliseconds: 240),
            ),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !expanded
                ? Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: GestureDetector(
                      onTap: viewModel.toggleResultExpanded,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.urlBoxBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.borderGlass),
                        ),
                        child: Directionality(
                          textDirection: previewDirection,
                          child: Text(
                            activeUrl,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily:
                                  res.isTextPayload ? null : 'JetBrainsMono',
                              color: AppColors.textSub,
                              fontSize: 12.6,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const SizedBox(height: 12),

          // 2. Smooth Animated-Height Monospace URL Box (Zero Layout Jump)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.urlBoxBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.borderGlass),
            ),
            child: Directionality(
              textDirection: previewDirection,
              child: AnimatedSize(
                duration: AppMotion.duration(
                  context,
                  const Duration(milliseconds: 260),
                ),
                curve: Curves.easeOutCubic,
                alignment: AlignmentDirectional.topStart,
                child: AnimatedSwitcher(
                  duration: AppMotion.duration(
                    context,
                    const Duration(milliseconds: 190),
                  ),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  layoutBuilder: (currentChild, previousChildren) {
                    return Stack(
                      alignment: AlignmentDirectional.topStart,
                      children: <Widget>[
                        ...previousChildren,
                        ?currentChild,
                      ],
                    );
                  },
                  child: SelectableText(
                    activeUrl,
                    key: ValueKey<String>('${activeUrl}_${AppColors.isLight}'),
                    style: TextStyle(
                      fontFamily: res.isTextPayload ? null : 'JetBrainsMono',
                      color: AppColors.textPrimary,
                      fontSize: res.isTextPayload ? 14.0 : 13.4,
                      fontWeight: FontWeight.w500,
                      height: 1.55,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 3. Unified Icon-Free Link Type Switcher (5-Star Review | Map Location)
          if (res.canSwitchLinkType) ...<Widget>[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(13, 11, 13, 13),
              decoration: BoxDecoration(
                color: AppColors.isLight
                    ? const Color(0x0A000000)
                    : const Color(0x06FFFFFF),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.borderGlass),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: LangRollText(
                      l10n.linkTypePrompt,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SlidingSegmentedControl(
                    key: const Key('segmented_link_type'),
                    height: 46,
                    selectedIndex: isLocationSelected ? 1 : 0,
                    onChanged: (idx) => viewModel.setLinkType(
                      idx == 0
                          ? LinkOutputType.review
                          : LinkOutputType.location,
                    ),
                    pillGradient: isLocationSelected
                        ? AppColors.locationPillGradient
                        : AppColors.reviewPillGradient,
                    pillBorderColor: isLocationSelected
                        ? AppColors.skyLocationLight.withValues(alpha: 0.65)
                        : AppColors.primaryLight.withValues(alpha: 0.65),
                    pillShadowColor: isLocationSelected
                        ? AppColors.skyLocation.withValues(alpha: 0.30)
                        : AppColors.primary.withValues(alpha: 0.30),
                    items: <SegmentedTabItem>[
                      SegmentedTabItem(
                        semanticKey: const Key('btn_type_review'),
                        label: l10n.linkTypeReview,
                      ),
                      SegmentedTabItem(
                        semanticKey: const Key('btn_type_location'),
                        label: l10n.linkTypeLocation,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),

          // 4. Write to NFC Tag Primary Gradient Button with NDEF Byte Counter
          PressableScale(
            key: const Key('btn_write_nfc'),
            onTap: onWriteNfc,
            child: Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                gradient: AppColors.nfcWriteButtonGradient,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.primaryLight.withValues(alpha: 0.62),
                  width: 1.2,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.26),
                    blurRadius: 18,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  AppSvgIcons.nfcTagSquare(size: 19, color: Colors.white),
                  const SizedBox(width: 9),
                  Flexible(
                    child: LangRollText(
                      l10n.nfcBtn,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _ByteCountBadge(
                    key: const Key('result_byte_counter'),
                    label: l10n.resultByteCount(byteCount),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

          // 5. Open Link (hidden for plain text & mixed text+link)
          if (res.supportsOpenAndShare) ...<Widget>[
            _SecondaryActionBtn(
              btnKey: const Key('btn_open_link'),
              icon: AppSvgIcons.openExternal(
                size: 18,
                color: AppColors.textPrimary,
              ),
              label: l10n.openBtn,
              onTap: viewModel.openActiveLink,
            ),
            const SizedBox(height: 10),
          ],

          // 6. Copy Link / Text
          _SecondaryActionBtn(
            btnKey: const Key('btn_copy_link'),
            icon: viewModel.isCopiedFeedback
                ? AppSvgIcons.checkmark(size: 18, color: AppColors.successLight)
                : AppSvgIcons.copyIcon(
                    size: 18,
                    color: AppColors.textPrimary,
                  ),
            label: viewModel.isCopiedFeedback ? l10n.copySuccess : l10n.copyBtn,
            highlightSuccess: viewModel.isCopiedFeedback,
            onTap: () => viewModel.copyActiveLink(l10n),
          ),
          const SizedBox(height: 10),

          // 7. Share Link (hidden for plain text & mixed text+link)
          if (res.supportsOpenAndShare) ...<Widget>[
            _SecondaryActionBtn(
              btnKey: const Key('btn_share_link'),
              icon: AppSvgIcons.shareNodes(
                size: 18,
                color: AppColors.textPrimary,
              ),
              label: l10n.shareBtn,
              onTap: () => viewModel.shareActiveLink(l10n),
            ),
            const SizedBox(height: 10),
          ],

          // 8. Generate QR Code
          _SecondaryActionBtn(
            btnKey: const Key('btn_generate_qr'),
            icon: AppSvgIcons.qrGrid(size: 18, color: AppColors.textPrimary),
            label: l10n.qrBtn,
            onTap: onOpenQr,
          ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ByteCountBadge extends StatelessWidget {
  const _ByteCountBadge({
    super.key,
    required this.label,
  });

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.30),
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _SecondaryActionBtn extends StatelessWidget {
  const _SecondaryActionBtn({
    required this.btnKey,
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlightSuccess = false,
  });

  final Key btnKey;
  final Widget icon;
  final String label;
  final VoidCallback onTap;
  final bool highlightSuccess;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      key: btnKey,
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.duration(
          context,
          const Duration(milliseconds: 200),
        ),
        height: 50,
        decoration: BoxDecoration(
          color: highlightSuccess
              ? AppColors.success.withValues(alpha: 0.14)
              : AppColors.secondaryBtnBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: highlightSuccess
                ? AppColors.success.withValues(alpha: 0.50)
                : AppColors.borderGlass,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            icon,
            const SizedBox(width: 9),
            LangRollText(
              label,
              style: TextStyle(
                color: highlightSuccess
                    ? AppColors.successLight
                    : AppColors.textPrimary,
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
