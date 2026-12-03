import 'package:clock_app/alarm/types/alarm_group.dart';
import 'package:clock_app/common/utils/list_storage.dart';

const String alarmGroupsStorageKey = 'alarm_groups';

List<AlarmGroup> Function() alarmGroupsLoader = loadAlarmGroupsFromStorage;

Future<void> Function(List<AlarmGroup> groups) alarmGroupsSaver =
    saveAlarmGroupsToStorage;

List<AlarmGroup> loadAlarmGroups() => alarmGroupsLoader();

Future<void> saveAlarmGroups(List<AlarmGroup> groups) =>
    alarmGroupsSaver(groups);

List<AlarmGroup> loadAlarmGroupsFromStorage() =>
    loadListSync<AlarmGroup>(alarmGroupsStorageKey);

Future<void> saveAlarmGroupsToStorage(List<AlarmGroup> groups) =>
    saveList<AlarmGroup>(alarmGroupsStorageKey, groups);

AlarmGroup? getAlarmGroupById(int id, [List<AlarmGroup>? groups]) {
  final effectiveGroups = groups ?? loadAlarmGroups();
  for (final group in effectiveGroups) {
    if (group.id == id) return group;
  }
  return null;
}

bool isAlarmGroupEnabledForGroupId(int? groupId, [List<AlarmGroup>? groups]) {
  if (groupId == null) return true;
  final group = getAlarmGroupById(groupId, groups);
  return group?.isEnabled ?? true;
}
