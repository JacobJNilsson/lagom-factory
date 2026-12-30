import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
# python3 -I leaves the script's folder off the import path.
sys.path.insert(0, HERE)

import prose_check


def messages(text, **kwargs):
    return [message for _, message in prose_check.check_text(text, **kwargs)]


class CheckText(unittest.TestCase):
    def test_clean_text_has_no_findings(self):
        self.assertEqual(prose_check.check_text("The job retries three times. Then it stops.\n"), [])

    def test_each_dash_and_mark_has_its_message(self):
        cases = [
            ("The job retries — then stops.", ["em dash, use a period or a comma"]),
            ("The job retries – then stops.", ["en dash, use a period or a comma"]),
            ("The job retries - then stops.", ["spaced hyphen used as a dash, use a period or a comma"]),
            ("The well-known job stops.", []),
            ("It retries; it stops.", ["semicolon, write two sentences"]),
            ("Set “mode to fast.", ["curly quote, use a straight quote"]),
            ("It works ✅", []),
        ]
        for text, want in cases:
            with self.subTest(text=text):
                got = messages(text)
                self.assertEqual(got, want)

    def test_an_indented_list_marker_is_not_a_dash(self):
        self.assertEqual(messages("Intro:\n  - First item.\n  - Second item."), [])

    def test_each_listed_word_asks_for_a_plainer_one(self):
        words = [
            "prior to", "Subsequently", "commence", "ascertain", "endeavor", "endeavour",
            "aforementioned", "seamless", "seamlessly", "robust", "holistic", "streamline",
            "cutting-edge", "deep dive", "going forward", "with regard to",
        ]
        for word in words:
            with self.subTest(word=word):
                got = messages(f"We say {word} here.")
                self.assertEqual(got, [f"a plain word is shorter: {word!r}"])

    def test_a_word_inside_another_word_does_not_match(self):
        self.assertEqual(messages("The robustness test passed."), [])

    def test_sentence_of_26_words_is_flagged_and_25_is_not(self):
        twenty_five = " ".join(["word"] * 25) + "."
        self.assertEqual(messages(twenty_five), [])
        self.assertEqual(len(messages(" ".join(["word"] * 26) + ".")), 1)

    def test_max_words_option_changes_the_limit(self):
        self.assertEqual(len(messages("one two three four.", max_words=3)), 1)

    def test_two_short_sentences_on_one_line_are_not_one_long_sentence(self):
        self.assertEqual(messages(" ".join(["word"] * 15 + ["end."] + ["word"] * 15 + ["end."])), [])

    def test_a_sentence_wrapped_over_lines_counts_as_one(self):
        wrapped = "\n".join(["word word word word word"] * 6) + "."
        self.assertEqual(len(messages(wrapped)), 1)

    def test_code_fence_and_inline_code_are_skipped(self):
        text = "Run `a; b` now.\n\n```\nx = 1; y = 2 — z\n```\n"
        self.assertEqual(prose_check.check_text(text), [])

    def test_list_items_are_separate_sentences(self):
        item = "- " + " ".join(["word"] * 15)
        self.assertEqual(messages("\n".join([item, item])), [])

    def test_table_cells_are_separate_sentences(self):
        cell = " ".join(["word"] * 15)
        table = f"| A | B |\n| --- | --- |\n| {cell} | {cell} |\n"
        self.assertEqual(messages(table), [])
        self.assertEqual(len(messages(f"| A |\n| --- |\n| {' '.join(['word'] * 26)} |\n")), 1)

    def test_finding_carries_the_line_number(self):
        found = prose_check.check_text("Fine.\n\nIt retries; it stops.\n")
        self.assertEqual(found[0][0], 3)


class CommandLine(unittest.TestCase):
    def run_script(self, text, *extra):
        with tempfile.NamedTemporaryFile("w", suffix=".md", delete=False) as handle:
            handle.write(text)
        self.addCleanup(os.unlink, handle.name)
        return subprocess.run(
            [sys.executable, os.path.join(HERE, "prose_check.py"), *extra, handle.name],
            capture_output=True, text=True,
        )

    def test_exit_0_on_clean_text(self):
        self.assertEqual(self.run_script("It works.\n").returncode, 0)

    def test_exit_1_and_a_location_on_findings(self):
        done = self.run_script("It works; it stays.\n")
        self.assertEqual(done.returncode, 1)
        self.assertIn(":1: semicolon, write two sentences", done.stdout)

    def test_exit_2_on_a_missing_file(self):
        done = subprocess.run([sys.executable, os.path.join(HERE, "prose_check.py"), "/no/such/file"], capture_output=True, text=True)
        self.assertEqual(done.returncode, 2)

    def test_exit_2_without_arguments(self):
        done = subprocess.run([sys.executable, os.path.join(HERE, "prose_check.py")], capture_output=True, text=True)
        self.assertEqual(done.returncode, 2)


if __name__ == "__main__":
    unittest.main()