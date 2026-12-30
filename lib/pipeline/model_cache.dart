import 'dart:collection';

/// A least-recently-used cache of loaded models with a byte budget.
///
/// Each entry has a size (the sum of its model files). Loading an entry that
/// does not fit evicts the least recently used entries first, disposing
/// them. A single entry is always allowed, even when it alone exceeds the
/// budget.
///
/// A model returned by [obtain] must not be used after another call to
/// [obtain] that could evict it, unless the caller obtains it again first.
class ModelCache {
  /// Creates a cache that keeps at most [budgetBytes] of models loaded.
  ModelCache(this.budgetBytes);

  /// The most bytes the cache keeps loaded (a single entry may exceed it).
  ///
  /// Lowering it evicts nothing at once: entries leave when the next model
  /// is loaded and does not fit.
  int budgetBytes;

  // Insertion order is recency order: the first entry is the least recently
  // used one.
  final LinkedHashMap<String, _Entry> _entries = LinkedHashMap();
  int _usedBytes = 0;

  /// Bytes currently held by loaded entries.
  int get usedBytes => _usedBytes;

  /// Number of loaded entries.
  int get length => _entries.length;

  /// Whether an entry for [key] is loaded.
  bool contains(String key) => _entries.containsKey(key);

  /// Returns the model stored under [key], loading it with [load] when it is
  /// not cached.
  ///
  /// [sizeBytes] is the memory the model takes once loaded and [dispose]
  /// releases it when it is evicted. The entry becomes the most recently
  /// used one. When [load] throws, nothing is cached and the exception
  /// propagates (entries evicted to make room stay evicted).
  T obtain<T extends Object>(
    String key,
    int sizeBytes,
    T Function() load,
    void Function(T) dispose,
  ) {
    final existing = _entries.remove(key);
    if (existing != null) {
      final value = existing.value;
      if (value is T) {
        _entries[key] = existing;
        return value;
      }
      // Same key, different type: treat it as a stale entry.
      _usedBytes -= existing.sizeBytes;
      existing.dispose();
    }

    while (_entries.isNotEmpty && _usedBytes + sizeBytes > budgetBytes) {
      _removeOldest();
    }
    final value = load();
    _entries[key] = _Entry(value, sizeBytes, () => dispose(value));
    _usedBytes += sizeBytes;
    return value;
  }

  /// Disposes and removes the entry for [key], if any.
  void evict(String key) {
    final entry = _entries.remove(key);
    if (entry == null) return;
    _usedBytes -= entry.sizeBytes;
    entry.dispose();
  }

  /// The key of the entry used last; null when the cache is empty.
  String? get newest => _entries.isEmpty ? null : _entries.keys.last;

  /// Disposes and removes every entry but those of [keep], when the phone
  /// runs out of memory.
  void trim(Set<String> keep) {
    for (final key in [..._entries.keys]) {
      if (!keep.contains(key)) evict(key);
    }
  }

  /// Disposes and removes every entry.
  void clear() {
    while (_entries.isNotEmpty) {
      _removeOldest();
    }
  }

  void _removeOldest() {
    final key = _entries.keys.first;
    final entry = _entries.remove(key)!;
    _usedBytes -= entry.sizeBytes;
    entry.dispose();
  }
}

class _Entry {
  _Entry(this.value, this.sizeBytes, this.dispose);

  final Object value;
  final int sizeBytes;
  final void Function() dispose;
}
