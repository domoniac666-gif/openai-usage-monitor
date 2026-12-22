import subprocess
import tempfile
import shutil
import os
import math
import threading
import queue
import json
import sys
import time
import re
from pathlib import Path
from datetime import datetime

out = Path(sys.argv[1])
codex = Path(sys.argv[2]).resolve(strict=True)
if codex.name.lower() != "codex.exe" or not codex.is_file():
    raise SystemExit("Select a trusted native codex.exe; wrappers are not supported.")

report = {
    "audit": "community",
    "results": {},
    "errors": []
}

def now():
    return datetime.now().astimezone().isoformat()

def numeric(value):
    return value if type(value) in (int, float) and math.isfinite(value) else None

def window(w):
    if not isinstance(w, dict):
        return None

    used = numeric(w.get("usedPercent"))

    return {
        "used_percent": used,
        "remaining_percent": (
            100 - used
            if used is not None and 0 <= used <= 100
            else None
        ),
        "window_minutes": numeric(w.get("windowDurationMins")),
        "resets_at": numeric(w.get("resetsAt"))
    }

def quota(data):
    buckets = data.get("rateLimitsByLimitId") or {}
    rate = buckets.get("codex")

    source = "codex"

    if not isinstance(rate, dict):
        rate = data.get("rateLimits") or {}
        source = "default"

    credits = rate.get("credits") or {}
    balance = credits.get("balance")

    if balance is not None and not re.fullmatch(
        r"\d+(\.\d+)?", str(balance)
    ):
        balance = None

    return {
        "source": source,
        "bucket_count": len(buckets),
        "primary": window(rate.get("primary")),
        "secondary": window(rate.get("secondary")),
        "credits_balance": balance,
        "ordinary_usage_allowed": data.get(
            "ordinaryUsageAllowed"
        ),
        "received_at": now()
    }

def usage(data):
    summary = data.get("summary") or {}

    days = []

    for row in data.get("dailyUsageBuckets") or []:
        date = row.get("startDate")
        tokens = numeric(row.get("tokens"))

        if isinstance(date, str) and re.fullmatch(
            r"\d{4}-\d{2}-\d{2}", date
        ):
            days.append({
                "date": date,
                "tokens": tokens
            })

    return {
        "lifetime_tokens": numeric(
            summary.get("lifetimeTokens")
        ),
        "peak_daily_tokens": numeric(
            summary.get("peakDailyTokens")
        ),
        "daily": sorted(
            days, key=lambda x: x["date"]
        )[-7:],
        "received_at": now()
    }

messages = queue.Queue(maxsize=256)
p = None
log_dir = None

def reader(stream, target):
    for line in stream:
        try:
            value = json.loads(line)
            if isinstance(value, dict):
                target.put(value, timeout=1)
        except Exception:
            pass

    
    try:
        target.put(None, timeout=1)
    except queue.Full:
        pass

def send(data):
    p.stdin.write(json.dumps(data) + "\n")
    p.stdin.flush()

def request(rid, method, params, timeout=30):
    start = time.monotonic()

    send({
        "id": rid,
        "method": method,
        "params": params
    })

    while True:
        remaining = timeout - (time.monotonic() - start)

        if remaining <= 0:
            raise TimeoutError(method)

        message = messages.get(timeout=remaining)

        if message is None:
            raise RuntimeError("Server closed")

        if message.get("id") != rid:
            continue

        if "error" in message:
            code = message["error"].get("code")
            raise RuntimeError(f"RPC error {code}")

        return (
            message.get("result") or {},
            round(time.monotonic() - start, 3)
        )

def measure(name, rid, method, params, extract):
    try:
        data, elapsed = request(rid, method, params)

        report["results"][name] = {
            "status": "PASS",
            "duration_seconds": elapsed,
            "data": extract(data)
        }

        print(f"[PASS] {name} : {elapsed} s", flush=True)

    except Exception as exc:
        report["errors"].append({
            "test": name,
            "error_type": type(exc).__name__,
            "detail": (
                str(exc)
                if str(exc).startswith("RPC error")
                else None
            )
        })
        print(f"[FAIL] {name}", flush=True)


import os

successful = 0
failed = 0
last_tokens = None
last_token_poll = 0

