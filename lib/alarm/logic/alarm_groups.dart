import 'package:clock_app/alarm/logic/alarm_group_state.dart';
import 'package:clock_app/alarm/types/alarm.dart';
import 'package:clock_app/alarm/types/alarm_group.dart';
import 'package:clock_app/common/types/list_item.dart';

bool isAlarmEffectivelyEnabled(Alarm alarm, List<AlarmGroup> groups) {
  return alarm.isEnabled &&
      isAlarmGroupEnabledForGroupId(alarm.groupId, groups);
}

List<AlarmGroup> sortAlarmGroups(List<AlarmGroup> groups) {
  final sortedGroups = [...groups];
  sortedGroups.sort((a, b) {
    final orderComparison = a.sortOrder.compareTo(b.sortOrder);
    if (orderComparison != 0) return orderComparison;
    return a.name.compareTo(b.name);
  });
  return sortedGroups;
}

int getAlarmGroupChildCount(AlarmGroup group, List<Alarm> alarms) {
  return alarms.where((alarm) => alarm.groupId == group.id).length;
}

List<AlarmGroup> getSelectableAlarmGroups(List<Alarm> alarms,
    [List<AlarmGroup>? groups]) {
  final effectiveGroups = groups ?? loadAlarmGroups();
  return sortAlarmGroups(effectiveGroups
      .where((group) => getAlarmGroupChildCount(group, alarms) > 0)
      .toList());
}

List<ListItem> buildGroupedAlarmDisplayList(
    List<Alarm> alarms, List<AlarmGroup> groups, Set<int> collapsedGroupIds) {
  if (groups.isEmpty) return List<ListItem>.from(alarms);
  final childrenByGroupId = <int, List<Alarm>>{};
  final ungroupedAlarms = <Alarm>[];
  for (final alarm in alarms) {
    final groupId = alarm.groupId;
    if (groupId != null && groups.any((group) => group.id == groupId)) {
      childrenByGroupId.putIfAbsent(groupId, () => []).add(alarm);
    } else {
      ungroupedAlarms.add(alarm);
    }
  }
  final display = <ListItem>[];
  for (final group in sortAlarmGroups(groups)) {
    final children = childrenByGroupId[group.id];
    if (children == null || children.isEmpty) continue;
    display.add(group);
    if (!collapsedGroupIds.contains(group.id)) {
      display.addAll(children);
    }
  }
  display.addAll(ungroupedAlarms);
  return display;
}

Future<void> applyAlarmGroupEnabledState(
    List<Alarm> alarms, AlarmGroup group, bool enabled) async {
  for (final alarm in alarms) {
    if (alarm.groupId != group.id) continue;
    if (enabled) {
      if (alarm.isEnabled) {
        await alarm.update(
            "applyAlarmGroupEnabledState(): Group '${group.name}' turned on");
      }
    } else {
      await alarm.cancelAllSchedules();
    }
  }
}

Future<void> setAlarmGroupEnabled(
    AlarmGroup group, bool enabled, List<Alarm> alarms) async {
  final groups = loadAlarmGroups();
  for (final storedGroup in groups) {
    if (storedGroup.id == group.id) storedGroup.isEnabled = enabled;
  }
  await saveAlarmGroups(groups);
  group.isEnabled = enabled;
  await applyAlarmGroupEnabledState(alarms, group, enabled);
}

Future<void> applyAlarmGroupToAlarms(
    List<Alarm> alarms, AlarmGroup? targetGroup) async {
  for (final alarm in alarms) {
    alarm.groupId = targetGroup?.id;
    if (targetGroup == null || targetGroup.isEnabled) {
      if (alarm.isEnabled) {
        await alarm.update(
            "applyAlarmGroupToAlarms(): Alarm moved ${targetGroup == null ? 'out of its group' : "into group '${targetGroup.name}'"}");
      }
    } else {
      await alarm.cancelAllSchedules();
    }
  }
}

Future<void> removeEmptyAlarmGroups(List<Alarm> alarms) async {
  final groups = loadAlarmGroups();
  final childlessGroups = groups
      .where((group) => getAlarmGroupChildCount(group, alarms) == 0)
      .toList();
  if (childlessGroups.isEmpty) return;
  final childlessIds = childlessGroups.map((group) => group.id).toSet();
  groups.removeWhere((group) => childlessIds.contains(group.id));
  await saveAlarmGroups(groups);
}

Future<void> moveAlarmsToGroup(
    List<Alarm> alarms, AlarmGroup? targetGroup) async {
  await applyAlarmGroupToAlarms(alarms, targetGroup);
}

int getNextAlarmGroupSortOrder(List<AlarmGroup> groups) {
  var nextSortOrder = 0;
  for (final group in groups) {
    if (group.sortOrder >= nextSortOrder) nextSortOrder = group.sortOrder + 1;
  }
  return nextSortOrder;
}

Future<void> createAlarmGroup(String name, List<Alarm> alarms) async {
  final groups = loadAlarmGroups();
  final group = AlarmGroup(name, sortOrder: getNextAlarmGroupSortOrder(groups));
  groups.add(group);
  await saveAlarmGroups(groups);
  await applyAlarmGroupToAlarms(alarms, group);
}

Future<void> deleteAlarmGroup(AlarmGroup group, List<Alarm> alarms) async {
  final groups = loadAlarmGroups();
  groups.removeWhere((storedGroup) => storedGroup.id == group.id);
  await saveAlarmGroups(groups);
  for (final alarm in alarms) {
    if (alarm.groupId != group.id) continue;
    alarm.groupId = null;
    if (alarm.isEnabled) {
      await alarm.update(
          "deleteAlarmGroup(): Alarm ungrouped after deleting group '${group.name}'");
    }
  }
}
