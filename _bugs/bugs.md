Cal rowing drawings should link to two more.

Other landscapes missing some.

http://localhost:4000/drawings/charcoal/ and http://localhost:4000/drawings/pen-ink/ are the same

`_config.yml` `description` is cut off mid-word ("charc") and ships as the
site-wide meta and Open Graph description.

`AGENTS.md` is published at `/AGENTS.md`: `_config.yml` `exclude` does not
list it.

`validate_galleries.py` checks only gallery data file to artwork. An artwork
tagged with a gallery in `galleries` but missing from that gallery's data
file is not reported.
