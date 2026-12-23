#!/usr/bin/env python3
"""Uploads a release to Google Play via the Google Play Developer API. Called by google-play.sh.

Uses only the Python standard library. The service account's JWT is signed with the openssl command line tool.

All changes are made in one "edit", which Google Play applies at once when it is committed:
  1. uploads the app bundle, unless a bundle with this versionCode is uploaded already (then the release is only
     assigned to the track, e.g. to move a tested build from closed testing to production)
  2. sets the release on the track (with release notes and the rollout percentage)
  3. with --listing: replaces title, descriptions, graphics and screenshots of the en-US store listing
  4. validates the edit and commits it (or, with --dry-run, only validates it and discards it)

API reference: https://developers.google.com/android-publisher/api-ref/rest
"""

import argparse
import base64
import json
import os
import struct
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

API = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications"
UPLOAD_API = "https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications"
TOKEN_URL = "https://oauth2.googleapis.com/token"
SCOPE = "https://www.googleapis.com/auth/androidpublisher"
LANGUAGE = "en-US"

# Google Play's rules for store graphics: (folder or file, image type, min count, max count, exact size)
GRAPHICS = [
    ("icon-512.png", "icon", 1, 1, (512, 512)),
    ("feature-graphic.png", "featureGraphic", 1, 1, (1024, 500)),
    ("screenshots/phone", "phoneScreenshots", 2, 8, None),
    ("screenshots/tablet-7", "sevenInchScreenshots", 0, 8, None),
    ("screenshots/tablet-10", "tenInchScreenshots", 0, 8, None),
]
MAX_IMAGE_BYTES = 8 * 1024 * 1024


def fail(message):
    sys.exit(f"Error: {message}")


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def access_token(credentials_file):
    with open(credentials_file, encoding="utf-8") as f:
        credentials = json.load(f)
    if credentials.get("type") != "service_account":
        fail(f"{credentials_file} is not the JSON key of a service account.")

    now = int(time.time())
    header = b64url(json.dumps({"alg": "RS256", "typ": "JWT"}).encode())
    claims = b64url(json.dumps({
        "iss": credentials["client_email"],
        "scope": SCOPE,
        "aud": TOKEN_URL,
        "iat": now,
        "exp": now + 3600,
    }).encode())
    unsigned = f"{header}.{claims}".encode()

    with tempfile.NamedTemporaryFile("w", suffix=".pem", delete=False) as key_file:
        os.chmod(key_file.name, 0o600)
        key_file.write(credentials["private_key"])
    try:
        signing = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", key_file.name],
            input=unsigned, capture_output=True,
        )
        if signing.returncode != 0:
            fail(f"could not sign with the private key of {credentials_file}: {signing.stderr.decode().strip()}")
        signature = signing.stdout
    finally:
        os.unlink(key_file.name)

    body = urllib.parse.urlencode({
        "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
        "assertion": f"{unsigned.decode()}.{b64url(signature)}",
    }).encode()
    try:
        with urllib.request.urlopen(urllib.request.Request(TOKEN_URL, data=body), timeout=60) as response:
            return json.load(response)["access_token"]
    except urllib.error.HTTPError as error:
        fail(f"Google refused the service account {credentials['client_email']}: {error.read().decode(errors='replace')}")


class PlayApi:
    def __init__(self, token, package):
        self.token = token
        self.package = package
        self.edit = None

    def request(self, method, path, body=None, data=None, content_type=None, upload=False):
        url = f"{UPLOAD_API if upload else API}/{self.package}{path}"
        if upload:
            url += "?uploadType=media"
        headers = {"Authorization": f"Bearer {self.token}"}
        if body is not None:
            data = json.dumps(body).encode()
            content_type = "application/json"
        if content_type:
            headers["Content-Type"] = content_type
        request = urllib.request.Request(url, data=data, method=method, headers=headers)
        try:
            with urllib.request.urlopen(request, timeout=1800) as response:
                text = response.read().decode()
                return json.loads(text) if text else {}
        except urllib.error.HTTPError as error:
            details = error.read().decode(errors="replace")
            try:
                details = json.loads(details)["error"]["message"]
            except (ValueError, KeyError, TypeError):
                pass
            raise ApiError(f"{method} {path}: {error.code} {details}") from None

    def edit_path(self, path=""):
        return f"/edits/{self.edit}{path}"


class ApiError(Exception):
    pass


def png_size(path):
    with open(path, "rb") as f:
        head = f.read(24)
    if head[:8] != b"\x89PNG\r\n\x1a\n":
        fail(f"{path} is not a PNG file.")
    return struct.unpack(">II", head[16:24])


def collect_graphics(graphics_dir):
    """Returns [(image type, [files])] after checking Google Play's rules."""
    result = []
    for name, image_type, min_count, max_count, exact_size in GRAPHICS:
        path = os.path.join(graphics_dir, name)
        if name.endswith(".png"):
            files = [path] if os.path.isfile(path) else []
        else:
            files = sorted(
                os.path.join(path, f) for f in os.listdir(path) if f.lower().endswith(".png")
            ) if os.path.isdir(path) else []
        if not min_count <= len(files) <= max_count:
            fail(f"{path}: Google Play needs {min_count} to {max_count} PNG files for {image_type}, found {len(files)}.")
        for file in files:
            width, height = png_size(file)
            if os.path.getsize(file) > MAX_IMAGE_BYTES:
                fail(f"{file} is larger than 8 MB.")
            if exact_size:
                if (width, height) != exact_size:
                    fail(f"{file} is {width}x{height}, but has to be {exact_size[0]}x{exact_size[1]}.")
            else:
                if min(width, height) < 320 or max(width, height) > 3840:
                    fail(f"{file} is {width}x{height}, each side has to be between 320 and 3840 pixels.")
                if max(width, height) > 2 * min(width, height):
                    fail(f"{file} is {width}x{height}: the long side may be at most twice the short side.")
        result.append((image_type, files))
    return result


