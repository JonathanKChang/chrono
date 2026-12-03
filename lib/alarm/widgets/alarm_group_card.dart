import 'package:clock_app/alarm/types/alarm_group.dart';
import 'package:clock_app/common/types/popup_action.dart';
import 'package:clock_app/common/widgets/card_edit_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

class AlarmGroupCard extends StatelessWidget {
  const AlarmGroupCard({
    super.key,
    required this.group,
    required this.childCount,
    required this.isExpanded,
    required this.onEnabledChange,
    required this.onToggleExpanded,
    required this.onPressDelete,
  });

  final AlarmGroup group;
  final int childCount;
  final bool isExpanded;
  final void Function(bool) onEnabledChange;
  final VoidCallback onToggleExpanded;
  final VoidCallback onPressDelete;

  @override
  Widget build(BuildContext context) {
    ThemeData theme = Theme.of(context);
    ColorScheme colorScheme = theme.colorScheme;
    TextTheme textTheme = theme.textTheme;
    final localizations = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
      child: Row(
        children: [
          IconButton(
            onPressed: onToggleExpanded,
            icon: Icon(
              isExpanded
                  ? Icons.expand_less_rounded
                  : Icons.expand_more_rounded,
              color: colorScheme.onSurface,
            ),
            tooltip: isExpanded
                ? localizations.collapseAlarmGroupSemantics(group.name)
                : localizations.expandAlarmGroupSemantics(group.name),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  softWrap: false,
                  style: textTheme.titleMedium
                      ?.copyWith(color: colorScheme.onSurface),
                ),
                Text(
                  localizations.alarmGroupChildCount(childCount),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall
                      ?.copyWith(color: colorScheme.onSurface.withOpacity(0.6)),
                ),
              ],
            ),
          ),
          Semantics(
            label: localizations.toggleAlarmGroupSemantics(group.name),
            child: Switch(
              value: group.isEnabled,
              onChanged: onEnabledChange,
            ),
          ),
          CardEditMenu(actions: [
            MenuAction(
              localizations.deleteGroupAction,
              (context) => onPressDelete(),
              Icons.delete_rounded,
              colorScheme.error,
            ),
          ]),
        ],
      ),
    );
  }
}
