"""Operator-only local configuration window. Never prints or sends the provider key."""
from __future__ import annotations

import json
import os
import re
from pathlib import Path
import secrets
import subprocess
import sys
import threading
import urllib.parse

ROOT = Path(__file__).resolve().parent
ENV_PATH = ROOT / ".env"
DEPLOYMENT_PATH = ROOT.parent / ".validation" / "assistant-deployment.json"


def read_settings() -> dict[str, str]:
    settings = {}
    if ENV_PATH.exists():
        for line in ENV_PATH.read_text(encoding="utf-8-sig").splitlines():
            key, separator, value = line.partition("=")
            if separator and key.strip().isidentifier():
                settings[key.strip()] = value.strip().strip("\"'")
    return settings


def normalize_upstream(value: str) -> str:
    parsed = urllib.parse.urlsplit(value.strip())
    if not parsed.hostname or parsed.scheme not in {"https", "http"} or parsed.username or parsed.password or parsed.query or parsed.fragment:
        raise ValueError("请填写不含账号、密码和查询参数的 API 地址。")
    if parsed.scheme == "http" and parsed.hostname not in {"localhost", "127.0.0.1", "::1"}:
        raise ValueError("模型 API 地址需要使用 HTTPS。")
    path = parsed.path.rstrip("/")
    if not path:
        path = "/v1/chat/completions"
    elif path.endswith("/v1"):
        path += "/chat/completions"
    return urllib.parse.urlunsplit(parsed._replace(path=path))


def local_service_address() -> str:
    """Use this computer only for the sample service."""
    return "http://127.0.0.1:8765"


def save_settings(upstream: str, model: str, key: str, public_url: str,
                  per_device: int, total: int) -> None:
    existing = read_settings()
    upstream = normalize_upstream(upstream)
    model = model.strip()
    api_key = key.strip() or existing.get("AI_API_KEY", "")
    if not model or not api_key or any(char in model + api_key for char in "\r\n"):
        raise ValueError("请填写模型名称和 API Key。已有 Key 时可以留空保留。")
    public = urllib.parse.urlsplit(public_url.strip().rstrip("/"))
    if (not public.hostname or public.scheme not in {"http", "https"} or public.username or public.password
            or public.query or public.fragment or not re.fullmatch(r"(?:/[A-Za-z0-9_-]+)*/?", public.path)
            or public.path.rstrip("/").split("/")[-1] in {"chat", "session", "health"}):
        raise ValueError("App 服务地址需要是完整的服务地址，可含部署前缀，不带 /chat 或 /session。")
    if not 1 <= per_device <= total <= 100_000:
        raise ValueError("每日请求上限需满足：每设备上限不大于总上限，且均大于零。")
    settings = {
        "SHIYI_CLIENT_TOKEN": existing.get("SHIYI_CLIENT_TOKEN") or secrets.token_urlsafe(32),
        "SHIYI_HOST": "127.0.0.1", "SHIYI_PORT": "8765",
        "SHIYI_DEVICE_DAILY_LIMIT": str(per_device), "SHIYI_DAILY_LIMIT": str(total),
        "AI_CHAT_COMPLETIONS_URL": upstream, "AI_MODEL": model, "AI_API_KEY": api_key,
    }
    # Replace a same-directory temporary file, leaving the previous valid file intact on failure.
    temporary = ROOT / (".env." + secrets.token_hex(8) + ".tmp")
    try:
        temporary.write_text("\n".join(f"{name}={value}" for name, value in settings.items()) + "\n", encoding="utf-8")
        os.replace(temporary, ENV_PATH)
    finally:
        temporary.unlink(missing_ok=True)
    DEPLOYMENT_PATH.parent.mkdir(parents=True, exist_ok=True)
    DEPLOYMENT_PATH.write_text(json.dumps({"service_url": public.geturl()}, ensure_ascii=False), encoding="utf-8")


