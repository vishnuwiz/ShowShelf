import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showshelf/omdb.dart';

const _inception = {
  'Response': 'True',
  'imdbRating': '8.8',
  'imdbVotes': '2,713,293',
  'Metascore': '74',
  'Ratings': [
    {'Source': 'Internet Movie Database', 'Value': '8.8/10'},
    {'Source': 'Rotten Tomatoes', 'Value': '87%'},
    {'Source': 'Metacritic', 'Value': '74/100'},
  ],
};

void main() {
  test('scores read IMDb, Rotten Tomatoes and Metacritic', () {
    final s = Scores.fromJson(_inception)!;
    expect(s.imdb, 8.8);
    expect(s.imdbVotes, '2,713,293');
    expect(s.rottenTomatoes, 87);
    expect(s.metacritic, 74);
  });

  test('missing and N/A values are left out, and a title with no scores is null', () {
    final s = Scores.fromJson({'Response': 'True', 'imdbRating': 'N/A', 'imdbVotes': 'N/A', 'Ratings': [{'Source': 'Rotten Tomatoes', 'Value': '40%'}]})!;
    expect(s.imdb, isNull);
    expect(s.imdbVotes, isNull);
    expect(s.rottenTomatoes, 40);
    expect(s.metacritic, isNull);
    expect(Scores.fromJson({'Response': 'True', 'imdbRating': 'N/A', 'Ratings': []}), isNull);
    expect(Scores.fromJson({'Response': 'False', 'Error': 'Incorrect IMDb ID.'}), isNull);
  });

  test('without a key nothing is requested', () async {
    var calls = 0;
    final o = Omdb(key: '', client: MockClient((_) async {
      calls++;
      return http.Response('{}', 200);
    }));
    expect(o.enabled, isFalse);
    expect(await o.scores('tt1'), isNull);
    expect(calls, 0);
  });

  test('scores are fetched by IMDb id with the key, and kept for the session', () async {
    final log = <Uri>[];
    final o = Omdb(key: 'k123', client: MockClient((req) async {
      log.add(req.url);
      return http.Response(jsonEncode(_inception), 200);
    }));
    expect((await o.scores('tt1375666'))!.imdb, 8.8);
    await o.scores('tt1375666');
    expect(log, hasLength(1));
    expect(log.single.host, 'www.omdbapi.com');
    expect(log.single.queryParameters, {'i': 'tt1375666', 'apikey': 'k123'});
  });

  test('a dropped connection is retried, and a failure is not remembered', () async {
    var calls = 0;
    var up = false;
    final o = Omdb(key: 'k', client: MockClient((_) async {
      calls++;
      if (!up) throw http.ClientException('Connection reset by peer');
      return http.Response(jsonEncode(_inception), 200);
    }))..retryDelay = Duration.zero;
    expect(await o.scores('tt1'), isNull);
    expect(calls, 3);
    up = true;
    expect((await o.scores('tt1'))!.rottenTomatoes, 87);
  });

  test('a rejected key gives no scores without retrying', () async {
    var calls = 0;
    final o = Omdb(key: 'bad', client: MockClient((_) async {
      calls++;
      return http.Response('{"Response":"False","Error":"Invalid API key!"}', 401);
    }));
    expect(await o.scores('tt1'), isNull);
    expect(calls, 1);
  });
}
