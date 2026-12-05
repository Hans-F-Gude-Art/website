"""Tests for the gallery membership check in validate_galleries.py."""

from validate_galleries import check_membership, get_artwork_galleries


def test_artwork_listed_in_every_tagged_gallery_passes():
    artwork_galleries = {"sunset": ["landscapes-other", "still-lifes"]}
    gallery_slugs = {
        "landscapes-other": ["sunset"],
        "still-lifes": ["apples", "sunset"],
    }

    assert check_membership(artwork_galleries, gallery_slugs) == []


def test_artwork_missing_from_tagged_gallery_data_file_fails():
    artwork_galleries = {"sunset": ["landscapes-other", "still-lifes"]}
    gallery_slugs = {
        "landscapes-other": ["sunset"],
        "still-lifes": ["apples"],
    }

    assert check_membership(artwork_galleries, gallery_slugs) == [
        "_artworks/sunset.md: tagged for gallery 'still-lifes' "
        "but not listed in its data file"
    ]


def test_tag_naming_gallery_without_data_file_fails():
    artwork_galleries = {"sunset": ["no-such-gallery"]}

    assert check_membership(artwork_galleries, {}) == [
        "_artworks/sunset.md: tagged for gallery 'no-such-gallery', "
        "which has no data file"
    ]


def test_untagged_artwork_passes():
    assert check_membership({"sunset": []}, {"still-lifes": []}) == []


def test_tags_read_from_front_matter_feed_the_check(tmp_path):
    (tmp_path / "sunset.md").write_text(
        "---\n"
        "layout: artwork\n"
        "galleries:\n"
        "  - landscapes-other\n"
        "  - still-lifes\n"
        "mediums:\n"
        "  - oil\n"
        "---\n"
    )

    artwork_galleries = get_artwork_galleries(tmp_path)

    assert check_membership(artwork_galleries, {
        "landscapes-other": ["sunset"],
        "still-lifes": [],
    }) == [
        "_artworks/sunset.md: tagged for gallery 'still-lifes' "
        "but not listed in its data file"
    ]
