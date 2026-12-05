Cal rowing drawings should link to two more.

Other landscapes missing some.

http://localhost:4000/drawings/charcoal/ and http://localhost:4000/drawings/pen-ink/ are the same

`validate_galleries.py --check-membership` reports an artwork tagged with a
gallery but missing from that gallery's data file. The pre-commit hook and
CI do not run it, because two artworks fail it:

- `pencil-on-paper-with-white-gouache-highlights-8-x-10` is tagged
  `figure-anatomical` but `figure_anatomical.yml` does not list it.
- `university-house-uc-berkeley-pencil-study` is tagged `campus-drawings`
  but `campus_drawings.yml` does not list it.

Fix each by adding the slug to the data file or removing the tag, then add
`--check-membership` to `_scripts/pre-commit-hook.sh` and
`.github/workflows/jekyll.yml`.
