#!/usr/bin/env python3
"""stafflog relay — post staff logs to Discord and/or Fluxer.

FasterMP scripts have no web access, so the in-game resource cannot
post to a webhook itself. This small companion runs on the same
machine as the FasterMP server, watches stafflog's store.json, and
posts new log entries and completed shifts to the webhook(s) you
choose in relay.json: Discord, Fluxer, or both. Fluxer webhooks
accept the same payload format as Discord, so one code path serves
both.

Created by BlckPhantom. MIT licensed, same as stafflog.

Setup:
  1. Copy relay.example.json to relay.json and fill it in.
  2. python3 stafflog-relay.py
     (or run it as a service / scheduled task so it stays up)

Player keys in store.json are never posted.
"""

import json
import os
import sys
import time
import urllib.request
import urllib.error
from datetime import datetime

HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG_PATH = os.path.join(HERE, "relay.json")
STATE_PATH = os.path.join(HERE, "relay-state.json")

KIND_ICON = {
    "log": "📋",
    "note": "📝",
    "watch": "👀",
    "watch_join": "🚨",
    "watch_leave": "👀",
    "duty": "🛡️",
    "shift": "🛡️",
}


def load_json(path, default):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def save_json(path, data):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f)
    os.replace(tmp, path)


def fmt_time(epoch):
    if not epoch:
        return "time n/a"
    try:
        return datetime.fromtimestamp(epoch).strftime("%m/%d %H:%M")
    except (OSError, OverflowError, ValueError):
        return "time n/a"


def fmt_dur(seconds):
    seconds = int(seconds or 0)
    h, rem = divmod(seconds, 3600)
    m = rem // 60
    if h:
        return f"{h}h {m}m"
    return f"{m}m"


def entry_line(e):
    icon = KIND_ICON.get(e.get("kind"), "📋")
    head = f"{icon} #{e.get('seq')} [{fmt_time(e.get('t'))}] {e.get('author') or '?'}"
    if e.get("target_name"):
        head += f" -> {e['target_name']}"
    return f"{head}: {e.get('text') or ''}"


def shift_line(s):
    return (
        f"🛡️ {s.get('name') or '?'} off duty after {fmt_dur(s.get('dur'))} "
        f"({s.get('notes') or 0} notes, {s.get('watch_joins') or 0} watched joins), "
        f"ended {fmt_time(s.get('end_t'))}"
    )


def post_webhook(url, content, username):
    payload = json.dumps({"content": content, "username": username}).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=payload,
        headers={"Content-Type": "application/json", "User-Agent": "stafflog-relay/1.1"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        return resp.status


def send_all(targets, lines, username):
    """Post lines to every target, batched under the 2000-char limit."""
    batches, current = [], ""
    for line in lines:
        if len(current) + len(line) + 1 > 1900:
            batches.append(current)
            current = line
        else:
            current = f"{current}\n{line}" if current else line
    if current:
        batches.append(current)
    for name, url in targets:
        for batch in batches:
            try:
                post_webhook(url, batch, username)
            except (urllib.error.URLError, OSError) as err:
                print(f"[stafflog-relay] {name} webhook failed: {err}", file=sys.stderr)
                return False
    return True


def main():
    cfg = load_json(CONFIG_PATH, None)
    if cfg is None:
        print("Missing relay.json — copy relay.example.json and fill it in.", file=sys.stderr)
        return 1

    destination = str(cfg.get("destination", "none")).lower()
    targets = []
    if destination in ("discord", "both") and cfg.get("discord_webhook"):
        targets.append(("Discord", cfg["discord_webhook"]))
    if destination in ("fluxer", "both") and cfg.get("fluxer_webhook"):
        targets.append(("Fluxer", cfg["fluxer_webhook"]))
    if not targets:
        print(
            "No destination configured. Set destination to discord, fluxer, or both "
            "and fill in the matching webhook URL in relay.json.",
            file=sys.stderr,
        )
        return 1

    store_path = cfg.get("store_path") or os.path.join(
        HERE, "..", "stafflog", "store.json"
    )
    poll = max(2, int(cfg.get("poll_seconds", 10)))
    username = cfg.get("username") or "stafflog"
    send_shifts = cfg.get("send_shifts", True)

    state = load_json(STATE_PATH, {})
    last_seq = state.get("last_seq")
    last_shifts = state.get("last_shifts")

    print(
        f"[stafflog-relay] watching {store_path}, posting to "
        + ", ".join(name for name, _ in targets)
    )

    while True:
        store = load_json(store_path, None)
        if isinstance(store, dict):
            entries = store.get("entries") or []
            shifts = store.get("shifts") or []

            # First run: start from now, don't dump history.
            if last_seq is None:
                last_seq = max([e.get("seq", 0) for e in entries], default=0)
                last_shifts = len(shifts)
                save_json(STATE_PATH, {"last_seq": last_seq, "last_shifts": last_shifts})
                print(f"[stafflog-relay] baseline set at entry #{last_seq}")

            new_entries = [e for e in entries if (e.get("seq") or 0) > last_seq]
            new_entries.sort(key=lambda e: e.get("seq") or 0)
            lines = [entry_line(e) for e in new_entries]

            new_shift_count = 0
            if send_shifts and len(shifts) > (last_shifts or 0):
                new_shift_count = len(shifts) - (last_shifts or 0)
                lines += [shift_line(s) for s in shifts[-new_shift_count:]]

            if lines and send_all(targets, lines, username):
                if new_entries:
                    last_seq = max(e.get("seq") or 0 for e in new_entries)
                last_shifts = len(shifts)
                save_json(
                    STATE_PATH, {"last_seq": last_seq, "last_shifts": last_shifts}
                )
                print(f"[stafflog-relay] posted {len(lines)} line(s)")

        time.sleep(poll)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        print("\n[stafflog-relay] stopped")
