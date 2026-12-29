/// The kinds of items a document holds. A newer app may add others; they are kept and joined.
abstract final class ItemType {
  static const list = 'list';
  static const task = 'task';
  static const step = 'step';
  static const category = 'category';
}

/// Fields of the list itself that only the owner's devices may write (ADRs 0007, 0008). The
/// names-only copy of the people is for display, never to decide who has access.
const ownerOnlyListFields = {'people'};
