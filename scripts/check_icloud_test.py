import copy
import datetime
import pathlib
import plistlib
import unittest

from check_icloud import problems

TEAM, BUNDLE = "ABCDE12345", "io.example.app"
NOW = datetime.datetime(2027, 1, 2)
FILE = pathlib.Path(__file__).parent.parent / "Resources/Ehki.iCloud.entitlements"
PLAIN = {"com.apple.security.device.audio-input": True}


def rights():
    text = FILE.read_text().replace("$(TEAM)", TEAM).replace("$(BUNDLE)", BUNDLE)
    return plistlib.loads(text.encode())


def profile(**changes):
    return {
        "Name": "Example", "TeamIdentifier": [TEAM], "ProvisionsAllDevices": True, "Platform": ["OSX"], "DeveloperCertificates": [b"mine"],
        "ExpirationDate": NOW + datetime.timedelta(days=6000),
        "Entitlements": {
            "com.apple.application-identifier": f"{TEAM}.{BUNDLE}", "com.apple.developer.team-identifier": TEAM,
            "com.apple.developer.aps-environment": "production", "com.apple.developer.icloud-services": "*",
            "com.apple.developer.icloud-container-environment": ["Development", "Production"],
            "com.apple.developer.icloud-container-identifiers": [f"iCloud.{BUNDLE}"], "keychain-access-groups": [f"{TEAM}.*"],
        },
        **changes,
    }


def found(rights, profile, certificate=b"mine"):
    return problems(rights, profile, BUNDLE, TEAM, certificate, NOW)


class CheckICloudTest(unittest.TestCase):
    def test_a_matching_pair_passes(self):
        self.assertEqual(found(rights(), profile()), [])

    def test_a_plain_build_passes_without_a_profile(self):
        self.assertEqual(found(PLAIN, None), [])

    def test_rights_without_a_profile_are_refused(self):
        self.assertTrue(found(rights(), None))

    def test_a_profile_without_rights_is_refused(self):
        self.assertTrue(found(PLAIN, profile()))

    def test_every_right_must_be_in_the_profile(self):
        for key in profile()["Entitlements"]:
            short = copy.deepcopy(profile())
            del short["Entitlements"][key]
            self.assertTrue(any(key in line for line in found(rights(), short)), key)

    def test_every_right_must_be_claimed(self):
        for key in profile()["Entitlements"]:
            short = rights()
            del short[key]
            self.assertTrue(any(key in line for line in found(short, profile())), key)

    def test_values_outside_the_profile_are_refused(self):
        for key, value in {
            "com.apple.developer.icloud-container-identifiers": ["iCloud.io.example.other"], "keychain-access-groups": ["ZZZZZ12345.*"],
            "com.apple.developer.icloud-container-environment": "Development", "com.apple.developer.aps-environment": "development",
        }.items():
            other = copy.deepcopy(profile())
            other["Entitlements"][key] = value
            self.assertTrue(any(key in line for line in found(rights(), other)), key)

    def test_a_debug_right_is_refused(self):
        self.assertTrue(found({**rights(), "com.apple.developer.something": True}, profile()))

    def test_the_wrong_profile_is_refused(self):
        for changes in (
            {"TeamIdentifier": ["ZZZZZ12345"]}, {"ProvisionsAllDevices": False}, {"Platform": ["iOS"]}, {"DeveloperCertificates": [b"other"]},
            {"ExpirationDate": NOW + datetime.timedelta(days=100)},
        ):
            self.assertEqual(len(found(rights(), profile(**changes))), 1, changes)
        self.assertEqual(len(found(rights(), profile(), certificate=b"")), 1)


if __name__ == "__main__":
    unittest.main()
