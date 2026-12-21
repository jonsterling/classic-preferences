# Website

Two pages, the home page and the download page, built from:

- `text/en.toml` — all the text, one file per language
- `site.toml` — version number and links (download, Ko-fi, PayPal, Gumroad, GitHub Sponsors), shared by every language
- `pages/index.html`, `pages/download.html` — the markup of each page, with `{{placeholders}}` where the text goes
- `partials/` — pieces both pages share: menu bar, footer, “Pay what you like”, the dusk desert
- `style.css`, `script.js`, `images/`

`index.html` and `download/index.html` (and `<lang>/…` for translations) are generated. Don't edit them by hand.

## Changing the text

1. Edit `text/en.toml`.
2. Run `python3 build.py` (Python 3.11 or later, nothing to install).
3. Look at it through a local web server, so links like `download/` work:
   `python3 -m http.server` and open <http://localhost:8000/>.

## The download page

Every download button goes to `download/`. It starts the file in `site.toml` → `download_file` after three seconds,
has a “click here” link in case it doesn't, and shows the support options while people wait. `download_file` points
at `…/releases/latest/download/Preferences.dmg`, so each GitHub release needs a disk image with exactly that name.

## Adding a language

1. `cp text/en.toml text/de.toml`, translate the values and keep the keys. Set `language_name = "Deutsch"`.
2. Run `python3 build.py`. It writes `de/index.html` and `de/download/index.html`, adds links between the languages
   in the menu bar and footer, and tells search engines which page is which language.

The build stops with an error if the translation is missing a key, so a half-finished translation can't go live.
The screenshots are shared by all languages.

## Changing the layout

Edit the files in `pages/` and `partials/`:

- `{{section.key}}` inserts text from `text/<lang>.toml`; use `{{section.key|attr}}` inside an attribute
  (`alt`, `aria-label`, `data-caption`, …).
- `{{site.key}}` comes from `site.toml`; `{{page.…}}` is filled in by `build.py`.
- `{{> name}}` pastes in `partials/name.html`.
- Paths to files start with `{{page.root}}`, and links to the home page with `{{page.home}}`, so they work from
  every page and language folder.

The two desert landscapes are generated:
`python3 tools/land.py pages/index.html && python3 tools/land.py partials/land-dusk.html && python3 build.py`.

## Publishing

`./deploy.sh` runs `build.py` and copies the site to ben.terhech.de/classic with rsync, leaving out `pages/`,
`partials/`, `text/`, `site.toml`, `build.py` and `tools/`, which the server doesn't need. `./deploy.sh -n` shows what
would be copied. `base_url` in `site.toml` must match that address so link previews and the language links use full
URLs.
