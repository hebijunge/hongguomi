#!/usr/bin/env python3
"""Build docs/release.json from a GitHub Release and optionally publish it to main."""
import base64
import json
import os
import re
import ssl
import sys
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path

API = "https://api.github.com"
ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "docs" / "release.json"

DEFAULT_PROXY_HOSTS = [
    "cfgh.ikgy.top",
    "gh.jjj.gv.uy",
    "proxy.baguoyuyan.com",
    "gh.linkseek.net.cn",
    "gh-proxy.org",
    "ghproxy.xzhouqd.com",
    "github.lsdfxdk.nyc.mn",
    "github.880824.xyz",
    "down.mxw.xx.kg",
    "git.951959483.xyz",
]

ASSET_RULES = [
    ("android-arm64", [
        r"^Hongguomi-[0-9].+-arm64-v8a\.apk$",
        r"^HongguomiMobile-.+-arm64-v8a\.apk$",
        r"^HongguomiCar-.+-arm64-v8a\.apk$",
    ]),
    ("android-armv7", [
        r"^Hongguomi-[0-9].+-armeabi-v7a\.apk$",
        r"^HongguomiMobile-.+-armeabi-v7a\.apk$",
        r"^HongguomiCar-.+-armeabi-v7a\.apk$",
    ]),
    ("tv", [r"^HongguomiTV-.+\.apk$"]),
    ("pc-win", [r"^HongguomiPC-.+-win\.zip$"]),
    ("pc-macos", [r"^HongguomiPC-.+-macOS\.zip$"]),
    ("pc-linux-amd64", [r"^HongguomiPC-.+-linux-amd64\.tar\.gz$"]),
    ("web-win-x64", [r"^hongguomi-web-.+-windows-x64\.zip$"]),
    ("web-linux-amd64", [r"^hongguomi-web-.+-linux-amd64\.tar\.gz$"]),
]


def make_ssl_context():
    ctx = ssl.create_default_context()
    if os.environ.get("GITHUB_INSECURE_TLS") == "1":
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE
    return ctx


def api_call(method, path, token, ctx, payload=None):
    headers = {
        "Accept": "application/vnd.github+json",
        "User-Agent": "hongguomi-site-release-sync",
    }
    if token:
        headers["Authorization"] = f"Bearer {token}"
    data = None
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json; charset=utf-8"
    url = path if path.startswith("https://") else API + path
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    with urllib.request.urlopen(req, timeout=60, context=ctx) as resp:
        return resp.read()


def proxy_url(host, url):
    if not host or host.lower() in ("direct", "none", "0"):
        return url
    return f"https://{host}/{url}"


def resolve_proxy_hosts():
    override = os.environ.get("GH_PROXY_HOST", "").strip()
    if override.lower() in ("direct", "none", "0", "off"):
        return []
    listed = os.environ.get("GH_PROXY_HOSTS", "").strip()
    hosts = [h.strip() for h in listed.split(",") if h.strip()] if listed else list(DEFAULT_PROXY_HOSTS)
    if override and override not in hosts:
        hosts.insert(0, override)
    return hosts


