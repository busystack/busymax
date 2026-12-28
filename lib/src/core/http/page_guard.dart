/// One guard per traversal. Never include opaque tokens or URLs in errors.
final class PageGuard {
  final _visited = <Object?>{};

  void visit(Object? cursor) {
    if (!_visited.add(cursor)) {
      throw const FormatException('Cloud pagination repeated a page.');
    }
    if (_visited.length > 10000) {
      throw const FormatException('Cloud pagination exceeded the page limit.');
    }
  }
}
