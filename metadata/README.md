# App Store metadata

Per-locale App Store metadata in the format of the `asc` CLI, pulled from App Store Connect for 1.0.1:

- `app-info/<locale>.json`: name and subtitle (30 characters each).
- `version/<version>/<locale>.json`: keywords (100 characters), description, promotional text, what's new.

`version/1.0.2` differs from what is live in 1.0.1 only in the en-US keywords: `add` and `text` gave no top-200 position for any of the "text on video" searches tracked in RankLens, so they make room for `podcast`.

Apply once the 1.0.2 store version exists:

```bash
asc metadata validate --dir metadata
asc metadata plan --app 6843301688 --version 1.0.2 --dir metadata
asc metadata apply --app 6843301688 --version 1.0.2 --dir metadata --confirm
```
