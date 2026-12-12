import 'package:flutter_test/flutter_test.dart';
import 'package:showshelf/list_store.dart';

void main() {
  test('list names must be filled in and not too long', () {
    expect(ShowList.nameError(''), isNotNull);
    expect(ShowList.nameError('   '), isNotNull);
    expect(ShowList.nameError('Faves'), isNull);
    expect(ShowList.nameError('x' * (ShowList.maxName + 1)), isNotNull);
  });

  test('a list round trips and keeps its order', () {
    const l = ShowList(
      owner: 'u1',
      ownerName: 'tess',
      name: ' Faves ',
      description: 'Best of',
      isPublic: true,
      items: [ListItem(id: 'm1', title: 'One', year: 2001), ListItem(id: 't2', title: 'Two', kind: 'series')],
    );
    final json = l.toJson();
    expect(json['name'], 'Faves'); // trimmed on the way out
    expect(json['public'], isTrue);
    final back = ShowList.fromJson('abc', json);
    expect(back.id, 'abc');
    expect(back.items.map((i) => i.id), ['m1', 't2']);
    expect(back.items.last.kind, 'series');
    expect(back.isPublic, isTrue);
    expect(back.has('t2'), isTrue);
    expect(back.has('zzz'), isFalse);
  });

  test('unreadable stored data becomes an empty private list, not a crash', () {
    final l = ShowList.fromJson('x', {'items': 'nope'});
    expect(l.items, isEmpty);
    expect(l.isPublic, isFalse);
    expect(l.name, '');
  });
}
