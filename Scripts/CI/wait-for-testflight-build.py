#!/usr/bin/env python3
"""Wait for one exact, unexpired App Store Connect build to finish processing.

Optionally verify availability to one explicitly selected internal beta group.
This GET-only check never grants signing, runtime, or physical-device acceptance.
"""
from __future__ import annotations

import argparse
import json
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

import jwt

API_ROOT = "https://api.appstoreconnect.apple.com"
TERMINAL_STATES = {"VALID", "FAILED", "INVALID"}
INTERNAL_STATES = {
    "PROCESSING", "PROCESSING_EXCEPTION", "MISSING_EXPORT_COMPLIANCE",
    "READY_FOR_BETA_TESTING", "IN_BETA_TESTING", "EXPIRED",
    "IN_EXPORT_COMPLIANCE_REVIEW",
}
MAX_PAGES = 100


class VerificationError(RuntimeError):
    """The response cannot establish the requested build's identity or state."""


def require(condition: bool, message: str) -> None:
    if not condition:
        raise VerificationError(message)


def api_path(value: str) -> str:
    """Do not send ASC credentials to a pagination or redirect destination."""
    require(isinstance(value, str) and bool(value), "Malformed App Store Connect URL")
    parts = urllib.parse.urlsplit(value)
    if parts.scheme or parts.netloc:
        require(parts.scheme == "https" and parts.netloc == "api.appstoreconnect.apple.com",
                "Refusing an App Store Connect URL outside the API origin")
    require(parts.path.startswith("/v1/") and not parts.fragment,
            "Malformed App Store Connect API path")
    return parts.path + ("?" + parts.query if parts.query else "")


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise VerificationError("App Store Connect API unexpectedly redirected a request")


