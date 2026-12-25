import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/constants/colors.dart';
import '../../core/utils/flow_planner.dart';
import '../../core/utils/route_utils.dart';
import '../../providers/app_providers.dart';
import '../../shared/trip_labels.dart';
import 'day_labels.dart';

/// 지금 순서와 권하는 순서를 나란히 견준다. 지도에는 바꾼 길과 지금 길이 함께 그려진다.
class OrderCompare extends StatelessWidget {
  const OrderCompare({
    super.key,
    required this.suggestion,
    required this.plan,
    required this.lang,
    required this.colorOf,
    required this.nameOf,
    required this.controller,
    required this.bottomPadding,
    required this.onKeep,
    required this.onApply,
  });

  final FlowSuggestion suggestion;

  /// 권하는 순서로 놓은 하루
  final List<DayPlanItem> plan;
  final AppLanguage lang;
  final Color Function(DayPlanItem item) colorOf;
  final String Function(DayPlanItem item) nameOf;
  final ScrollController controller;
  final double bottomPadding;
  final VoidCallback onKeep;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final FlowSuggestion(:current, :better) = suggestion;
    final small = GoogleFonts.inter(fontSize: 13, color: AppColors.text2);
    TableRow row(String label, String before, String after,
            {required bool improves}) =>
        TableRow(children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Text(label, style: small),
          ),
          Text(before, textAlign: TextAlign.end, style: small),
          Text(
            after,
            textAlign: TextAlign.end,
            style: GoogleFonts.inter(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: improves ? AppColors.accent : AppColors.text1,
            ),
          ),
        ]);
    return ListView(
      controller: controller,
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottomPadding),
      children: [
        Table(
          columnWidths: const {0: FlexColumnWidth(1.3)},
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(children: [
              const SizedBox.shrink(),
              Text(nowLabel(lang), textAlign: TextAlign.end, style: small),
              Text(changedLabel(lang), textAlign: TextAlign.end, style: small),
            ]),
            row(
              travelTimeLabel(lang),
              durationLabel(lang, current.travelMinutes),
              durationLabel(lang, better.travelMinutes),
              improves: better.travelMinutes < current.travelMinutes,
            ),
            if (current.wetStops + better.wetStops > 0)
              row(
                wetStopsLabel(lang),
                placeCountLabel(lang, current.wetStops),
                placeCountLabel(lang, better.wetStops),
                improves: better.wetStops < current.wetStops,
              ),
            if (current.darkStops + better.darkStops > 0)
              row(
                darkStopsLabel(lang),
                placeCountLabel(lang, current.darkStops),
                placeCountLabel(lang, better.darkStops),
                improves: better.darkStops < current.darkStops,
              ),
            if (current.closedStops + better.closedStops > 0)
              row(
                closedStopsLabel(lang),
                placeCountLabel(lang, current.closedStops),
                placeCountLabel(lang, better.closedStops),
                improves: better.closedStops < current.closedStops,
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (index, item) in plan.indexed)
              Container(
                padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLow,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: colorOf(item),
                      child: Text(
                        '${index + 1}',
                        textScaler: TextScaler.noScaling,
                        style: GoogleFonts.montserrat(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        nameOf(item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text1,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(timesStayNote(lang), style: small),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onKeep,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.text1,
                  minimumSize: const Size.fromHeight(50),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  side: const BorderSide(color: AppColors.separator),
                ),
                child: Text(keepOrderLabel(lang), textAlign: TextAlign.center),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: onApply,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(applyOrderLabel(lang), textAlign: TextAlign.center),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