def atomic(name, value):
    path = out / name
    temp = out / (name + ".tmp")

    temp.write_text(
        json.dumps(value, indent=2),
        encoding="utf-8"
    )

    for attempt in range(10):
        try:
            os.replace(temp, path)
            return
        except PermissionError:
            time.sleep(0.1)

    raise IOError("Cache replacement failed")

def stop_server():
    global p, log_dir

    if p is None:
        return

    try:
        p.stdin.close()
    except Exception:
        pass

    try:
        p.wait(timeout=5)
    except subprocess.TimeoutExpired:
        p.kill()
        p.wait(timeout=10)

    p = None
    if log_dir is not None:
        try:
            shutil.rmtree(log_dir)
        except OSError:
            print("[WARN] Native logs remain; keep private.", flush=True)
        log_dir = None

def start_server():
    global p, messages, log_dir

    messages = queue.Queue(maxsize=256)

    log_dir = Path(tempfile.mkdtemp(prefix="native-", dir=out))
    p = subprocess.Popen(
        [
            str(codex), "app-server", "--stdio",
            "--log-dir", str(log_dir)
        ],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        encoding="utf-8",
        errors="replace",
        cwd=str(out),
        shell=False
    )

    threading.Thread(
        target=reader,
        args=(p.stdout, messages),
        daemon=True
    ).start()

    request(
        1, "initialize",
        {
            "clientInfo": {
                "name": "community_usage_monitor",
                "version": "1.0.0-rc2"
            }
        }
    )

    send({"method": "initialized"})

rid = 10

try:
    while not (out / "STOP_NATIF").exists():

        started = time.monotonic()

        try:
            if p is None or p.poll() is not None:
                stop_server()
                start_server()

            rid += 1

            data, elapsed = request(
                rid,
                "account/rateLimits/read",
                {"excludeResetCreditDetails": True}
            )

            q = quota(data)

            if q["source"] != "codex":
                raise ValueError("Unexpected quota bucket")

            for key, minutes in [
                ("primary", 300),
                ("secondary", 10080)
            ]:
                w = q[key]

                if (
                    not w
                    or w["window_minutes"] != minutes
                    or w["remaining_percent"] is None
                ):
                    raise ValueError("Invalid quota window")

            raw = data["rateLimitsByLimitId"]["codex"]
            credits = raw.get("credits") or {}

            cache = {
                "Version": "1.5.0",
                "CollectedAt": q["received_at"],
                "Error": None,
                "OrdinaryUsageAllowed": q["ordinary_usage_allowed"],
                "TokenUsage": last_tokens,
                "Quota": {
                    "Timestamp": q["received_at"],
                    "Rate": {
                        "plan_type": raw.get("planType") or "inconnu",
                        "primary": q["primary"],
                        "secondary": q["secondary"],
                        "credits": {
                            "balance": q["credits_balance"],
                            "unlimited": credits.get("unlimited")
                        }
                    }
                }
            }

            atomic("CACHE_V150.json", cache)

            # Les tokens historiques sont lus toutes les 5 minutes.
            if time.monotonic() - last_token_poll >= 300:
                last_token_poll = time.monotonic()

                try:
                    rid += 1
                    token_data, _ = request(
                        rid, "account/usage/read", {}, 20
                    )
                    last_tokens = usage(token_data)
                except Exception:
                    last_tokens = None

                cache["TokenUsage"] = last_tokens
                atomic("CACHE_V150.json", cache)

            successful += 1

            atomic("QUALIFICATION.json", {
                "status": "PASS",
                "successful": successful,
                "failed": failed,
                "latency_seconds": elapsed,
                "quota": q,
                "tokens": last_tokens
            })

            print(
                f"[PASS] Lecture native {successful} : "
                f"{q['primary']['remaining_percent']}% / "
                f"{q['secondary']['remaining_percent']}%",
                flush=True
            )

        except Exception as exc:
            failed += 1

            atomic("CACHE_V150.json", {
                "CollectedAt": now(),
                "Error": "Source native indisponible",
                "Quota": None
            })

            atomic("QUALIFICATION.json", {
                "status": "FAIL",
                "successful": successful,
                "failed": failed,
                "error_type": type(exc).__name__
            })

            stop_server()

        while time.monotonic() - started < 60:
            if (out / "STOP_NATIF").exists():
                break
            time.sleep(1)

finally:
    stop_server()