class Client:
    def __init__(self, key_path: Path, key_id: str, issuer_id: str) -> None:
        self.private_key = key_path.read_bytes()
        self.key_id = key_id
        self.issuer_id = issuer_id
        self.opener = urllib.request.build_opener(NoRedirect())

    def get(self, path: str) -> dict:
        path = api_path(path)
        now = int(time.time())
        token = jwt.encode(
            {"iss": self.issuer_id, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
            self.private_key, algorithm="ES256",
            headers={"kid": self.key_id, "typ": "JWT"},
        )
        request = urllib.request.Request(
            f"{API_ROOT}{path}", headers={"Authorization": f"Bearer {token}"}
        )
        with self.opener.open(request, timeout=45) as response:
            return json.load(response)


def pages(client: Client, path: str):
    seen = set()
    while path:
        path = api_path(path)
        require(path not in seen, "Cyclic App Store Connect pagination")
        require(len(seen) < MAX_PAGES, "App Store Connect pagination exceeded its bounded limit")
        seen.add(path)
        response = client.get(path)
        require(isinstance(response, dict) and isinstance(response.get("data"), list),
                "Malformed App Store Connect collection")
        require(isinstance(response.get("included", []), list),
                "Malformed App Store Connect included resources")
        links = response.get("links", {})
        require(isinstance(links, dict), "Malformed App Store Connect pagination links")
        yield response
        path = links.get("next")
        require(path is None or (isinstance(path, str) and bool(path)),
                "Malformed App Store Connect next link")


def resource(value: dict, kind: str) -> dict:
    require(isinstance(value, dict) and value.get("type") == kind
            and isinstance(value.get("id"), str) and bool(value["id"]),
            f"Malformed {kind} resource identity")
    return value


def attributes(value: dict) -> dict:
    result = value.get("attributes")
    require(isinstance(result, dict), "Malformed App Store Connect resource attributes")
    return result


def related_id(value: dict, relation: str, kind: str) -> str:
    relationships = value.get("relationships")
    require(isinstance(relationships, dict), "Missing App Store Connect relationships")
    relationship = relationships.get(relation)
    require(isinstance(relationship, dict), f"Missing {relation} relationship")
    return resource(relationship.get("data"), kind)["id"]


def internal_group_status(client: Client, result: dict, group_id: str,
                          *, require_group_build_relationship: bool = False) -> None:
    escaped_group = urllib.parse.quote(group_id, safe="")
    escaped_build = urllib.parse.quote(result["buildId"], safe="")
    query_string = urllib.parse.urlencode({
        "fields[betaGroups]": "name,isInternalGroup,hasAccessToAllBuilds,app",
        "include": "app", "fields[apps]": "bundleId",
    })
    response = client.get(f"/v1/betaGroups/{escaped_group}?{query_string}")
    require(isinstance(response, dict), "Malformed beta group response")
    group = resource(response.get("data"), "betaGroups")
    require(group["id"] == group_id, "Returned beta group differs from the requested group")
    require(related_id(group, "app", "apps") == result["appId"],
            "Requested internal group belongs to another app")
    group_attributes = attributes(group)
    require(group_attributes.get("isInternalGroup") is True,
            "Requested beta group is not an internal group")
    all_builds = group_attributes.get("hasAccessToAllBuilds")
    require(type(all_builds) is bool, "Internal group's all-build access flag is missing")

    detail_query = urllib.parse.urlencode({
        "fields[buildBetaDetails]": "internalBuildState,build",
        "include": "build", "fields[builds]": "version",
    })
    response = client.get(f"/v1/builds/{escaped_build}/buildBetaDetail?{detail_query}")
    require(isinstance(response, dict), "Malformed build beta detail response")
    detail = resource(response.get("data"), "buildBetaDetails")
    require(detail["id"] == result["buildBetaDetailId"],
            "Beta detail differs from the exact build's forward relationship")
    # ASC can return build.data=null here, even with include=build. The exact
    # build's forward buildBetaDetail linkage is authoritative; never infer an
    # ID from the build number or assume the two resources share an ID.
    relationships = detail.get("relationships", {})
    require(isinstance(relationships, dict), "Malformed beta detail relationships")
    reverse = relationships.get("build", {})
    require(isinstance(reverse, dict), "Malformed beta detail build relationship")
    if reverse.get("data") is not None:
        require(related_id(detail, "build", "builds") == result["buildId"],
                "Beta detail belongs to another build")
    state = attributes(detail).get("internalBuildState")
    require(state in INTERNAL_STATES, "Missing or unknown internal build state")
    result["internalBuildState"] = state
    require(state not in {"EXPIRED", "PROCESSING_EXCEPTION"},
            f"Internal build state is {state}")

    access = "ALL_BUILDS" if all_builds else "NOT_ASSIGNED"
    build_listed = None
    if not all_builds or require_group_build_relationship:
        ids = set()
        for response in pages(client, f"/v1/betaGroups/{escaped_group}/relationships/builds?limit=200"):
            for row in response["data"]:
                build_id = resource(row, "builds")["id"]
                require(build_id not in ids, "Duplicate build in internal group pagination")
                ids.add(build_id)
        build_listed = result["buildId"] in ids
        if build_listed and not all_builds:
            access = "EXPLICIT_BUILD"
    result["internalGroup"] = {
        "id": group["id"], "name": group_attributes.get("name"),
        "appId": result["appId"], "isInternalGroup": True,
        "hasAccessToAllBuilds": all_builds, "access": access,
    }
    if build_listed is not None:
        result["internalGroup"]["buildListed"] = build_listed
    eligible = access != "NOT_ASSIGNED"
    if require_group_build_relationship:
        eligible = eligible and build_listed is True
    result["verificationState"] = (
        "VERIFIED" if state == "IN_BETA_TESTING" and eligible
        else "WAITING_FOR_INTERNAL_GROUP"
    )


def query(client: Client, bundle_id: str, version: str, build_number: str,
          *, app_id: str | None = None, internal_group_id: str | None = None,
          require_group_build_relationship: bool = False) -> dict | None:
    if app_id is not None:
        require(isinstance(app_id, str) and bool(app_id.strip()),
                "Explicit App Store Connect app ID must not be empty")
        app_query = urllib.parse.urlencode({"fields[apps]": "name,bundleId"})
        response = client.get(f"/v1/apps/{urllib.parse.quote(app_id, safe='')}?{app_query}")
        require(isinstance(response, dict), "Malformed App Store Connect app response")
        app = resource(response.get("data"), "apps")
        require(app["id"] == app_id,
                "Returned app ID differs from the requested app")
        require(attributes(app).get("bundleId") == bundle_id,
                "Returned app bundle ID differs from the requested bundle")
    else:
        app_query = urllib.parse.urlencode({
            "filter[bundleId]": bundle_id, "fields[apps]": "name,bundleId", "limit": "200",
        })
        apps = []
        for response in pages(client, f"/v1/apps?{app_query}"):
            for row in response["data"]:
                app = resource(row, "apps")
                require(attributes(app).get("bundleId") == bundle_id,
                        "Returned app bundle ID differs from the requested bundle")
                apps.append(app)
        require(len(apps) == 1,
                f"Expected one App Store Connect app for {bundle_id}, found {len(apps)}")
        app = apps[0]

    build_query = urllib.parse.urlencode({
        "filter[app]": app["id"], "filter[version]": build_number,
        "fields[builds]": ("version,uploadedDate,processingState,expired,preReleaseVersion,app"
                           + (",buildBetaDetail" if internal_group_id else "")),
        "fields[preReleaseVersions]": "version,platform",
        "include": "preReleaseVersion,app" + (",buildBetaDetail" if internal_group_id else ""),
        "fields[apps]": "bundleId", "fields[buildBetaDetails]": "internalBuildState",
        "limit": "200",
    })
    matches = []
    seen_ids = set()
    for response in pages(client, f"/v1/builds?{build_query}"):
        prereleases = {}
        for row in response.get("included", []):
            if isinstance(row, dict) and row.get("type") == "buildBetaDetails":
                resource(row, "buildBetaDetails")
                continue
            if isinstance(row, dict) and row.get("type") == "apps":
                included_app = resource(row, "apps")
                require(included_app["id"] == app["id"]
                        and attributes(included_app).get("bundleId") == bundle_id,
                        "Included app identity differs from the requested app")
                continue
            item = resource(row, "preReleaseVersions")
            require(item["id"] not in prereleases, "Duplicate prerelease resource")
            prereleases[item["id"]] = attributes(item)
        for row in response["data"]:
            build = resource(row, "builds")
            require(build["id"] not in seen_ids, "Duplicate build in App Store Connect pagination")
            seen_ids.add(build["id"])
            build_attributes = attributes(build)
            require(build_attributes.get("version") == build_number,
                    "Returned build number differs from the requested number")
            require(related_id(build, "app", "apps") == app["id"],
                    "Returned build belongs to another app")
            prerelease_id = related_id(build, "preReleaseVersion", "preReleaseVersions")
            require(prerelease_id in prereleases, "Build has no included prerelease identity")
            prerelease = prereleases[prerelease_id]
            require(isinstance(prerelease.get("version"), str)
                    and isinstance(prerelease.get("platform"), str),
                    "Malformed prerelease version or platform")
            if prerelease["version"] != version or prerelease["platform"] != "IOS":
                continue
            state = build_attributes.get("processingState")
            require(state in TERMINAL_STATES | {"PROCESSING"}, "Missing or unknown processing state")
            result = {
                "appId": app["id"], "buildId": build["id"],
                "bundleId": attributes(app)["bundleId"], "version": prerelease["version"],
                "buildNumber": build_attributes["version"], "platform": prerelease["platform"],
                "processingState": state, "uploadedDate": build_attributes.get("uploadedDate"),
                "expired": build_attributes.get("expired"),
                "verificationScope": "INTERNAL_GROUP" if internal_group_id else "PROCESSING_ONLY",
                "verificationState": "PENDING", "physicalDeviceAcceptance": False,
            }
            if internal_group_id and state == "VALID":
                result["buildBetaDetailId"] = related_id(build, "buildBetaDetail", "buildBetaDetails")
            matches.append(result)
    require(len(matches) <= 1, "Multiple builds match the requested app/version/build/platform")
    if not matches:
        return None
    result = matches[0]
    if result["processingState"] == "VALID":
        require(result["expired"] is False, "Build is expired or its expiration flag is not false")
        result["verificationState"] = "VERIFIED"
        if internal_group_id:
            internal_group_status(client, result, internal_group_id,
                              require_group_build_relationship=require_group_build_relationship)
    return result


def write_result(path: Path, result: dict) -> None:
    receipt = {**result, "observedAt": datetime.now(timezone.utc).isoformat()}
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile("w", encoding="utf-8", dir=path.parent,
                                         prefix=path.name + ".", delete=False) as stream:
            temporary = Path(stream.name)
            stream.write(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
        temporary.replace(path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def failure(path: Path, result: dict, state: str, message: str, code: int = 1) -> int:
    result = {**result, "lastObservedProcessingState": result["processingState"],
              "processingState": state, "verificationState": "FAILED", "error": message}
    write_result(path, result)
    print(f"::error::{message}", flush=True)
    return code


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--key-path", type=Path, required=True)
    parser.add_argument("--key-id", required=True)
    parser.add_argument("--issuer-id", required=True)
    parser.add_argument("--bundle-id", required=True)
    parser.add_argument("--app-id",
                        help="Read this exact existing Apple app ID; its bundle ID is still required and verified")
    parser.add_argument("--version", required=True)
    parser.add_argument("--build-number", required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--internal-group-id",
                        help="Also require access for this exact internal beta group; GET-only")
    parser.add_argument("--require-group-build-relationship", action="store_true",
                        help="Require the exact build in the group build list, including all-builds groups")
    parser.add_argument("--timeout-seconds", type=int, default=5400)
    parser.add_argument("--interval-seconds", type=int, default=30)
    args = parser.parse_args()
    if args.timeout_seconds < 0 or args.interval_seconds < 0:
        parser.error("Timeout and interval must be nonnegative")
    if args.app_id is not None and not args.app_id.strip():
        parser.error("--app-id must not be empty")
    if args.internal_group_id is not None and not args.internal_group_id.strip():
        parser.error("--internal-group-id must not be empty")
    if args.require_group_build_relationship and args.internal_group_id is None:
        parser.error("--require-group-build-relationship requires --internal-group-id")
    last_result = {
        "bundleId": args.bundle_id, "version": args.version, "buildNumber": args.build_number,
        "processingState": "AWAITING_APPEARANCE", "verificationState": "PENDING",
        "verificationScope": "INTERNAL_GROUP" if args.internal_group_id else "PROCESSING_ONLY",
        "physicalDeviceAcceptance": False,
    }
    if args.internal_group_id:
        last_result["requestedInternalGroupId"] = args.internal_group_id
    # Replace any stale success before setup or the first network request.
    write_result(args.output, last_result)
    try:
        client = Client(args.key_path, args.key_id, args.issuer_id)
    except (OSError, ValueError, jwt.PyJWTError) as error:
        return failure(args.output, last_result, "SETUP_FAILURE",
                       f"App Store Connect client setup failed ({type(error).__name__})")
    deadline = time.monotonic() + args.timeout_seconds
    while True:
        try:
            observed = query(client, bundle_id=args.bundle_id, version=args.version,
                             build_number=args.build_number, app_id=args.app_id,
                             internal_group_id=args.internal_group_id,
                             require_group_build_relationship=args.require_group_build_relationship)
            if observed is not None:
                last_result = observed
                if args.internal_group_id:
                    last_result["requestedInternalGroupId"] = args.internal_group_id
                state = observed["processingState"]
                print(f"App Store Connect build {args.version} ({args.build_number}): "
                      f"{state}, {observed['verificationState']}", flush=True)
                if state in {"FAILED", "INVALID"}:
                    observed["verificationState"] = "FAILED"
                    write_result(args.output, observed)
                    print(f"::error::Apple processing ended in {state}", flush=True)
                    return 1
                if state == "VALID" and observed["verificationState"] == "VERIFIED":
                    write_result(args.output, observed)
                    print(f"TestFlight verification completed: {observed['verificationScope']}.",
                          flush=True)
                    return 0
            else:
                print(f"Waiting for App Store Connect build {args.version} "
                      f"({args.build_number}) to appear...", flush=True)
        except urllib.error.HTTPError as error:
            # Do not copy arbitrary server response bodies or authentication material into receipts.
            if error.code == 429 or error.code >= 500:
                print(f"Transient App Store Connect HTTP {error.code}", flush=True)
            else:
                last_result["httpStatus"] = error.code
                return failure(args.output, last_result, "API_FAILURE",
                               f"App Store Connect HTTP {error.code}")
        except jwt.PyJWTError as error:
            return failure(args.output, last_result, "SETUP_FAILURE",
                           f"App Store Connect authentication setup failed ({type(error).__name__})")
        except (VerificationError, ValueError, TypeError, KeyError) as error:
            return failure(args.output, last_result, "VERIFICATION_FAILURE",
                           f"App Store Connect response verification failed: {error}")
        except OSError as error:
            print(f"Transient App Store Connect network error ({type(error).__name__})", flush=True)
        if time.monotonic() >= deadline:
            return failure(args.output, last_result, "PROCESSING_TIMEOUT",
                           f"Requested TestFlight verification did not finish within "
                           f"{args.timeout_seconds} seconds", 2)
        time.sleep(min(args.interval_seconds, max(0, deadline - time.monotonic())))


if __name__ == "__main__":
    sys.exit(main())
