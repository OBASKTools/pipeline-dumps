#!/usr/bin/env python3
"""Sort the rows of relationship_*.csv files by length, keeping each CSV record whole.

The header stays first; the other records are ordered as the old
`awk '{ print length, $0 }' | sort -n | cut -d' ' -f2-` did: by byte length, then by
their bytes. The difference is what counts as a record: a quoted field may contain
newlines (neo4j2owl writes multi-line comments that way), so records are split at
newlines outside quotes, not at every newline. Sorting physical lines split such
records and made the file invalid CSV (issue #17).

Records are reordered as raw bytes and never re-quoted, so a file without multi-line
values comes out exactly as the old script wrote it.

Usage: csv_sorter.py [DIR]   (default: current directory)
"""
import glob
import os
import sys

QUOTE = ord('"')
NEWLINE = ord("\n")


def split_records(data: bytes) -> list[bytes]:
    """Split CSV bytes into records (without their trailing newline).

    A doubled quote ("") inside a quoted field toggles the state twice, so it needs no
    special handling. A final record without a trailing newline is kept.
    """
    records = []
    start = 0
    in_quotes = False
    for i, byte in enumerate(data):
        if byte == QUOTE:
            in_quotes = not in_quotes
        elif byte == NEWLINE and not in_quotes:
            records.append(data[start:i])
            start = i + 1
    if start < len(data):
        records.append(data[start:])
    if in_quotes:
        raise ValueError("unbalanced quotes: the last record never closes its quoted field")
    return records


def sort_csv_bytes(data: bytes) -> bytes:
    records = split_records(data)
    if not records:
        return data
    header, body = records[0], records[1:]
    body.sort(key=lambda r: (len(r), r))
    return b"".join(r + b"\n" for r in [header] + body)


def sort_file(path: str) -> None:
    with open(path, "rb") as f:
        data = f.read()
    try:
        out = sort_csv_bytes(data)
    except ValueError as e:
        raise ValueError(f"{path}: {e}") from None
    tmp = path + ".tmp"
    with open(tmp, "wb") as f:
        f.write(out)
    os.replace(tmp, path)


def main(directory: str = ".") -> None:
    for path in sorted(glob.glob(os.path.join(directory, "relationship_*.csv"))):
        sort_file(path)


if __name__ == "__main__":
    main(*sys.argv[1:2])