class ConfigurationWindow:
    def __init__(self, window: tk.Tk):
        self.window = window
        self.child: subprocess.Popen | None = None
        saved = read_settings()
        deployment = {}
        try:
            deployment = json.loads(DEPLOYMENT_PATH.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            pass
        self.upstream = tk.StringVar(value=saved.get("AI_CHAT_COMPLETIONS_URL", ""))
        self.model = tk.StringVar(value=saved.get("AI_MODEL", ""))
        self.key = tk.StringVar()
        self.public_url = tk.StringVar(value=deployment.get("service_url", local_service_address()))
        self.device_limit = tk.StringVar(value=saved.get("SHIYI_DEVICE_DAILY_LIMIT", "20"))
        self.total_limit = tk.StringVar(value=saved.get("SHIYI_DAILY_LIMIT", "100"))
        self.status = tk.StringVar(value="请在这里填写接口资料，Key 不用发到聊天。")
        window.title("食宜助手 · 开发者配置")
        window.geometry("760x540")
        window.minsize(700, 520)
        panel = ttk.Frame(window, padding=24)
        panel.pack(fill="both", expand=True)
        panel.columnconfigure(1, weight=1)
        ttk.Label(panel, text="统一配置一次，App 用户直接提问", font=("Microsoft YaHei UI", 16, "bold")).grid(row=0, column=0, columnspan=2, sticky="w", pady=(0, 20))
        rows = [("模型 API 地址", self.upstream), ("模型名称", self.model), ("API Key", self.key), ("App 服务地址", self.public_url),
                ("每设备每日请求上限", self.device_limit), ("全服务每日请求上限", self.total_limit)]
        for row, (label, value) in enumerate(rows, start=1):
            ttk.Label(panel, text=label).grid(row=row, column=0, sticky="w", padx=(0, 18), pady=7)
            entry = ttk.Entry(panel, textvariable=value, show="•" if label == "API Key" else "")
            entry.grid(row=row, column=1, sticky="ew", pady=7)
        ttk.Label(panel, text="API Key 仅保存在这台电脑的服务端 .env；App 不包含 Key。\n当前接口支持 OpenAI 兼容 Chat Completions。已有 Key 时，留空可保留。\nApp 服务地址：本地示例只在本机运行，请使用同一台 Mac 的 iOS 模拟器。", wraplength=690, justify="left").grid(row=7, column=0, columnspan=2, sticky="w", pady=(14, 16))
        buttons = ttk.Frame(panel)
        buttons.grid(row=8, column=0, columnspan=2, sticky="w")
        ttk.Button(buttons, text="保存配置", command=self.save).pack(side="left", padx=(0, 12))
        ttk.Button(buttons, text="测试模型（发送一次简短请求）", command=self.test).pack(side="left", padx=(0, 12))
        ttk.Button(buttons, text="启动 / 应用配置", command=self.start).pack(side="left")
        ttk.Label(panel, textvariable=self.status, wraplength=690, foreground="#366449").grid(row=9, column=0, columnspan=2, sticky="w", pady=(18, 0))

    def save(self) -> bool:
        try:
            save_settings(self.upstream.get(), self.model.get(), self.key.get(), self.public_url.get(),
                          int(self.device_limit.get()), int(self.total_limit.get()))
        except (OSError, ValueError) as error:
            messagebox.showerror("配置没有保存", str(error), parent=self.window)
            return False
        self.key.set("")
        self.status.set("配置已保存。平台 Key 留在服务端，接下来可以测试模型或启动服务。")
        return True

    def test(self):
        if not self.save():
            return
        self.status.set("正在测试模型，请稍候…")
        def work():
            try:
                from server import Config, ServiceError, complete
                saved = read_settings()
                config = Config(token=saved["SHIYI_CLIENT_TOKEN"], upstream_url=saved["AI_CHAT_COMPLETIONS_URL"],
                                model=saved["AI_MODEL"], api_key=saved["AI_API_KEY"])
                complete(config, [{"role": "user", "content": "请用一句简短中文问候。"}], None)
                result = "模型连接成功，已收到真实回答。"
            except Exception as error:
                result = getattr(error, "message", "连接失败，请检查 API 地址、模型和平台状态。")
            self.window.after(0, lambda: self.status.set(result))
        threading.Thread(target=work, daemon=True).start()

    def start(self):
        if not self.save():
            return
        if self.child and self.child.poll() is None:
            self.child.terminate()
            try:
                self.child.wait(timeout=5)
            except subprocess.TimeoutExpired:
                self.status.set("原服务尚未退出，请稍后再点一次。")
                return
        self.child = subprocess.Popen([sys.executable, str(ROOT / "server.py")], cwd=ROOT,
                                      stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                      creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        state = ROOT / ".state"
        state.mkdir(exist_ok=True)
        (state / "server.pid").write_text(str(self.child.pid), encoding="ascii")
        self.status.set("已请求启动本机服务。请在同一台 Mac 的模拟器中验证。")


if __name__ == "__main__":
    import tkinter as tk
    from tkinter import messagebox, ttk
    app = tk.Tk()
    ConfigurationWindow(app)
    app.mainloop()
