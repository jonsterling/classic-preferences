# Website

One page, built from:

- `text/en.toml` — all the text, one file per language
- `site.toml` — version number and links, shared by every language
- `template.html` — the markup, with `{{placeholders}}` where the text goes
- `style.css`, `script.js`, `images/`

`index.html` (and `<lang>/index.html` for translations) is generated. Don't edit it by hand.

## Changing the text

1. Edit `text/en.toml`.
2. Run `python3 build.py` (Python 3.11 or later, nothing to install).
3. Open `index.html`.

## Adding a language

1. `cp text/en.toml text/de.toml`, translate the values and keep the keys. Set `language_name = "Deutsch"`.
2. Run `python3 build.py`. It writes `de/index.html`, adds links between the languages in the menu bar and
   footer, and tells search engines which page is which language.

The build stops with an error if the translation is missing a key, so a half-finished translation can't go live.
The screenshots are shared by all languages.

## Changing the layout

Edit `template.html`:

- `{{section.key}}` inserts text from `text/<lang>.toml`; use `{{section.key|attr}}` inside an attribute
  (`alt`, `aria-label`, `data-caption`, …).
- `{{site.key}}` comes from `site.toml`; `{{page.…}}` is filled in by `build.py` (`lang`, `root`, …).
- Paths to files start with `{{page.root}}` so they also work from a language's subfolder.

The two desert landscapes are generated: `python3 tools/land.py template.html && python3 build.py`.

## Publishing

Upload the folder. `template.html`, `text/`, `site.toml`, `build.py` and `tools/` aren't needed on the server
(but don't hurt). Once you know the address, set `base_url` in `site.toml` so link previews and the language
links use full URLs.
