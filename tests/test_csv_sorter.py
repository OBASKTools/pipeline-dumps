"""Tests for scripts/csv_sorter.py. Run: python3 -m unittest discover tests"""
import csv
import io
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "scripts"))
import csv_sorter  # noqa: E402


def parse(data: bytes) -> list[list[str]]:
    return list(csv.reader(io.StringIO(data.decode("utf-8"), newline="")))


class CsvSorterTest(unittest.TestCase):

    def test_orders_like_the_old_line_sort(self):
        data = b"h1,h2\nbbb,2\na,1\naa,1\nab,1\n"
        # byte length first, then bytes: what `awk length | sort -n` gave
        self.assertEqual(csv_sorter.sort_csv_bytes(data), b"h1,h2\na,1\naa,1\nab,1\nbbb,2\n")

    def test_multiline_record_stays_whole(self):
        data = (b'comment,start,end\n'
                b'"Figure depicts\nISC: Intestinal Stem Cell\nTA: Transit Amplifying Cells",s1,e1\n'
                b'"short",s2,e2\n')
        out = csv_sorter.sort_csv_bytes(data)
        rows = parse(out)
        self.assertEqual(rows[0], ["comment", "start", "end"])
        self.assertEqual(rows[1], ["short", "s2", "e2"])
        self.assertEqual(rows[2], ["Figure depicts\nISC: Intestinal Stem Cell\nTA: Transit Amplifying Cells", "s1", "e1"])
        self.assertTrue(all(len(r) == 3 for r in rows))

    def test_doubled_quotes_and_commas_inside_fields(self):
        data = b'c,s\n"say ""hi"",\nthen go",x\n"a",y\n'
        rows = parse(csv_sorter.sort_csv_bytes(data))
        self.assertEqual(rows[1:], [["a", "y"], ['say "hi",\nthen go', "x"]])

    def test_missing_final_newline_and_header_only(self):
        self.assertEqual(csv_sorter.sort_csv_bytes(b"h\nbb\na"), b"h\na\nbb\n")
        self.assertEqual(csv_sorter.sort_csv_bytes(b"h\n"), b"h\n")
        self.assertEqual(csv_sorter.sort_csv_bytes(b""), b"")

    def test_unbalanced_quotes_fail_loudly(self):
        with self.assertRaises(ValueError):
            csv_sorter.sort_csv_bytes(b'h\n"open,1\n')

    def test_main_sorts_only_relationship_files(self):
        with tempfile.TemporaryDirectory() as d:
            for name in ("relationship_x.csv", "nodes_x.csv"):
                with open(os.path.join(d, name), "wb") as f:
                    f.write(b"h\nbb\na\n")
            csv_sorter.main(d)
            with open(os.path.join(d, "relationship_x.csv"), "rb") as f:
                self.assertEqual(f.read(), b"h\na\nbb\n")
            with open(os.path.join(d, "nodes_x.csv"), "rb") as f:
                self.assertEqual(f.read(), b"h\nbb\na\n")
            self.assertEqual(sorted(os.listdir(d)), ["nodes_x.csv", "relationship_x.csv"])


if __name__ == "__main__":
    unittest.main()