def read_text(path, max_length):
    with open(path, encoding="utf-8") as f:
        text = f.read().strip()
    if not text:
        fail(f"{path} is empty.")
    if len(text) > max_length:
        fail(f"{path} has {len(text)} characters, Google Play allows at most {max_length}.")
    return text


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--credentials", required=True, help="JSON key of the service account")
    parser.add_argument("--package", required=True)
    parser.add_argument("--bundle", help=".aab file (can be left out if this versionCode is uploaded already)")
    parser.add_argument("--version-code", required=True, type=int)
    parser.add_argument("--version-name", required=True)
    parser.add_argument("--track", required=True, help="internal, alpha (closed testing), beta (open testing), production or a custom track")
    parser.add_argument("--rollout", type=float, default=100, help="percentage of users (production and open testing)")
    parser.add_argument("--draft", action="store_true", help="create the release as draft (needed while the app itself is a draft)")
    parser.add_argument("--notes", help="file with the release notes (max 500 characters)")
    parser.add_argument("--listing", help="fastlane listing folder (title.txt, short_description.txt, full_description.txt)")
    parser.add_argument("--graphics", help="folder with icon-512.png, feature-graphic.png and screenshots/{phone,tablet-7,tablet-10}")
    parser.add_argument("--dry-run", action="store_true", help="validate the edit, but do not commit it")
    args = parser.parse_args()

    if not 0 < args.rollout <= 100:
        fail("--rollout has to be between 0 (exclusive) and 100.")

    # Check everything locally before talking to Google Play
    notes = read_text(args.notes, 500) if args.notes else None
    listing = graphics = None
    if args.listing:
        listing = {
            "language": LANGUAGE,
            "title": read_text(os.path.join(args.listing, "title.txt"), 30),
            "shortDescription": read_text(os.path.join(args.listing, "short_description.txt"), 80),
            "fullDescription": read_text(os.path.join(args.listing, "full_description.txt"), 4000),
        }
        graphics = collect_graphics(args.graphics)

    api = PlayApi(access_token(args.credentials), args.package)
    api.edit = api.request("POST", "/edits", body={})["id"]
    try:
        uploaded = {b["versionCode"] for b in api.request("GET", api.edit_path("/bundles")).get("bundles", [])}
        if args.version_code in uploaded:
            print(f"--> versionCode {args.version_code} is uploaded already, assigning it to {args.track}")
        elif not args.bundle:
            raise ApiError(f"versionCode {args.version_code} is not on Google Play yet, so its .aab file is needed.")
        else:
            size = os.path.getsize(args.bundle) // (1024 * 1024)
            print(f"--> Uploading {os.path.basename(args.bundle)} ({size} MB)...")
            with open(args.bundle, "rb") as f:
                bundle = api.request("POST", api.edit_path("/bundles"), data=f.read(),
                                     content_type="application/octet-stream", upload=True)
            if bundle["versionCode"] != args.version_code:
                fail(f"the bundle has versionCode {bundle['versionCode']}, expected {args.version_code}.")

        release = {"name": args.version_name, "versionCodes": [str(args.version_code)]}
        if args.draft:
            release["status"] = "draft"
        elif args.rollout < 100:
            release["status"] = "inProgress"
            release["userFraction"] = args.rollout / 100
        else:
            release["status"] = "completed"
        if notes:
            release["releaseNotes"] = [{"language": LANGUAGE, "text": notes}]
        print(f"--> Setting release {args.version_name} on track {args.track} ({release['status']}"
              f"{f', {args.rollout:g}%' if 'userFraction' in release else ''})...")
        api.request("PUT", api.edit_path(f"/tracks/{args.track}"), body={"track": args.track, "releases": [release]})

        if listing:
            print(f"--> Updating the {LANGUAGE} store listing...")
            api.request("PUT", api.edit_path(f"/listings/{LANGUAGE}"), body=listing)
            for image_type, files in graphics:
                api.request("DELETE", api.edit_path(f"/listings/{LANGUAGE}/{image_type}"))
                for file in files:
                    print(f"    {image_type}: {os.path.basename(file)}")
                    with open(file, "rb") as f:
                        api.request("POST", api.edit_path(f"/listings/{LANGUAGE}/{image_type}"), data=f.read(),
                                    content_type="image/png", upload=True)

        print("--> Validating...")
        api.request("POST", api.edit_path(":validate"))
        if args.dry_run:
            api.request("DELETE", api.edit_path())
            print("--> Dry run: the changes are valid, but were discarded.")
        else:
            print("--> Committing...")
            api.request("POST", api.edit_path(":commit"))
    except ApiError as error:
        try:
            api.request("DELETE", api.edit_path())
        except ApiError:
            pass
        message = str(error)
        if "draft app" in message.lower():
            message += "\n       The app has not been published yet: use --draft until its first release is reviewed."
        fail(message)


if __name__ == "__main__":
    main()
