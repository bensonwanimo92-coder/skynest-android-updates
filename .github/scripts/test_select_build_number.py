import unittest

from select_build_number import (
    parse_existing_artifact_numbers,
    parse_published_release_numbers,
    parse_shorebird_release_numbers,
    select_build_number,
)


class SelectBuildNumberTests(unittest.TestCase):
    def test_published_release_newer_than_fixed_floor_is_never_downgraded(self):
        selected = select_build_number(
            586,
            "v1.1.3+5538\nv1.1.2+9000\nv1.1.4+12000\n",
            "1009612  1.1.3+5538  android",
            "skynest-android-1.1.3-5533",
        )
        self.assertEqual(selected, 5539)

    def test_previous_integration_artifact_is_included(self):
        selected = select_build_number(
            588,
            "v1.1.3+5538\n",
            "1009612  1.1.3+5538  android",
            "skynest-android-1.1.3-5533\nskynest-android-1.1.3-5539",
        )
        self.assertEqual(selected, 5540)

    def test_shorebird_registry_maximum_is_included(self):
        selected = select_build_number(
            586,
            "v1.1.3+5538\n",
            "1.1.3+5538\n1.1.3+5544\n",
            "",
        )
        self.assertEqual(selected, 5545)

    def test_workflow_run_derived_candidate_is_included(self):
        selected = select_build_number(6000, "v1.1.3+5538\n", "1.1.3+5544", "")
        self.assertEqual(selected, 8001)

    def test_previous_production_floor_is_preserved_when_registries_are_empty(self):
        self.assertEqual(select_build_number(1, "", "", ""), 5533)

    def test_only_exact_app_version_release_tags_are_counted(self):
        self.assertEqual(
            parse_published_release_numbers(
                "v1.1.3+5538\nv1.1.4+9000\nv1.1.3+5538-rc1\nother-tag\n"
            ),
            {5538},
        )

    def test_shorebird_parser_ignores_other_app_versions(self):
        self.assertEqual(
            parse_shorebird_release_numbers(
                "1.1.3+5538 android\n1.1.4+9000 android\n"
            ),
            {5538},
        )

    def test_artifact_parser_ignores_other_artifacts(self):
        self.assertEqual(
            parse_existing_artifact_numbers(
                "skynest-android-1.1.3-5539\n"
                "skynest-worker-1.1.3-9000\n"
                "skynest-android-1.1.4-8000\n"
            ),
            {5539},
        )

    def test_negative_run_number_is_rejected(self):
        with self.assertRaises(ValueError):
            select_build_number(-1, "", "", "")


if __name__ == "__main__":
    unittest.main()
