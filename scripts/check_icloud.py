import datetime
import hashlib
import pathlib
import plistlib
import subprocess
import sys
import tempfile

CLOUD = "com.apple.developer.icloud-services"
CONTAINERS = "com.apple.developer.icloud-container-identifiers"
ENVIRONMENT = "com.apple.developer.icloud-container-environment"
PUSH = "com.apple.developer.aps-environment"
GROUPS = "keychain-access-groups"
APP = "com.apple.application-identifier"
TEAM = "com.apple.developer.team-identifier"
FREE = ("com.apple.security.",)


def many(value):
    return value if isinstance(value, list) else [value]


def covers(allowed, wanted):
    if isinstance(allowed, str) and isinstance(wanted, str) and allowed.endswith("*"):
        return wanted.startswith(allowed[:-1])
    return type(allowed) is type(wanted) and allowed == wanted


def missing(rights, allowed):
    for key, wanted in sorted(rights.items()):
        if key.startswith(FREE):
            continue
        if key not in allowed:
            yield f"the profile does not allow {key}"
            continue
        for value in many(wanted):
            if not any(covers(one, value) for one in many(allowed[key])):
                yield f"the profile does not allow {key} = {value}"


def problems(rights, profile, bundle, team, certificate, now):
    claimed = [key for key in rights if not key.startswith(FREE)]
    if profile is None:
        return [f"it claims {key} but holds no profile, so macOS would not open it" for key in claimed]
    if not claimed:
        return ["it holds a profile but claims nothing from it"]
    found = []
    expected = {
        APP: f"{team}.{bundle}", TEAM: team, CLOUD: ["CloudKit"], CONTAINERS: [f"iCloud.{bundle}"], ENVIRONMENT: "Production", PUSH: "production",
        GROUPS: [f"{team}.{bundle}"],
    }
    found += [f"{key} is {rights.get(key)!r}, not {value!r}" for key, value in expected.items() if rights.get(key) != value]
    found += [f"{key} is not expected" for key in claimed if key not in expected]
    found += missing(rights, profile.get("Entitlements", {}))
    if profile.get("TeamIdentifier") != [team]:
        found.append("the profile belongs to another team")
    if profile.get("ProvisionsAllDevices") is not True:
        found.append("the profile is not a Developer ID one, so it works only on listed Macs")
    if "OSX" not in profile.get("Platform", []):
        found.append("the profile is not for the Mac")
    if profile.get("ExpirationDate", now) < now + datetime.timedelta(days=365):
        found.append("the profile ends in less than a year, and Ehki would stop opening then")
    if certificate not in profile.get("DeveloperCertificates", []):
        found.append("the profile was not made for the certificate that signed it")
    return found


def output(*command):
    return subprocess.run(command, check=True, capture_output=True).stdout


def decoded(path):
    return plistlib.loads(output("security", "cms", "-D", "-i", str(path)))


def signer(app):
    with tempfile.TemporaryDirectory() as folder:
        subprocess.run(["codesign", "-d", f"--extract-certificates={folder}/c", str(app)], check=True, capture_output=True)
        first = pathlib.Path(folder, "c0")
        return first.read_bytes() if first.exists() else b""


def main(app, team):
    app = pathlib.Path(app)
    rights = output("codesign", "-d", "--entitlements", "-", "--xml", str(app))
    rights = plistlib.loads(rights) if rights.strip() else {}
    path = app / "Contents/embedded.provisionprofile"
    profile = decoded(path) if path.exists() else None
    bundle = plistlib.loads((app / "Contents/Info.plist").read_bytes())["CFBundleIdentifier"]
    certificate = signer(app)
    found = problems(rights, profile, bundle, team, certificate, datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None))
    for problem in found:
        print(f"  {problem}", file=sys.stderr)
    if found:
        sys.exit("The iCloud rights and the profile do not match.")
    if profile is None:
        print("  ok  no iCloud in this build")
    else:
        print(f"  ok  iCloud, with {profile['Name']}, until {profile['ExpirationDate']:%Y-%m-%d}, for certificate {hashlib.sha1(certificate).hexdigest().upper()}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("Usage: scripts/check_icloud.py <app> <team>")
    main(sys.argv[1], sys.argv[2])
