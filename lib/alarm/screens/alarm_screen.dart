import 'package:clock_app/alarm/data/alarm_list_filters.dart';
import 'package:clock_app/alarm/data/alarm_sort_options.dart';
import 'package:clock_app/alarm/logic/alarm_group_state.dart';
import 'package:clock_app/alarm/logic/alarm_groups.dart';
import 'package:clock_app/alarm/logic/new_alarm_snackbar.dart';
import 'package:clock_app/alarm/types/alarm.dart';
import 'package:clock_app/alarm/types/alarm_group.dart';
import 'package:clock_app/alarm/utils/next_alarm.dart';
import 'package:clock_app/alarm/widgets/alarm_card.dart';
import 'package:clock_app/alarm/widgets/alarm_description.dart';
import 'package:clock_app/alarm/widgets/alarm_group_card.dart';
import 'package:clock_app/alarm/widgets/alarm_time_picker.dart';
import 'package:clock_app/audio/logic/ringtones.dart';
import 'package:clock_app/common/logic/customize_screen.dart';
import 'package:clock_app/common/types/file_item.dart';
import 'package:clock_app/common/types/list_filter.dart';
import 'package:clock_app/common/types/list_item.dart';
import 'package:clock_app/common/types/picker_result.dart';
import 'package:clock_app/common/types/time.dart';
import 'package:clock_app/common/utils/snackbar.dart';
import 'package:clock_app/common/widgets/fab.dart';
import 'package:clock_app/common/widgets/fields/input_bottom_sheet.dart';
import 'package:clock_app/common/widgets/list/action_bottom_sheet.dart';
import 'package:clock_app/common/widgets/list/customize_list_item_screen.dart';
import 'package:clock_app/common/widgets/list/persistent_list_view.dart';
import 'package:clock_app/common/widgets/time_picker.dart';
import 'package:clock_app/navigation/types/quick_action_controller.dart';
import 'package:clock_app/settings/data/settings_schema.dart';
import 'package:clock_app/settings/types/setting.dart';
import 'package:flutter/material.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

class AlarmScreen extends StatefulWidget {
  const AlarmScreen({super.key, this.actionController});

  final QuickActionController? actionController;

