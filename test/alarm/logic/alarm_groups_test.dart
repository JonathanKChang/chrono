import 'package:clock_app/alarm/logic/alarm_group_state.dart';
import 'package:clock_app/alarm/logic/alarm_groups.dart';
import 'package:clock_app/alarm/types/alarm.dart';
import 'package:clock_app/alarm/types/alarm_group.dart';
import 'package:clock_app/common/types/time.dart';
import 'package:clock_app/common/utils/json_serialize.dart';
import 'package:clock_app/settings/data/settings_schema.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<AlarmGroup> testGroups;
  late List<AlarmGroup> Function() originalLoader;
  late Future<void> Function(List<AlarmGroup> groups) originalSaver;

  setUp(() {
    testGroups = [];
    originalLoader = alarmGroupsLoader;
    originalSaver = alarmGroupsSaver;
    alarmGroupsLoader = () => testGroups;
    alarmGroupsSaver = (groups) async {};
    appSettings
        .getGroup("Alarm")
        .getGroup("Notifications")
        .getSetting("Show Upcoming Alarm Notifications")
        .setValueWithoutNotify(false);
  });

  tearDown(() {
    alarmGroupsLoader = originalLoader;
    alarmGroupsSaver = originalSaver;
  });

  Alarm createAlarm(int hour) {
    final alarm = Alarm(Time(hour: hour, minute: 0));
    alarm.setSettingWithoutNotify("Type", 1);
    return alarm;
  }

  group('effective activation semantics', () {
    test('ungrouped alarm is not blocked by any group', () {
      final alarm = createAlarm(8);

      expect(isAlarmGroupEnabledForGroupId(alarm.groupId, testGroups), true);
      expect(isAlarmEffectivelyEnabled(alarm, testGroups), true);
    });

    test('alarm in enabled group is not blocked', () {
      final group = AlarmGroup("Work");
      testGroups.add(group);
      final alarm = createAlarm(8)..groupId = group.id;

      expect(isAlarmGroupEnabledForGroupId(alarm.groupId, testGroups), true);
      expect(isAlarmEffectivelyEnabled(alarm, testGroups), true);
    });

    test('alarm in disabled group is blocked', () {
      final group = AlarmGroup("Work", isEnabled: false);
      testGroups.add(group);
      final alarm = createAlarm(8)..groupId = group.id;

      expect(isAlarmGroupEnabledForGroupId(alarm.groupId, testGroups), false);
      expect(isAlarmEffectivelyEnabled(alarm, testGroups), false);
    });

    test('alarm referencing a deleted group is not blocked', () {
      final alarm = createAlarm(8)..groupId = 987654;

      expect(isAlarmGroupEnabledForGroupId(alarm.groupId, testGroups), true);
    });

    test('effective enabled requires both alarm and group enabled', () async {
      final group = AlarmGroup("Work");
      testGroups.add(group);
      final alarm = createAlarm(8)..groupId = group.id;

      expect(isAlarmEffectivelyEnabled(alarm, testGroups), true);

      await alarm.disable();
      expect(isAlarmEffectivelyEnabled(alarm, testGroups), false);

      group.isEnabled = false;
      final enabledAlarm = createAlarm(9)..groupId = group.id;
      expect(isAlarmEffectivelyEnabled(enabledAlarm, testGroups), false);
    });
  });

  group('group on/off scheduling', () {
    test('update on blocked alarm does not schedule and keeps individual state',
        () async {
      final group = AlarmGroup("Work", isEnabled: false);
      testGroups.add(group);
      final alarm = createAlarm(8)..groupId = group.id;

      await alarm.update("test: update blocked alarm");

      expect(alarm.isEnabled, true);
      expect(alarm.currentScheduleDateTime, isNull);
    });

    test('enable on blocked alarm persists individual state without scheduling',
        () async {
      final group = AlarmGroup("Work", isEnabled: false);
      testGroups.add(group);
      final alarm = createAlarm(8)..groupId = group.id;

      await alarm.disable();
      await alarm.setIsEnabled(true, "test: enable blocked alarm");

      expect(alarm.isEnabled, true);
      expect(alarm.currentScheduleDateTime, isNull);
    });

    test(
        'turning group off cancels child schedules and keeps individual states',
        () async {
      final group = AlarmGroup("Work");
      testGroups.add(group);
      final enabledAlarm = createAlarm(8)..groupId = group.id;
      final disabledAlarm = createAlarm(9)..groupId = group.id;
      await disabledAlarm.disable();
      await enabledAlarm.update("test: schedule child");

      expect(enabledAlarm.currentScheduleDateTime, isNotNull);

      await applyAlarmGroupEnabledState(
          [enabledAlarm, disabledAlarm], group, false);

      expect(enabledAlarm.currentScheduleDateTime, isNull);
      expect(enabledAlarm.isEnabled, true);
      expect(disabledAlarm.isEnabled, false);
    });

    test('turning group back on restores only individually enabled children',
        () async {
      final group = AlarmGroup("Work");
      testGroups.add(group);
      final enabledAlarm = createAlarm(8)..groupId = group.id;
      final disabledAlarm = createAlarm(9)..groupId = group.id;
      await disabledAlarm.disable();

      await applyAlarmGroupEnabledState(
          [enabledAlarm, disabledAlarm], group, false);
      group.isEnabled = true;
      await applyAlarmGroupEnabledState(
          [enabledAlarm, disabledAlarm], group, true);

      expect(enabledAlarm.currentScheduleDateTime, isNotNull);
      expect(disabledAlarm.currentScheduleDateTime, isNull);
      expect(disabledAlarm.isEnabled, false);
    });

    test('child alarm in enabled group schedules and rings per its own state',
        () async {
      final group = AlarmGroup("Work");
      testGroups.add(group);
      final alarm = createAlarm(8)..groupId = group.id;

      await alarm.update("test: update child of enabled group");

      expect(alarm.currentScheduleDateTime, isNotNull);

      await alarm.setIsEnabled(false, "test: disable child individually");
      expect(alarm.currentScheduleDateTime, isNull);

      await alarm.setIsEnabled(true, "test: enable child individually");
      expect(alarm.currentScheduleDateTime, isNotNull);
    });
  });

  group('moving alarms in and out of groups', () {
    test('moving a scheduled alarm into a disabled group cancels its schedule',
        () async {
      final group = AlarmGroup("Work", isEnabled: false);
      testGroups.add(group);
      final alarm = createAlarm(8);

      await alarm.update("test: schedule ungrouped alarm");
      expect(alarm.currentScheduleDateTime, isNotNull);

      await applyAlarmGroupToAlarms([alarm], group);

      expect(alarm.groupId, group.id);
      expect(alarm.currentScheduleDateTime, isNull);
      expect(alarm.isEnabled, true);
    });

    test('moving an alarm out of a disabled group reschedules it', () async {
      final group = AlarmGroup("Work", isEnabled: false);
      testGroups.add(group);
      final alarm = createAlarm(8)..groupId = group.id;

      await alarm.update("test: update blocked alarm");
      expect(alarm.currentScheduleDateTime, isNull);

      await applyAlarmGroupToAlarms([alarm], null);

      expect(alarm.groupId, isNull);
      expect(alarm.currentScheduleDateTime, isNotNull);
    });

    test(
        'moving an individually disabled alarm out of a group keeps it unscheduled',
        () async {
      final group = AlarmGroup("Work");
      testGroups.add(group);
      final alarm = createAlarm(8)..groupId = group.id;

      await alarm.disable();
      await applyAlarmGroupToAlarms([alarm], null);

      expect(alarm.groupId, isNull);
      expect(alarm.currentScheduleDateTime, isNull);
      expect(alarm.isEnabled, false);
    });

    test('moving an alarm into an enabled group reschedules it', () async {
      final group = AlarmGroup("Work");
      testGroups.add(group);
      final alarm = createAlarm(8);

      await alarm.update("test: schedule ungrouped alarm");

      await applyAlarmGroupToAlarms([alarm], group);

      expect(alarm.groupId, group.id);
      expect(alarm.currentScheduleDateTime, isNotNull);
    });

    test('deleting a group ungroups its alarms without deleting them',
        () async {
      final group = AlarmGroup("Work", isEnabled: false);
      testGroups.add(group);
      final alarm = createAlarm(8)..groupId = group.id;
      final alarms = [alarm];

      await deleteAlarmGroup(group, alarms);

      expect(alarms.length, 1);
      expect(alarm.groupId, isNull);
      expect(alarm.currentScheduleDateTime, isNotNull);
      expect(alarm.isEnabled, true);
    });
  });

  group('list ordering', () {
    test('groups come first followed by ungrouped alarms', () {
      final firstGroup = AlarmGroup("Work", sortOrder: 0);
      final secondGroup = AlarmGroup("Weekend", sortOrder: 1);
      final workAlarm = createAlarm(8)..groupId = firstGroup.id;
      final weekendAlarm = createAlarm(9)..groupId = secondGroup.id;
      final ungroupedAlarm = createAlarm(10);
      testGroups.addAll([secondGroup, firstGroup]);

      final display = buildGroupedAlarmDisplayList(
          [ungroupedAlarm, weekendAlarm, workAlarm], testGroups, {});

      expect(display.length, 5);
      expect(display[0], firstGroup);
      expect(display[1], workAlarm);
      expect(display[2], secondGroup);
      expect(display[3], weekendAlarm);
      expect(display[4], ungroupedAlarm);
    });

    test('groups with equal sort order fall back to name', () {
      final alphaGroup = AlarmGroup("Alpha", sortOrder: 1);
      final betaGroup = AlarmGroup("Beta", sortOrder: 1);
      final zeroGroup = AlarmGroup("Zero", sortOrder: 0);

      final sortedGroups = sortAlarmGroups([betaGroup, alphaGroup, zeroGroup]);

      expect(sortedGroups, [zeroGroup, alphaGroup, betaGroup]);
    });

    test('collapsed group hides its children', () {
      final group = AlarmGroup("Work");
      testGroups.add(group);
      final alarm = createAlarm(8)..groupId = group.id;

      final display =
          buildGroupedAlarmDisplayList([alarm], testGroups, {group.id});

      expect(display.length, 1);
      expect(display[0], group);
    });

    test('groups without children are not displayed', () {
      final emptyGroup = AlarmGroup("Empty");
      final group = AlarmGroup("Work");
      testGroups.addAll([emptyGroup, group]);
      final alarm = createAlarm(8)..groupId = group.id;

      final display = buildGroupedAlarmDisplayList([alarm], testGroups, {});

      expect(display.length, 2);
      expect(display[0], group);
      expect(display[1], alarm);
    });

    test('alarms referencing deleted groups display as ungrouped', () {
      final alarm = createAlarm(8)..groupId = 987654;

      final display = buildGroupedAlarmDisplayList([alarm], testGroups, {});

      expect(display.length, 1);
      expect(display[0], alarm);
    });
  });

  group('migration of existing alarms', () {
    test('legacy alarm json without group id loads as ungrouped', () {
      final alarm = Alarm(const Time(hour: 8, minute: 0));
      final legacyJson = alarm.toJson()!;
      legacyJson.remove('groupId');

      final migratedAlarm = Alarm.fromJson(legacyJson);

      expect(migratedAlarm.groupId, isNull);
    });

    test('alarm json roundtrip preserves group id', () {
      final group = AlarmGroup("Work");
      testGroups.add(group);
      final alarm = Alarm(const Time(hour: 8, minute: 0))..groupId = group.id;

      final restoredAlarm = Alarm.fromJson(alarm.toJson());

      expect(restoredAlarm.groupId, group.id);
    });

    test('legacy alarm list string migrates without data loss', () {
      final legacyAlarm = Alarm(const Time(hour: 7, minute: 30));
      final legacyJson = legacyAlarm.toJson()!;
      legacyJson.remove('groupId');
      final encoded = listToString([Alarm.fromJson(legacyJson)]);

      final migratedAlarms = listFromString<Alarm>(encoded);

      expect(migratedAlarms.length, 1);
      expect(migratedAlarms[0].groupId, isNull);
      expect(migratedAlarms[0].time, legacyAlarm.time);
      expect(migratedAlarms[0].isEnabled, legacyAlarm.isEnabled);
      expect(migratedAlarms[0].label, legacyAlarm.label);
    });

    test('group json roundtrip preserves fields', () {
      final group = AlarmGroup("Work", sortOrder: 3);
      group.isEnabled = false;

      final restoredGroup = AlarmGroup.fromJson(group.toJson());

      expect(restoredGroup.name, "Work");
      expect(restoredGroup.isEnabled, false);
      expect(restoredGroup.sortOrder, 3);
    });

    test('group list roundtrip preserves group ids', () {
      final group = AlarmGroup("Work");
      testGroups.add(group);

      final restoredGroups =
          listFromString<AlarmGroup>(listToString(testGroups));

      expect(restoredGroups.length, 1);
      expect(restoredGroups[0].id, group.id);
      expect(restoredGroups[0].name, "Work");
    });
  });
}
