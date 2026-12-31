"""Tests for gen_page_blocks.py: a page's blocks stand once in the core and both phones draw every one."""
import unittest

import gen_page_blocks as g

CORE = """/// A page.
public enum TryPageBlock: String, CaseIterable, Sendable {
    case header, week // a remark, with a comma
    case actions
}
"""
SWIFT = """ForEach(TryPageBlock.allCases, id: \\.self) { block($0) }
func block(_ block: TryPageBlock) -> some View {
    switch block {
    case .header: Text("a")
    case .week: switch kind { case .a: A()
        default: B() }
    case .actions: C()
    }
}
"""
KOTLIN = """TryPageBlock.entries.forEach { block ->
    when (block) {
        TryPageBlock.Header -> { when (kind) { "a" -> A(); else -> B() } }
        TryPageBlock.Week -> { }
        TryPageBlock.Actions -> C()
    }
}
"""


class PageBlockTests(unittest.TestCase):
    def test_cases_keep_their_order(self):
        self.assertEqual(g.pages(CORE), [("TryPageBlock", "A page.", ["header", "week", "actions"])])
        kotlin = g.kotlin(g.pages(CORE))
        self.assertIn('    Header("header"),\n    Week("week"),\n    Actions("actions");', kotlin)

    def test_a_choice_inside_a_block_may_have_a_default(self):
        self.assertEqual(g.problems("TryPageBlock", {"a": SWIFT}, {"b": KOTLIN}), [])

    def test_a_default_over_the_blocks_is_refused_on_either_phone(self):
        swift = SWIFT.replace("    case .actions: C()", "    default: C()")
        kotlin = KOTLIN.replace("TryPageBlock.Actions -> C()", "else -> C()")
        self.assertEqual(len(g.problems("TryPageBlock", {"a": swift}, {"b": KOTLIN})), 1)
        self.assertEqual(len(g.problems("TryPageBlock", {"a": SWIFT}, {"b": kotlin})), 1)

    def test_a_page_in_the_wearers_order_switches_over_the_stored_name(self):
        swift = "switch TryPageBlock(rawValue: section) {\ncase .header?: A()\ncase nil: B()\n}"
        kotlin = "when (TryPageBlock.of(section)) {\n    TryPageBlock.Header -> A()\n    null -> {}\n}"
        self.assertEqual(g.problems("TryPageBlock", {"a": swift}, {"b": kotlin}), [])
        self.assertEqual(len(g.problems("TryPageBlock", {"a": swift.replace("case nil", "default")},
                                        {"b": kotlin.replace("null ->", "else ->")})), 2)

    def test_a_switch_called_by_hand_for_single_blocks_is_refused(self):
        swift = SWIFT.replace("ForEach(TryPageBlock.allCases, id: \\.self) { block($0) }", "block(.header); block(.week)")
        kotlin = KOTLIN.replace("TryPageBlock.entries.forEach { block ->", "Block(TryPageBlock.Header); Block(TryPageBlock.Week)\nfun Block(block: TryPageBlock) {")
        self.assertNotEqual(swift, SWIFT)
        self.assertEqual(len(g.problems("TryPageBlock", {"a": swift}, {"b": KOTLIN})), 1)
        self.assertGreater(len(g.problems("TryPageBlock", {"a": SWIFT}, {"b": kotlin})), 0)

    def test_a_page_nobody_walks_is_named(self):
        self.assertEqual(len(g.problems("TryPageBlock", {"a": SWIFT}, {})), 1)

    def test_the_repository_is_in_step(self):
        self.assertEqual(g.main(["--check"]), 0)


if __name__ == "__main__":
    unittest.main()