  @override
  State<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<AlarmScreen> {
  final _listController = PersistentListController<Alarm>();
  final Set<int> _collapsedGroupIds = {};
  late Setting _showInstantAlarmButton;
  late Setting _showFilters;
  late Setting _showSort;
  late Setting _showNextAlarm;
  late Alarm? nextAlarm;

  void update(value) {
    setState(() {});
    _listController.changeItems((alarms) => {});
  }

  @override
  void initState() {
    super.initState();

    _showInstantAlarmButton = appSettings
        .getGroup("Developer Options")
        .getSetting("Show Instant Alarm Button");
    final filtersGroup = appSettings.getGroup("Alarm").getGroup("Filters");
    _showFilters = filtersGroup.getSetting("Show Filters");
    _showSort = filtersGroup.getSetting("Show Sort");
    _showNextAlarm = filtersGroup.getSetting("Show Next Alarm");

    // appSettings.getGroup("Accessibility").getSetting("Left Handed Mode");

    _showInstantAlarmButton.addListener(update);
    _showFilters.addListener(update);
    _showNextAlarm.addListener(update);
    _showSort.addListener(update);

    // ListenerManager.addOnChangeListener("alarms", update);

    nextAlarm = getNextAlarm();

    widget.actionController?.setAction((action) {
      if (action == "add_alarm") {
        _selectTime();
      }
    });

    // ListenerManager().addListener();
  }

  @override
  void dispose() {
    _showInstantAlarmButton.removeListener(update);
    _showFilters.removeListener(update);
    _showSort.removeListener(update);
    _showNextAlarm.removeListener(update);
    // ListenerManager.removeOnChangeListener("alarms", update);
    super.dispose();
  }

  Future<Alarm?> _openCustomizeAlarmScreen(
    Alarm alarm, {
    Future<void> Function(Alarm)? onSave,
    bool isNewAlarm = false,
  }) async {
    return openCustomizeScreen(
      context,
      CustomizeListItemScreen(
        item: alarm,
        isNewItem: isNewAlarm,
        headerBuilder: (alarmItem) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0),
          child: Column(
            children: [
              AlarmTimePicker(alarm: alarmItem),
              AlarmDescription(alarm: alarmItem),
            ],
          ),
        ),
      ),
      onSave: onSave,
    );
  }

  Future<void> _handleCustomizeAlarm(Alarm alarm) async {
    await _openCustomizeAlarmScreen(alarm, onSave: (newAlarm) async {
      // The alarm id changes for the new alarm, so we have to cancel the old one
      await alarm.cancel();
      alarm.copyFrom(newAlarm);
      await alarm
          .handleEdit("_handleCustomizeAlarm(): Alarm customized by the user");
      _listController.changeItems((alarms) {});
      _showNextScheduleSnackBar(newAlarm);
    });
  }

  void _showNextScheduleSnackBar(Alarm alarm) {
    Future.delayed(Duration.zero).then((value) {
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      DateTime? nextScheduleDateTime = alarm.currentScheduleDateTime;
      if (nextScheduleDateTime == null) return;
      ScaffoldMessenger.of(context).showSnackBar(getThemedSnackBar(
          context, getNewAlarmText(context, alarm),
          fab: true, navBar: true));
    });
  }

  Future<void> _handleEnableChangeAlarm(Alarm alarm, bool value) async {
    if (!alarm.canBeDisabledWhenSnoozed && !value && alarm.isSnoozed) {
      showSnackBar(context,
          AppLocalizations.of(context)!.cannotDisableAlarmWhileSnoozedSnackbar,
          fab: true, navBar: true);
    } else {
      await alarm.setIsEnabled(value,
          "_handleEnableChangeAlarm(): Alarm enable set to $value by user");
      _listController.changeItems((alarms) {});
      _showNextScheduleSnackBar(alarm);
    }
  }

  Future<void> _handleEnableChangeMultiple(
      List<Alarm> alarms, bool value) async {
    for (var alarm in alarms) {
      if (!alarm.canBeDisabledWhenSnoozed && !value && alarm.isSnoozed) {
        showSnackBar(
            context,
            AppLocalizations.of(context)!
                .cannotDisableAlarmWhileSnoozedSnackbar,
            fab: true,
            navBar: true);
      } else {
        await alarm.setIsEnabled(value,
            "_handleEnableChangeMultipleAlarms(): Alarm enable set to $value by user");
        _showNextScheduleSnackBar(alarm);
      }
    }
    _listController.changeItems((alarms) {});
  }

  void _handleDeleteAlarm(Alarm alarm) {
    _listController.deleteItem(alarm);
  }

  void _handleSkipChange(Alarm alarm, bool value) {
    alarm.setShouldSkip(value);
    _listController.changeItems((alarms) {});
  }

  void _handleSkipChangeMultiple(List<Alarm> alarms, bool value) {
    for (var alarm in alarms) {
      alarm.setShouldSkip(value);
    }
    _listController.changeItems((alarms) {});
  }

  List<ListItem> _getDisplayItems(List<Alarm> alarms) {
    return buildGroupedAlarmDisplayList(
        alarms, loadAlarmGroups(), _collapsedGroupIds);
  }

  Widget _buildGroupHeader(BuildContext context, ListItem section) {
    if (section is! AlarmGroup) return const SizedBox.shrink();
    return AlarmGroupCard(
      group: section,
      childCount: getAlarmGroupChildCount(section, _listController.getItems()),
      isExpanded: !_collapsedGroupIds.contains(section.id),
      onEnabledChange: (value) => _handleGroupEnabledChange(section, value),
      onToggleExpanded: () => _handleToggleGroupExpanded(section),
      onPressDelete: () => _handleDeleteGroup(section),
    );
  }

  void _handleToggleGroupExpanded(AlarmGroup group) {
    setState(() {
      if (!_collapsedGroupIds.remove(group.id)) {
        _collapsedGroupIds.add(group.id);
      }
    });
    _listController.changeItems((alarms) {}, callOnModifyList: false);
  }

  Future<void> _handleGroupEnabledChange(AlarmGroup group, bool value) async {
    await setAlarmGroupEnabled(group, value, _listController.getItems());
    _listController.changeItems((alarms) {});
    setState(() {
      nextAlarm = getNextAlarm();
    });
  }

  Future<bool> _confirmDeleteAlarmGroup() async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) {
            return AlertDialog(
              title: Text(
                  AppLocalizations.of(context)!.deleteAlarmGroupDialogTitle),
              content: Text(
                  AppLocalizations.of(context)!.deleteAlarmGroupDialogMessage),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(AppLocalizations.of(context)!.cancelButton),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text(
                    AppLocalizations.of(context)!.deleteButton,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<void> _handleDeleteGroup(AlarmGroup group) async {
    if (!await _confirmDeleteAlarmGroup()) return;
    await deleteAlarmGroup(group, _listController.getItems());
    _listController.changeItems((alarms) {});
    setState(() {
      nextAlarm = getNextAlarm();
    });
  }

  Future<String?> _showAlarmGroupNameInput() {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      enableDrag: true,
      builder: (BuildContext context) {
        return InputBottomSheet(
          title: AppLocalizations.of(context)!.groupNameLabel,
          description: "",
          initialValue: "",
          hintText: AppLocalizations.of(context)!.groupNameLabel,
          isInputRequired: true,
          onChange: (value) {},
        );
      },
    );
  }

  Future<void> _refreshAlarmsAfterGroupChange() async {
    _listController.changeItems((alarms) {});
    await removeEmptyAlarmGroups(_listController.getItems());
    setState(() {
      nextAlarm = getNextAlarm();
    });
  }

  Future<void> _handleCreateAlarmGroup(List<Alarm> alarms) async {
    final name = await _showAlarmGroupNameInput();
    if (name == null || name.trim().isEmpty) return;
    await createAlarmGroup(name.trim(), alarms);
    await _refreshAlarmsAfterGroupChange();
  }

  Future<void> _handleRemoveAlarmFromGroup(Alarm alarm) async {
    await moveAlarmsToGroup([alarm], null);
    await _refreshAlarmsAfterGroupChange();
  }

  Future<void> _handleMoveAlarmsToGroup(List<Alarm> alarms) async {
    final movedAlarms = List<Alarm>.from(alarms);
    AlarmGroup? selectedGroup;
    var shouldCreateNewGroup = false;
    var shouldRemoveGroup = false;
    final selectableGroups =
        getSelectableAlarmGroups(_listController.getItems());
    final hasGroupedAlarms = movedAlarms.any((alarm) => alarm.groupId != null);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: true,
      builder: (BuildContext context) {
        return ActionBottomSheet(
          title: AppLocalizations.of(context)!.moveToGroupAction,
          actions: [
            ListFilterAction(
              name: AppLocalizations.of(context)!.newGroupAction,
              icon: Icons.create_new_folder_rounded,
              action: () {
                shouldCreateNewGroup = true;
              },
            ),
            ...selectableGroups.map(
              (group) => ListFilterAction(
                name: group.name,
                icon: Icons.folder_rounded,
                action: () {
                  selectedGroup = group;
                },
              ),
            ),
            if (hasGroupedAlarms)
              ListFilterAction(
                name: AppLocalizations.of(context)!.noGroupAction,
                icon: Icons.folder_off_rounded,
                action: () {
                  shouldRemoveGroup = true;
                },
              ),
          ],
        );
      },
    );

    if (shouldCreateNewGroup) {
      await _handleCreateAlarmGroup(movedAlarms);
      return;
    }
    if (selectedGroup != null) {
      await moveAlarmsToGroup(movedAlarms, selectedGroup);
    } else if (shouldRemoveGroup) {
      await moveAlarmsToGroup(movedAlarms, null);
    } else {
      return;
    }
    await _refreshAlarmsAfterGroupChange();
  }

  bool _handleReorderAlarms(int oldDisplayIndex, int newDisplayIndex) {
    final alarms = _listController.getItems();
    final display = _getDisplayItems(alarms);
    if (oldDisplayIndex < 0 ||
        oldDisplayIndex >= display.length ||
        newDisplayIndex < 0 ||
        newDisplayIndex > display.length) {
      return false;
    }
    final draggedEntry = display[oldDisplayIndex];
    if (draggedEntry is! Alarm) return false;

    int? getEffectiveGroupId(ListItem entry) {
      if (entry is! Alarm) return null;
      final groupId = entry.groupId;
      if (groupId == null) return null;
      return display.any((displayEntry) =>
              displayEntry is AlarmGroup && displayEntry.id == groupId)
          ? groupId
          : null;
    }

    final draggedGroupId = getEffectiveGroupId(draggedEntry);

    Alarm? findNeighbor(bool searchBackward) {
      if (searchBackward) {
        for (int i = newDisplayIndex - 1; i >= 0; i--) {
          final entry = display[i];
          if (entry is Alarm &&
              entry.id != draggedEntry.id &&
              getEffectiveGroupId(entry) == draggedGroupId) {
            return entry;
          }
        }
      } else {
        for (int i = newDisplayIndex; i < display.length; i++) {
          final entry = display[i];
          if (entry is Alarm &&
              entry.id != draggedEntry.id &&
              getEffectiveGroupId(entry) == draggedGroupId) {
            return entry;
          }
        }
      }
      return null;
    }

    final predecessor = findNeighbor(true);
    final successor = findNeighbor(false);
    if (predecessor == null && successor == null) return false;

    alarms.removeWhere((alarm) => alarm.id == draggedEntry.id);
    if (predecessor != null) {
      final predecessorIndex =
          alarms.indexWhere((alarm) => alarm.id == predecessor.id);
      alarms.insert(predecessorIndex + 1, draggedEntry);
    } else {
      final successorIndex =
          alarms.indexWhere((alarm) => alarm.id == successor!.id);
      alarms.insert(successorIndex, draggedEntry);
    }
    return true;
  }

  Future<void> _handleDismissAlarm(Alarm alarm) async {
    await alarm.cancelSnooze();
    await alarm.update("_handleDismissAlarm(): Alarm dismissed by user");
    _listController.changeItems((alarms) {});
  }

  void handleAddAlarmActon() {
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    _selectTime();
  }

  List<ListFilterItem<Alarm>> _getListFilterItems() {
    List<ListFilterItem<Alarm>> listFilterItems =
        _showFilters.value ? [...alarmListFilters] : [];

    if (nextAlarm != null && _showNextAlarm.value) {
      if (nextAlarm!.currentScheduleDateTime != null) {
        listFilterItems.insert(
            0,
            ListFilter<Alarm>(
              (context) => getNextAlarmText(context, nextAlarm!),
              (alarm) => alarm.id == nextAlarm!.id,
            ));
      }
    }

    return listFilterItems;
  }

  Future<void> _selectTime() async {
    final PickerResult<TimeOfDay>? timePickerResult =
        await showTimePickerDialog(
      context: context,
      initialTime: TimeOfDay.now(),
      title: AppLocalizations.of(context)!.selectTime,
      cancelText: AppLocalizations.of(context)!.cancelButton,
      confirmText: AppLocalizations.of(context)!.saveButton,
      useSimple: false,
    );

    if (timePickerResult != null) {
      Alarm alarm = Alarm.fromTimeOfDay(timePickerResult.value);
      if (timePickerResult.isCustomize) {
        await _openCustomizeAlarmScreen(alarm, onSave: (newAlarm) async {
          _listController.addItem(newAlarm);
        }, isNewAlarm: true);
      } else {
        _listController.addItem(alarm);
      }
    }
  }

  List<ListFilterCustomAction<Alarm>> _getCustomActions() {
    if (!_showFilters.value) return [];

    return [
      ListFilterCustomAction(
          name: AppLocalizations.of(context)!.groupAlarmsAction,
          icon: Icons.create_new_folder_rounded,
          shouldShow: (selectedIds, isSelecting) =>
              isSelecting && selectedIds.length >= 2,
          action: (alarms) {
            _handleCreateAlarmGroup(alarms);
          }),
      ListFilterCustomAction(
          name: AppLocalizations.of(context)!.moveToGroupAction,
          icon: Icons.drive_file_move_rounded,
          shouldShow: (selectedIds, isSelecting) => isSelecting,
          action: (alarms) {
            _handleMoveAlarmsToGroup(alarms);
          }),
      ListFilterCustomAction(
          name: AppLocalizations.of(context)!.enableAllFilteredAlarmsAction,
          icon: Icons.alarm_on_rounded,
          action: (alarms) {
            _handleEnableChangeMultiple(alarms, true);
          }),
      ListFilterCustomAction(
          name: AppLocalizations.of(context)!.disableAllFilteredAlarmsAction,
          icon: Icons.alarm_off_rounded,
          action: (alarms) {
            _handleEnableChangeMultiple(alarms, false);
          }),
      ListFilterCustomAction(
          name: AppLocalizations.of(context)!.skipAllFilteredAlarmsAction,
          icon: Icons.skip_next_rounded,
          action: (alarms) {
            _handleSkipChangeMultiple(alarms, true);
          }),
      ListFilterCustomAction(
          name: AppLocalizations.of(context)!.cancelSkipAllFilteredAlarmsAction,
          icon: Icons.skip_next_rounded,
          action: (alarms) {
            _handleSkipChangeMultiple(alarms, false);
          }),
      ListFilterCustomAction(
          name: AppLocalizations.of(context)!.shuffleAlarmMelodiesAction,
          icon: Icons.shuffle_rounded,
          action: (alarms) async {
            List<int> randomIndices =
                await getNRandomRingtoneIndices(alarms.length);
            for (var alarm in alarms) {
              final setting = alarm.settings.getSetting("Melody")
                  as DynamicSelectSetting<FileItem>;
              setting.setIndex(context, randomIndices.removeAt(0));
            }
          }),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final alarmGroups = loadAlarmGroups();
    return Stack(
      children: [
        PersistentListView<Alarm>(
          saveTag: 'alarms',
          listController: _listController,
          itemBuilder: (alarm) => AlarmCard(
            alarm: alarm,
            isGroupEnabled:
                isAlarmGroupEnabledForGroupId(alarm.groupId, alarmGroups),
            onEnabledChange: (value) => _handleEnableChangeAlarm(alarm, value),
            onPressDelete: () => _handleDeleteAlarm(alarm),
            onPressDuplicate: () => _listController.duplicateItem(alarm),
            onDismiss: () => _handleDismissAlarm(alarm),
            onSkipChange: (value) => _handleSkipChange(alarm, value),
            onPressMoveToGroup: () => _handleMoveAlarmsToGroup([alarm]),
            onPressRemoveFromGroup: () => _handleRemoveAlarmFromGroup(alarm),
          ),
          onTapItem: (alarm, index) => _handleCustomizeAlarm(alarm),
          onAddItem: (alarm) async {
            await alarm.update("onAddItem(): Alarm added by user");
            _showNextScheduleSnackBar(alarm);
          },
          onDeleteItem: (alarm) async {
            await alarm.disable();
          },
          placeholderText: AppLocalizations.of(context)!.noAlarmMessage,
          reloadOnPop: true,
          onSaveItems: (items) async {
            await removeEmptyAlarmGroups(items);
            nextAlarm = getNextAlarm();
            setState(() {});
          },
          isSelectable: true,
          // header: getNextAlarmWidget(),
          listFilters: _getListFilterItems(),
          customActions: _getCustomActions(),
          sortOptions: _showSort.value ? alarmSortOptions : [],
          getDisplayList: _getDisplayItems,
          sectionBuilder: _buildGroupHeader,
          reorderHandler: _handleReorderAlarms,
        ),
        FAB(
          onPressed: handleAddAlarmActon,
        ),
        if (_showInstantAlarmButton.value)
          FAB(
            onPressed: () {
              Alarm alarm = Alarm(Time.fromNow(const Duration(seconds: 5)));
              _listController.addItem(alarm);
            },
            index: 1,
            icon: Icons.alarm,
          )
      ],
    );
  }
}
