# tools/ankiweb

Narzędzia do weryfikacji nieoficjalnego API AnkiWeb (faza 1). Nie są częścią aplikacji.

| Plik | Co |
|---|---|
| `anki.py` | CLI AnkiWeb z [htlin222/ankiweb-add-card](https://github.com/htlin222/ankiweb-add-card) @ `49b6894` (MIT, `LICENSE-anki.py`), bez zmian |
| `probe.py` | Skrypt testowy: `read` (tylko odczyt) i `write <typ notatki>` (tylko talia `_tmp_test`, usuwana na końcu) |
| `.env` | Dane logowania — **tworzy użytkownik, nigdy nie commitować** (gitignored) |

`.env`:
```dotenv
ANKI_USERID=twoj@email
ANKI_PASSWORD=twoje-haslo
```

Uruchomienie:
```bash
cd tools/ankiweb
python3 probe.py read
python3 probe.py write language
```
