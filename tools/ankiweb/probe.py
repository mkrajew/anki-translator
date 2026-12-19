#!/usr/bin/env python3
"""Phase 1 probe: verify the AnkiWeb /svc/ protocol before porting it to Swift.

Usage (from this directory, credentials in ./.env — see README.md):
    python3 probe.py read                 # login, decks, notetypes, fields, search behaviour
    python3 probe.py write <notetype>     # add notes to a throwaway deck `_tmp_test`, then remove it

`read` never modifies the account. `write` touches only the deck `_tmp_test`,
which it creates and always removes at the end.
Raw protobuf responses are saved as test fixtures in AnkiCore/Tests/AnkiCoreTests/Fixtures/.
"""
from __future__ import annotations

import sys
from collections import Counter
from pathlib import Path

import anki
from anki import ANKIUSER, ANKIWEB, AnkiError, AnkiWebClient, pb_decode, pb_string

TMP_DECK = "_tmp_test"
FIXTURES = Path(__file__).resolve().parents[2] / "AnkiCore/Tests/AnkiCoreTests/Fixtures"


class Recorder:
    """Wraps AnkiWebClient._svc to keep the last raw response per endpoint."""

    def __init__(self, client: AnkiWebClient) -> None:
        self.raw: dict[str, bytes] = {}
        original = client._svc

        def svc(base, path, body=b"", *, retry=True):
            data = original(base, path, body, retry=retry)
            self.raw[path] = data
            return data

        client._svc = svc

    def save(self, path: str, name: str) -> None:
        FIXTURES.mkdir(parents=True, exist_ok=True)
        (FIXTURES / name).write_bytes(self.raw[path])
        print(f"  fixture saved: {name} ({len(self.raw[path])} B)")


def search(client: AnkiWebClient, rec: Recorder, query: str) -> tuple[list, str]:
    raw = client._svc(ANKIWEB, "/svc/search/search", pb_string(1, query))
    d = pb_decode(raw)
    notes = [pb_decode(m) for m in d.get(1, [])]
    error = anki._as_str(d.get(2, [b""])[0])
    return [(n.get(1, [0])[0], anki._as_str(n.get(2, [b""])[0])) for n in notes], error


def read(client: AnkiWebClient, rec: Recorder) -> None:
    client.login()
    print("LOGIN: ok (both hosts)")

    info = client.get_info_for_adding()
    rec.save("/svc/editor/get-info-for-adding", "get-info-for-adding.bin")
    print(f"\nDECKS ({len(info['decks'])}):")
    for did, name in info["decks"]:
        print(f"  {did}\t{name}")
    print(f"\nNOTETYPES ({len(info['notetypes'])}):")
    for nid, name in info["notetypes"]:
        fields = client.get_notetype_fields(nid)
        print(f"  {nid}\t{name}\tfields={fields}")
    print(f"\ncurrent deck={info['current_deck_id']} notetype={info['current_notetype_id']}")

    print("\nSEARCH — notes per deck (a repeated round number suggests a result cap):")
    counts = {}
    for did, name in info["decks"]:
        notes, err = search(client, rec, f'deck:"{name}" -deck:"{name}::*"')
        counts[name] = len(notes)
        print(f"  {len(notes):6d}  {name}" + (f"  error={err!r}" if err else ""))
    total, err = search(client, rec, "deck:*")
    print(f"  {len(total):6d}  (all notes, deck:*)" + (f"  error={err!r}" if err else ""))
    common = Counter(c for c in counts.values() if c).most_common(3)
    print(f"  most common counts: {common}")

    sample_deck = max(counts, key=counts.get)
    notes, _ = search(client, rec, f'deck:"{sample_deck}"')
    print(f"\nJOINED_FIELDS format (deck {sample_deck!r}, first 3, repr):")
    for nid, joined in notes[:3]:
        print(f"  {nid}\t{joined!r}")
    if notes:
        ni = client.get_note_info(notes[0][0])
        print(f"  get-note-info of first: fields={ni['fields']} values={ni['values']!r} tags={ni['tags']!r}")

    print("\nSEARCH syntax checks:")
    for q in ['nc:test', "test*", '"deck:_definitely_missing_deck"', "deck:("]:
        res, err = search(client, rec, q)
        print(f"  {q!r:40} -> {len(res)} notes" + (f", error={err!r}" if err else ""))


def write(client: AnkiWebClient, rec: Recorder, notetype: str) -> None:
    client.login()
    info = client.get_info_for_adding()
    if any(name == TMP_DECK for _, name in info["decks"]):
        print(f"{TMP_DECK} already exists (leftover) — reusing and removing at the end")
    else:
        client.create_deck(TMP_DECK)
        print(f"created deck {TMP_DECK}")
    try:
        nt_id = client._resolve(notetype, info["notetypes"], "notetype")
        fields = client.get_notetype_fields(nt_id)
        rec.save("/svc/editor/get-notetype-fields", "get-notetype-fields.bin")
        print(f"notetype {notetype!r} id={nt_id} fields={fields}")

        cases = [("ёлка", "choinka"), ("Привет, как дела?", "Cześć, co słychać?"), ("ёлка", "choinka")]
        for i, (foreign, native) in enumerate(cases):
            values = [foreign, native] + [""] * (len(fields) - 2)
            try:
                client.add_card(TMP_DECK, nt_id, values[: len(fields)])
                print(f"  add #{i + 1} {foreign!r}: ok" + ("  (exact duplicate)" if i == 2 else ""))
            except AnkiError as e:
                print(f"  add #{i + 1} {foreign!r}: ERROR {e}")
        rec.save("/svc/editor/add-or-update", "add-or-update-response.bin")

        deck_q = f'deck:"{TMP_DECK}"'
        notes, _ = search(client, rec, deck_q)
        rec.save("/svc/search/search", "search-tmp-deck.bin")
        print(f"\nsearch {deck_q}: {len(notes)} notes")
        for nid, joined in notes:
            print(f"  {nid}\t{joined!r}")

        f0 = fields[0]
        checks = [
            f"{deck_q} ёлка", f"{deck_q} елка", f"{deck_q} nc:елка", f"{deck_q} ЁЛКА",
            f'{deck_q} "{f0}:ёлка"', f'{deck_q} "{f0}:ёл*"', f"{deck_q} choinka", f"{deck_q} привет*",
        ]
        print("\nsearch checks inside the test deck:")
        for q in checks:
            res, err = search(client, rec, q)
            print(f"  {q!r:55} -> {len(res)}" + (f", error={err!r}" if err else ""))
    finally:
        client.remove_deck(TMP_DECK)
        left = [n for _, n in client.get_info_for_adding()["decks"] if n == TMP_DECK]
        print(f"\nremoved deck {TMP_DECK}: {'OK' if not left else 'STILL PRESENT!'}")


def main() -> None:
    if len(sys.argv) < 2 or sys.argv[1] not in ("read", "write") or (sys.argv[1] == "write" and len(sys.argv) < 3):
        sys.exit(__doc__)
    client = AnkiWebClient()
    rec = Recorder(client)
    try:
        read(client, rec) if sys.argv[1] == "read" else write(client, rec, sys.argv[2])
    except AnkiError as e:
        sys.exit(f"error: {e}")


if __name__ == "__main__":
    main()
