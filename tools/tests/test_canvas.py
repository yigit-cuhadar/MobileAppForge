import contextlib
import io
import os
import tempfile
import unittest

import canvas

PAGE = """<!doctype html>
<html lang="tr"><head><meta charset="utf-8"><title>T</title>
<style>.phone { color: red }</style></head><body>
<!-- <section data-row="ZZ9"> is only a comment -->
<section class="r" data-row="AB1"><h2>İki İSİM, hangisi?</h2><div class="cv-cols">
<div class="cv-col" data-option="Şimdi"><h3>Bugün</h3></div>
<div class="cv-col" data-option="A" data-rec><h3>Yeni</h3></div>
</div></section>
<section data-row="AB2"><h2>Soru?</h2>
<div data-option="A"></div><div data-rec data-option="B"></div><div>no option</div>
</section>
</body></html>
"""


def body(page):
    """[page] without the shared look and script, which name the attributes."""
    return canvas.BLOCK.sub("", page)


class Build(unittest.TestCase):
    def test_puts_the_look_before_the_pages_own_and_the_script_last(self):
        page = canvas.build(PAGE)
        self.assertLess(page.index("<style data-canvas>"), page.index(".phone {"))
        self.assertTrue(page.rstrip().endswith("</script>\n</body></html>"))
        self.assertEqual(body(page), PAGE)

    def test_building_again_changes_nothing(self):
        page = canvas.build(PAGE)
        self.assertEqual(canvas.build(page), page)

    def test_replaces_a_block_another_tool_wrote_out_again(self):
        page = canvas.build(PAGE)
        saved = page.replace(" data-canvas>", ' data-canvas="">')
        self.assertNotEqual(saved, page)
        self.assertEqual(canvas.build(saved), page)

    def test_refuses_a_page_with_a_wrong_row(self):
        for old, new, problem in (
            ('data-row="AB2"', "data-row", "row 2: its data-row is no code"),
            ('data-row="AB2"', 'data-row="Ab-2"', "Ab-2: its data-row is no code"),
            ('data-row="AB2"', 'data-row="AB1"', "AB1: used by two rows"),
            ('data-option="A" data-rec', 'data-option="A"', "AB1: 0 recommended"),
            ('<div data-option="A">', '<div data-option="A" data-rec>', "AB2: 2 recommended"),
            ('<div data-option="A">', "<div>", "AB2: fewer than two options"),
            ('<div data-option="A">', '<div data-option="B">', "AB2: two options with one name"),
            ('<div data-option="A">', '<div data-option="A 1">', "AB2: option “A 1” is not one word"),
            ("<!--", '<i data-option="A"></i><!--', "line 4: an option before the first row"),
            ("</head>", "", "a </head> and a </body>"),
        ):
            with self.subTest(problem), self.assertRaises(canvas.CanvasError) as raised:
                canvas.build(PAGE.replace(old, new, 1))
            self.assertIn(problem, str(raised.exception))

    def test_refuses_a_page_without_rows(self):
        with self.assertRaisesRegex(canvas.CanvasError, "no row"):
            canvas.build("<html><head></head><body></body></html>")


class Pick(unittest.TestCase):
    def test_marks_the_options_and_the_notes(self):
        page = body(canvas.pick(PAGE, 'AB1 Şimdi · AB2 B "import & <file> too"'))
        self.assertIn('<div data-pick class="cv-col" data-option="Şimdi">', page)
        self.assertIn('<div data-pick data-rec data-option="B">', page)
        self.assertIn('<section data-note="import &amp; &lt;file&gt; too" data-row="AB2">', page)
        self.assertEqual(page.count("data-pick"), 2)

    def test_a_later_line_replaces_its_rows_and_leaves_the_others(self):
        page = canvas.pick(canvas.pick(PAGE, 'AB1 Şimdi "x > y" · AB2 B'), "AB1 A")
        self.assertEqual(page, canvas.pick(PAGE, "AB1 A · AB2 B"))

    def test_reads_a_pick_another_tool_wrote_out_again(self):
        page = body(canvas.pick(PAGE, "AB1 A · AB2 B")).replace("data-pick", 'data-pick=""')
        self.assertEqual(
            list(canvas._summary(page)),
            ["AB1: Şimdi, A (recommended) -> A", "AB2: A, B (recommended) -> B"],
        )
        self.assertEqual(canvas.pick(page, "AB1 Şimdi · AB2 B"), canvas.pick(PAGE, "AB1 Şimdi · AB2 B"))

    def test_a_note_alone_leaves_the_row_open(self):
        page = canvas.pick(canvas.pick(PAGE, "AB1 A"), 'AB1 "neither"')
        self.assertNotIn("data-pick", body(page))
        self.assertEqual(
            list(canvas._summary(page)),
            [
                "AB1: Şimdi, A (recommended) -> open and a note",
                "AB2: A, B (recommended) -> open",
            ],
        )

    def test_reads_a_line_typed_by_hand(self):
        rows = canvas._read(PAGE)
        expected = {"AB1": ("Şimdi", ""), "AB2": ("B", "iyi · güzel")}
        for line in (
            'AB1 Şimdi · AB2 B "iyi · güzel"',
            "ab1 şimdi, ab2 b “iyi · güzel”",
            "AB1 ŞİMDİ\nAB2 B ”iyi · güzel”\n",
            'AB1 Şimdi AB2 B "iyi · güzel"',
        ):
            with self.subTest(line):
                self.assertEqual(canvas.parse(line, rows), expected)

    def test_refuses_a_line_it_does_not_understand(self):
        for line, problem in (
            ("", "no answer"),
            ("AB3 A", "AB3: no such row"),
            ("AB1 C", "AB1: no option C, only Şimdi, A"),
            ("AB1", "AB1: neither an option nor a note"),
            ("AB1 A · AB1 A", "AB1: answered twice"),
            ("AB1 A · looks good", "not understood from here: looks good"),
            ('AB1 A "no end', "not understood"),
        ):
            with self.subTest(line), self.assertRaisesRegex(canvas.CanvasError, problem):
                canvas.pick(PAGE, line)


class Main(unittest.TestCase):
    def test_writes_the_page_only_when_all_is_right(self):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "page.html")
            with open(path, "w", encoding="utf-8", newline="") as file:
                file.write(PAGE.replace("\n", "\r\n"))
            with contextlib.redirect_stdout(io.StringIO()) as out:
                canvas.main(["build", path])
                canvas.main(["pick", path, "AB1 A"])
            self.assertIn("AB1: Şimdi, A (recommended) -> A\n", out.getvalue())
            with open(path, encoding="utf-8", newline="") as file:
                page = file.read()
            self.assertIn('<div data-pick class="cv-col" data-option="A" data-rec>', page)
            self.assertIn("</section>\r\n", page)
            with self.assertRaisesRegex(SystemExit, "is unchanged"):
                canvas.main(["pick", path, "AB9 A"])
            with open(path, encoding="utf-8", newline="") as file:
                self.assertEqual(file.read(), page)


if __name__ == "__main__":
    unittest.main()