def build_payload(repo, tag, token, ctx):
    rel = json.loads(api_call("GET", f"/repos/{repo}/releases/tags/{tag}", token, ctx).decode("utf-8"))
    proxy_hosts = resolve_proxy_hosts()
    proxy_host = proxy_hosts[0] if proxy_hosts else ""
    tag_name = rel.get("tag_name") or tag
    version = tag_name[1:] if tag_name.startswith("v") else tag_name

    core_version = os.environ.get("CORE_VER", "").strip()
    if not core_version:
        match = re.search(r"Core\s*([0-9]+(?:\.[0-9]+)+)", f"{rel.get('name', '')} {rel.get('body', '')}")
        core_version = match.group(1) if match else ""

    published_at = rel.get("published_at") or rel.get("created_at")
    if published_at:
        dt = datetime.fromisoformat(published_at.replace("Z", "+00:00"))
        release_date = dt.astimezone(timezone(timedelta(hours=8))).strftime("%Y-%m-%d")
    else:
        release_date = datetime.now(timezone(timedelta(hours=8))).strftime("%Y-%m-%d")

    rel_assets = rel.get("assets") or []
    assets = []
    for key, patterns in ASSET_RULES:
        hit = None
        for pattern in patterns:
            hit = next((a for a in rel_assets if re.match(pattern, a.get("name", ""))), None)
            if hit:
                break
        if not hit:
            print(f"warning: missing asset for {key}", file=sys.stderr)
            continue
        direct_url = hit["browser_download_url"]
        assets.append({
            "key": key,
            "name": hit["name"],
            "size": int(hit.get("size") or 0),
            "url": proxy_url(proxy_host, direct_url),
            "directUrl": direct_url,
        })

    direct_html = rel.get("html_url") or f"https://github.com/{repo}/releases/tag/{tag_name}"
    return {
        "schema": 1,
        "tag": tag_name,
        "version": version,
        "coreVersion": core_version,
        "name": rel.get("name") or f"红果迷 {version}",
        "releaseDate": release_date,
        "publishedAt": published_at,
        "htmlUrl": proxy_url(proxy_host, direct_html),
        "directHtmlUrl": direct_html,
        "proxyHost": proxy_host,
        "proxyHosts": proxy_hosts,
        "assetCount": len(rel_assets),
        "assets": assets,
    }


def publish_remote(repo, raw, payload, token, ctx):
    branch = os.environ.get("SITE_BRANCH", "main")
    path = f"/repos/{repo}/contents/docs/release.json"
    content_b64 = base64.b64encode(raw).decode("ascii")

    for attempt in range(2):
        sha = None
        try:
            cur = json.loads(api_call("GET", f"{path}?ref={branch}", token, ctx).decode("utf-8"))
            sha = cur.get("sha")
            if cur.get("encoding") == "base64":
                remote_raw = base64.b64decode(cur.get("content", ""))
                if remote_raw.strip() == raw.strip():
                    print(f"docs/release.json already up to date on {branch}")
                    break
        except urllib.error.HTTPError as e:
            if e.code != 404:
                raise
        body = {
            "message": f"chore(site): update release data to {payload['tag']}",
            "content": content_b64,
            "branch": branch,
        }
        if sha:
            body["sha"] = sha
        try:
            res = json.loads(api_call("PUT", path, token, ctx, body).decode("utf-8"))
            commit_sha = res.get("commit", {}).get("sha", "")
            print(f"committed docs/release.json to {branch}: {commit_sha[:7]}")
            break
        except urllib.error.HTTPError as e:
            if e.code == 409 and attempt == 0:
                continue
            raise

    try:
        api_call("POST", f"/repos/{repo}/pages/builds", token, ctx, {})
        print("requested GitHub Pages build")
    except urllib.error.HTTPError as e:
        if e.code == 409:
            print("GitHub Pages build already in progress")
        else:
            print(f"warning: Pages build request failed ({e.code}); content commit should still rebuild the site", file=sys.stderr)


def main():
    repo = os.environ.get("REPO", "hebijunge/hongguomi")
    tag = os.environ.get("TAG", "").strip()
    if not tag and len(sys.argv) > 1:
        tag = sys.argv[1].strip()
    if not tag:
        raise SystemExit("TAG is required (env TAG or first argument)")
    if not re.match(r"^v[0-9]", tag):
        raise SystemExit(f"refusing to publish site data for non-UI tag: {tag}")

    token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN") or ""
    ctx = make_ssl_context()
    payload = build_payload(repo, tag, token, ctx)
    raw = (json.dumps(payload, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
    OUT.write_bytes(raw)
    print(f"wrote {OUT.relative_to(ROOT)}: {payload['tag']} ({len(payload['assets'])}/{payload['assetCount']} assets)")

    if os.environ.get("UPDATE_REMOTE") == "1":
        publish_remote(repo, raw, payload, token, ctx)


if __name__ == "__main__":
    main()
