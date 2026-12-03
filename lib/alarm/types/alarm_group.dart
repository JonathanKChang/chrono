import 'package:clock_app/common/types/json.dart';
import 'package:clock_app/common/types/list_item.dart';
import 'package:clock_app/common/utils/id.dart';

class AlarmGroup extends ListSectionItem {
  int _id;
  String name;
  bool isEnabled;
  int sortOrder;

  AlarmGroup(this.name, {this.isEnabled = true, this.sortOrder = 0})
      : _id = getId();

  AlarmGroup.fromJson(Json json)
      : _id = json?['id'] ?? getId(),
        name = json?['name'] ?? "",
        isEnabled = json?['enabled'] ?? true,
        sortOrder = json?['sortOrder'] ?? 0;

  AlarmGroup.from(AlarmGroup group)
      : _id = getId(),
        name = group.name,
        isEnabled = group.isEnabled,
        sortOrder = group.sortOrder;

  @override
  int get id => _id;

  @override
  bool get isDeletable => true;

  @override
  Json toJson() => {
        'id': _id,
        'name': name,
        'enabled': isEnabled,
        'sortOrder': sortOrder,
      };

  @override
  dynamic copy() {
    return AlarmGroup.from(this);
  }

  @override
  void copyFrom(dynamic other) {
    _id = other._id;
    name = other.name;
    isEnabled = other.isEnabled;
    sortOrder = other.sortOrder;
  }
}
