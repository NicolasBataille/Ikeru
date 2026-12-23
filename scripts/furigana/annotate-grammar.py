#!/usr/bin/env python3
"""Annotate the grammar examples with furigana, with the rules of the sentences.

Writes ``grammar_points.examples_furigana``: a JSON array aligned with
``examples``, Japanese only — ``["私(わたし)は学生(がくせい)です。", …]``. The
Japanese is the same in the English and French columns, so one annotation serves
both languages.

Tokeniser, corrections (``overrides.json``) and refusals are those of
``generate-furigana.py``: a kanji without a certain reading stops the run,
because a learner copies what is printed above it.

Usage:
    python3 scripts/furigana/annotate-grammar.py [--db PATH] [--check]

``--check`` prints every annotated sentence for review and writes nothing.
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import re
import sqlite3
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
SEPARATOR = " — "

_spec = importlib.util.spec_from_file_location("furigana", HERE / "generate-furigana.py")
furigana = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(furigana)


def japanese(line: str) -> str:
    return line.split(SEPARATOR, 1)[0]


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--db", type=Path, default=furigana.DEFAULT_DB)
    parser.add_argument("--check", action="store_true", help="print and verify without writing")
    args = parser.parse_args(argv)

    rules = json.loads(furigana.OVERRIDES.read_text(encoding="utf-8"))
    con = sqlite3.connect(args.db)
    rows = con.execute(
        "SELECT id, examples, examples_fr FROM grammar_points ORDER BY id"
    ).fetchall()

    sentences: list[str] = []
    for identifier, english, french in rows:
        lines = [japanese(line) for line in json.loads(english)]
        if lines != [japanese(line) for line in json.loads(french)]:
            raise SystemExit(f"point {identifier}: the two languages do not show the same Japanese")
        sentences += lines

    problems: list[str] = []
    annotated = [furigana.annotate(sentence, tokens, rules, problems)
                 for sentence, tokens in zip(sentences, furigana.tokenise(sentences), strict=True)]
    for source, result in zip(sentences, annotated):
        if re.sub(r"\([^)]*\)", "", result) != re.sub(r"\([^)]*\)", "", source):
            raise SystemExit(f"annotation altered the sentence:\n  {source}\n  {result}")
        for run in furigana.KANJI_RUN.finditer(result):
            if result[run.end():run.end() + 1] != "(":
                problems.append(f"{source}  |  {run.group()} without a reading")

    vocabulary = dict(con.execute(
        "SELECT word, reading FROM vocabulary WHERE TRIM(COALESCE(reading,''))!=''"))
    problems += furigana.verify_against_vocabulary(sentences, annotated, vocabulary)

    updates, cursor = [], 0
    for identifier, english, _ in rows:
        lines = annotated[cursor:cursor + len(json.loads(english))]
        cursor += len(lines)
        updates.append((json.dumps(lines, ensure_ascii=False), identifier))
        if args.check:
            print(identifier, *lines, sep="  ")

    print(f"{len(sentences)} sentences, {len(problems)} to settle")
    for problem in problems:
        print("   " + problem)
    if args.check:
        return 1 if problems else 0
    if problems:
        raise SystemExit("nothing written")

    if "examples_furigana" not in {row[1] for row in con.execute("PRAGMA table_info(grammar_points)")}:
        con.execute("ALTER TABLE grammar_points ADD COLUMN examples_furigana TEXT")
    con.executemany("UPDATE grammar_points SET examples_furigana=? WHERE id=?", updates)
    con.commit()
    con.close()
    print(f"written to {args.db}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
