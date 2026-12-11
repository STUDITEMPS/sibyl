/// A stack holding at most [capacity] elements.
///
/// Documented: a push at capacity throws [StateError] and leaves the stack
/// unchanged. Planted bug: it silently drops the oldest element instead.
class BoundedStack(final int capacity) {
  final List<int> _items = [];

  List<int> get items => List.unmodifiable(_items);

  void push(int value) {
    if (_items.length == capacity) {
      _items.removeAt(0); // planted bug: should throw StateError('full')
    }
    _items.add(value);
  }

  int pop() {
    if (_items.isEmpty) throw StateError('empty');
    return _items.removeLast();
  }
}
