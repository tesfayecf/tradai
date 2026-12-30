import 'package:flutter_test/flutter_test.dart';
import 'package:tradai/pipeline/model_cache.dart';

void main() {
  late List<String> disposed;
  String Function() loader(String value, List<String> loads) => () {
    loads.add(value);
    return value;
  };
  void dispose(String value) => disposed.add(value);

  setUp(() => disposed = []);

  test('loads once and returns the cached value', () {
    final cache = ModelCache(100);
    final loads = <String>[];
    expect(cache.obtain('a', 40, loader('A', loads), dispose), 'A');
    expect(cache.obtain('a', 40, loader('A2', loads), dispose), 'A');
    expect(loads, ['A']);
    expect(cache.usedBytes, 40);
  });

  test('evicts the least recently used entries until the new one fits', () {
    final cache = ModelCache(100);
    final loads = <String>[];
    cache.obtain('a', 40, loader('A', loads), dispose);
    cache.obtain('b', 40, loader('B', loads), dispose);
    cache.obtain('a', 40, loader('A', loads), dispose); // a is now newest
    cache.obtain('c', 40, loader('C', loads), dispose);
    expect(disposed, ['B']);
    expect(cache.usedBytes, 80);
    cache.obtain('b', 40, loader('B', loads), dispose);
    expect(disposed, ['B', 'A']);
    expect(loads, ['A', 'B', 'C', 'B']);
  });

  test('evicts several entries for one large entry', () {
    final cache = ModelCache(100);
    cache.obtain('a', 30, () => 'A', dispose);
    cache.obtain('b', 30, () => 'B', dispose);
    cache.obtain('c', 30, () => 'C', dispose);
    cache.obtain('d', 80, () => 'D', dispose);
    expect(disposed, ['A', 'B', 'C']);
    expect(cache.usedBytes, 80);
  });

  test('always allows one entry larger than the budget', () {
    final cache = ModelCache(10);
    cache.obtain('a', 5, () => 'A', dispose);
    expect(cache.obtain('big', 50, () => 'BIG', dispose), 'BIG');
    expect(disposed, ['A']);
    expect(cache.usedBytes, 50);
    cache.obtain('b', 5, () => 'B', dispose);
    expect(disposed, ['A', 'BIG']);
  });

  test('an entry larger than the budget loads alone and stays cached', () {
    // Nemotron (680 MB) against a 234 MB budget.
    final cache = ModelCache(234);
    cache.obtain('en', 70, () => 'EN', dispose);
    cache.obtain('es', 155, () => 'ES', dispose);
    final loads = <String>[];
    expect(cache.obtain('omni', 680, loader('OMNI', loads), dispose), 'OMNI');
    expect(disposed, ['EN', 'ES']);
    expect(cache.length, 1);
    expect(cache.usedBytes, 680);
    // Asking again does not load or evict anything.
    expect(cache.obtain('omni', 680, loader('OMNI2', loads), dispose), 'OMNI');
    expect(loads, ['OMNI']);
    expect(disposed, ['EN', 'ES']);
    // The next model evicts it, even though it would fit next to it.
    cache.obtain('fr', 70, () => 'FR', dispose);
    expect(disposed, ['EN', 'ES', 'OMNI']);
    expect(cache.usedBytes, 70);
  });

  test('a failed load of an oversize entry leaves the cache empty', () {
    final cache = ModelCache(100);
    cache.obtain('a', 40, () => 'A', dispose);
    expect(
      () => cache.obtain<String>(
        'big',
        500,
        () => throw StateError('x'),
        dispose,
      ),
      throwsStateError,
    );
    expect(disposed, ['A']);
    expect(cache.length, 0);
    expect(cache.usedBytes, 0);
  });

  test('evict and clear dispose entries and free their bytes', () {
    final cache = ModelCache(100);
    cache.obtain('a', 10, () => 'A', dispose);
    cache.obtain('b', 20, () => 'B', dispose);
    cache.evict('a');
    cache.evict('missing');
    expect(disposed, ['A']);
    expect(cache.usedBytes, 20);
    cache.clear();
    expect(disposed, ['A', 'B']);
    expect(cache.usedBytes, 0);
  });

  test('a failing load caches nothing', () {
    final cache = ModelCache(100);
    expect(
      () => cache.obtain<String>('a', 10, () => throw StateError('x'), dispose),
      throwsStateError,
    );
    expect(cache.usedBytes, 0);
    expect(cache.contains('a'), isFalse);
  });

  test('trim keeps what is in use and frees the rest', () {
    final cache = ModelCache(100);
    expect(cache.newest, isNull);
    cache.obtain('a', 30, () => 'A', dispose);
    cache.obtain('b', 30, () => 'B', dispose);
    cache.obtain('c', 30, () => 'C', dispose);
    expect(cache.newest, 'c');
    cache.trim({'b', 'not there'});
    expect(disposed, ['A', 'C']);
    expect(cache.contains('b'), isTrue);
    expect(cache.usedBytes, 30);
    cache.trim(const {});
    expect(cache.length, 0);
    expect(cache.usedBytes, 0);
  });
}
