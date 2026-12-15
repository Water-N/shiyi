"""Anonymous installation sessions and persistent request caps; no chat storage."""
from __future__ import annotations

import base64
from datetime import datetime, timedelta, timezone
import hashlib
import hmac
import json
from pathlib import Path
import sqlite3
import threading
import time
import uuid

SESSION_TTL = 86_400


class SessionIssuer:
    def __init__(self, secret: str):
        self.secret = secret.encode()

    def issue(self, installation_id: str, now: int | None = None) -> tuple[str, int]:
        ident = uuid.UUID(installation_id).hex
        expires = int(time.time() if now is None else now) + SESSION_TTL
        payload = base64.urlsafe_b64encode(json.dumps({"id": ident, "exp": expires}, separators=(",", ":")).encode()).rstrip(b"=")
        signature = hmac.new(self.secret, payload, hashlib.sha256).hexdigest()
        return "v1." + payload.decode() + "." + signature, expires

    def resolve(self, token: str, now: int | None = None) -> str | None:
        current = int(time.time() if now is None else now)
        if len(token) > 512 or not token.isascii():
            return None
        try:
            version, encoded, signature = token.split(".")
            expected = hmac.new(self.secret, encoded.encode(), hashlib.sha256).hexdigest()
            if version != "v1" or not hmac.compare_digest(signature, expected):
                return None
            raw = base64.b64decode(encoded + "=" * (-len(encoded) % 4), altchars=b"-_", validate=True)
            payload = json.loads(raw)
            ident = uuid.UUID(payload["id"]).hex
            expires = payload["exp"]
            if type(expires) is not int or not current < expires <= current + SESSION_TTL + 60:
                return None
            return hmac.new(self.secret, ("device:" + ident).encode(), hashlib.sha256).hexdigest()
        except (ValueError, KeyError, TypeError, UnicodeError):
            return None


class UsageLedger:
    def __init__(self, path: str, per_device: int, total: int):
        if path != ":memory:":
            Path(path).parent.mkdir(parents=True, exist_ok=True)
        self.database = sqlite3.connect(path, timeout=5, check_same_thread=False, isolation_level=None)
        self.database.execute("CREATE TABLE IF NOT EXISTS usage (day TEXT NOT NULL, scope TEXT NOT NULL, count INTEGER NOT NULL, PRIMARY KEY(day, scope))")
        self.lock = threading.Lock()
        self.per_device, self.total = per_device, total

    def reserve(self, principal: str, now: float | None = None) -> str | None:
        date = datetime.fromtimestamp(time.time() if now is None else now, timezone.utc).date()
        day = date.isoformat()
        with self.lock:
            self.database.execute("BEGIN IMMEDIATE")
            try:
                scopes = [("global", self.total), ("device:" + principal, self.per_device)]
                for scope, limit in scopes:
                    row = self.database.execute("SELECT count FROM usage WHERE day=? AND scope=?", (day, scope)).fetchone()
                    if row and row[0] >= limit:
                        self.database.execute("ROLLBACK")
                        return "global" if scope == "global" else "device"
                for scope, _ in scopes:
                    self.database.execute("INSERT INTO usage(day,scope,count) VALUES(?,?,1) ON CONFLICT(day,scope) DO UPDATE SET count=count+1", (day, scope))
                self.database.execute("DELETE FROM usage WHERE day < ?", ((date - timedelta(days=2)).isoformat(),))
                self.database.execute("COMMIT")
                return None
            except Exception:
                self.database.execute("ROLLBACK")
                raise

    def close(self):
        self.database.close()
