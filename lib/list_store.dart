import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'data.dart';

/// One title in a list: just enough to show it and to open it again.
class ListItem {
  const ListItem({required this.id, required this.title, this.year = 0, this.kind = 'movie'});
  final String id, title, kind;
  final int year;

  factory ListItem.of(Show s) => ListItem(id: s.id, title: s.title, year: s.year, kind: s.kind.name);

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'year': year, 'kind': kind};

  factory ListItem.fromJson(Map<String, dynamic> j) => ListItem(
    id: j['id'] as String? ?? '',
    title: j['title'] as String? ?? '',
    year: (j['year'] as num?)?.toInt() ?? 0,
    kind: j['kind'] as String? ?? 'movie',
  );
}

/// A list of titles you made. Private until [isPublic], then anyone with its code can open it.
class ShowList {
  const ShowList({
    this.id = '',
    required this.owner,
    required this.ownerName,
    required this.name,
    this.description = '',
    this.items = const [],
    this.isPublic = false,
    this.updatedAt,
  });

  /// Empty until the list has been saved for the first time.
  final String id;
  final String owner, ownerName, name, description;
  final List<ListItem> items;
  final bool isPublic;
  final DateTime? updatedAt;

  static const maxName = 60, maxDescription = 200, maxItems = 100;

  /// What is wrong with [v] as a list name, or null when it is fine.
  static String? nameError(String v) {
    final t = v.trim();
    if (t.isEmpty) return 'Give the list a name.';
    if (t.length > maxName) return 'At most $maxName characters.';
    return null;
  }

  bool has(String titleId) => items.any((i) => i.id == titleId);

  ShowList copyWith({String? id, String? name, String? description, List<ListItem>? items, bool? isPublic}) => ShowList(
    id: id ?? this.id,
    owner: owner,
    ownerName: ownerName,
    name: name ?? this.name,
    description: description ?? this.description,
    items: items ?? this.items,
    isPublic: isPublic ?? this.isPublic,
    updatedAt: updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'owner': owner,
    'ownerName': ownerName,
    'name': name.trim(),
    'description': description.trim(),
    'items': [for (final i in items) i.toJson()],
    'public': isPublic,
  };

  factory ShowList.fromJson(String id, Map<String, dynamic> j) => ShowList(
    id: id,
    owner: j['owner'] as String? ?? '',
    ownerName: j['ownerName'] as String? ?? '',
    name: j['name'] as String? ?? '',
    description: j['description'] as String? ?? '',
    items: [
      if (j['items'] is List)
        for (final i in j['items'] as List)
          if (i is Map) ListItem.fromJson(Map<String, dynamic>.from(i)),
    ],
    isPublic: j['public'] == true,
    updatedAt: j['updatedAt'] is Timestamp ? (j['updatedAt'] as Timestamp).toDate() : null,
  );
}

/// Where lists are kept. The default does nothing and says it is unavailable, so the list screens stay hidden
/// until the app root installs [FirestoreListStore] (and tests install a fake).
abstract class ListStore {
  static ListStore instance = const NoListStore();

  bool get available;

  /// Your lists, most recently changed first.
  Future<List<ShowList>> mine(String uid);

  /// The list with this code, or null when there is none or it is private to someone else.
  Future<ShowList?> byId(String id);

  /// Creates the list (when [list.id] is empty) or updates it, and returns it with its id.
  Future<ShowList> save(ShowList list);

  Future<void> delete(String id);

  /// Removes every list [uid] made, as part of deleting the account.
  Future<void> deleteAllBy(String uid);
}

class NoListStore implements ListStore {
  const NoListStore();
  @override
  bool get available => false;
  @override
  Future<List<ShowList>> mine(String uid) async => const [];
  @override
  Future<ShowList?> byId(String id) async => null;
  @override
  Future<ShowList> save(ShowList list) async => list;
  @override
  Future<void> delete(String id) async {}
  @override
  Future<void> deleteAllBy(String uid) async {}
}

class FirestoreListStore implements ListStore {
  CollectionReference<Map<String, dynamic>> get _col => FirebaseFirestore.instance.collection('lists');

  @override
  bool get available => true;

  @override
  Future<List<ShowList>> mine(String uid) async {
    final snap = await _col.where('owner', isEqualTo: uid).limit(100).get();
    final out = [for (final d in snap.docs) ShowList.fromJson(d.id, d.data())];
    out.sort((a, b) => (b.updatedAt ?? DateTime.now()).compareTo(a.updatedAt ?? DateTime.now()));
    return out;
  }

  @override
  Future<ShowList?> byId(String id) async {
    // Firestore ids are 20 letters and digits; anything else cannot be a list, so skip the request.
    if (!RegExp(r'^[A-Za-z0-9]{10,40}$').hasMatch(id)) return null;
    try {
      final d = await _col.doc(id).get();
      return d.exists ? ShowList.fromJson(d.id, d.data()!) : null;
    } on FirebaseException catch (e) {
      // A private list of someone else is refused by the rules; to the reader it is the same as no list.
      if (e.code == 'permission-denied') return null;
      debugPrint('ShowShelf lists: could not open $id: $e');
      rethrow;
    }
  }

  @override
  Future<ShowList> save(ShowList list) async {
    if (list.id.isEmpty) {
      final ref = await _col.add({...list.toJson(), 'createdAt': FieldValue.serverTimestamp(), 'updatedAt': FieldValue.serverTimestamp()});
      return list.copyWith(id: ref.id);
    }
    await _col.doc(list.id).update({...list.toJson(), 'updatedAt': FieldValue.serverTimestamp()});
    return list;
  }

  @override
  Future<void> delete(String id) => _col.doc(id).delete();

  @override
  Future<void> deleteAllBy(String uid) async {
    final snap = await _col.where('owner', isEqualTo: uid).get();
    for (final d in snap.docs) {
      await d.reference.delete();
    }
  }
}
