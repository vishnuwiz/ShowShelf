import 'package:flutter_test/flutter_test.dart';
import 'package:showshelf/review_store.dart';

void main() {
  test('review text must be filled in and not too long', () {
    expect(UserReview.textError(''), isNotNull);
    expect(UserReview.textError('   \n '), isNotNull);
    expect(UserReview.textError('Loved it'), isNull);
    expect(UserReview.textError('x' * UserReview.maxText), isNull);
    expect(UserReview.textError('x' * (UserReview.maxText + 1)), isNotNull);
  });

  test('a review round-trips through its JSON', () {
    const r = UserReview(titleId: 'm100', uid: 'u1', username: 'tess', displayName: 'Tess', avatar: 3, rating: 4, text: 'Great');
    final back = UserReview.fromJson(r.toJson());
    expect((back.titleId, back.uid, back.username, back.displayName, back.avatar, back.rating, back.text), ('m100', 'u1', 'tess', 'Tess', 3, 4, 'Great'));
  });

  test('without a store installed, reviews are unavailable', () async {
    expect(ReviewStore.instance.available, isFalse);
    expect(await ReviewStore.instance.list('m1'), isEmpty);
  });

  test('spoiler flag and title name survive a round trip; old reviews default to none', () {
    const r = UserReview(titleId: 'm100', uid: 'u1', username: 'tess', displayName: 'Tess', avatar: 3, text: 'Twist', spoiler: true, titleName: 'Alpha');
    final back = UserReview.fromJson(r.toJson());
    expect(back.spoiler, isTrue);
    expect(back.titleName, 'Alpha');
    final old = UserReview.fromJson({'titleId': 'm1', 'uid': 'u', 'text': 'x'});
    expect(old.spoiler, isFalse);
    expect(old.titleName, '');
    expect(r.withVotes({'a': 1}).spoiler, isTrue);
  });

  test('a follow round trips and has a stable id', () {
    const f = Follow(follower: 'a', followee: 'b', username: 'bob', displayName: 'Bob', avatar: 2);
    expect(f.id, 'a_b');
    final back = Follow.fromJson(f.toJson());
    expect(back.followee, 'b');
    expect(back.username, 'bob');
    expect(back.avatar, 2);
  });
}
