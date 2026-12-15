"""Build/test/capture the native app on a standard macOS runner. No signing keys needed."""
from __future__ import annotations

import json
import os
from pathlib import Path
import platform
import re
import struct
import subprocess
import sys
import time
import ipaddress
import plistlib
import hashlib
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
ARTIFACTS = BUILD / "artifacts"
DERIVED = BUILD / "DerivedData"
RESULT = BUILD / "Tests.xcresult"
BUNDLE_ID = "com.shiyi.demo"


def developer_directory(version):
    for name in (f"Xcode_{version}.app", f"Xcode-{version}.app"):
        candidate = Path("/Applications") / name / "Contents/Developer"
        if candidate.is_dir():
            return candidate
    raise RuntimeError(f"构建机没有 Xcode {version}；请核对所选平台的镜像清单。")


def assistant_build_setting(env):
    value = env.get("SHIYI_ASSISTANT_SERVICE_URL", "").strip()
    if value:
        parsed = urlsplit(value)
        if (parsed.scheme not in {"https", "http"} or not parsed.hostname or parsed.username or parsed.password
                or parsed.query or parsed.fragment or not re.fullmatch(r"(?:/[A-Za-z0-9_-]+)*/?", parsed.path)
                or parsed.path.rstrip("/").split("/")[-1] in {"chat", "session", "health"}):
            raise ValueError("助手部署地址格式不正确；这里仅接收服务地址，不接收任何 Key。")
    return "SHIYI_ASSISTANT_SERVICE_URL=" + value


def prepare_assistant_transport(env):
    """For LAN debugging, allow HTTP only to the exact configured local service host."""
    value = env.get("SHIYI_ASSISTANT_SERVICE_URL", "").strip()
    assistant_build_setting(env)
    info_path = ROOT / "Shiyi" / "Info.plist"
    info = plistlib.loads(info_path.read_bytes())
    transport = info["NSAppTransportSecurity"]
    transport.pop("NSExceptionDomains", None)
    if value and urlsplit(value).scheme == "http":
        host = urlsplit(value).hostname
        allowed = host == "localhost" or host.endswith(".local")
        try:
            address = ipaddress.ip_address(host)
            allowed = any(address in ipaddress.ip_network(network) for network in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "127.0.0.0/8"))
        except ValueError:
            pass
        if not allowed:
            raise ValueError("HTTP 调试仅允许局域网地址；公网部署必须使用 HTTPS。")
        transport["NSExceptionDomains"] = {host: {"NSExceptionAllowsInsecureHTTPLoads": True}}
    info_path.write_bytes(plistlib.dumps(info, sort_keys=False))


def run(args, *, env, capture=False, check=True, log=None):
    """Use argument arrays throughout; never interpolate shell commands or secrets."""
    print("+", " ".join(str(arg) for arg in args), flush=True)
    if log:
        with open(log, "w", encoding="utf-8") as output:
            process = subprocess.Popen(args, cwd=ROOT, env=env, stdout=subprocess.PIPE,
                                       stderr=subprocess.STDOUT, text=True, errors="replace")
            for line in process.stdout:
                output.write(line)
                print(line, end="", flush=True)
            code = process.wait()
            if check and code:
                raise subprocess.CalledProcessError(code, args)
            return ""
    completed = subprocess.run(args, cwd=ROOT, env=env, capture_output=capture,
                               text=True, check=check)
    return completed.stdout if capture else ""


def runtime_version(identifier):
    return tuple(int(value) for value in re.findall(r"\d+", identifier))


def select_device(payload):
    candidates = []
    for runtime, devices in payload.get("devices", {}).items():
        if ".iOS-" not in runtime:
            continue
        for device in devices:
            if device.get("isAvailable") is not True or not device.get("name", "").startswith("iPhone"):
                continue
            # Prefer a regular Pro-size iPhone, using the newest installed iOS runtime.
            name = device["name"]
            priority = 2 if "Pro" in name and "Max" not in name else 1 if "Max" not in name else 0
            candidates.append((runtime_version(runtime), priority, name, device))
    if not candidates:
        raise RuntimeError("当前 Xcode 下没有可用的 iPhone 模拟器，请检查 runner 镜像中的 iOS runtime。")
    return max(candidates, key=lambda item: item[:3])[3]


def validate_capture(path):
    data = path.read_bytes()
    if len(data) < 20_000 or data[:8] != b"\x89PNG\r\n\x1a\n":
        raise RuntimeError(f"无效的模拟器截图：{path.name}")
    width, height = struct.unpack(">II", data[16:24])
    if not 500 <= width <= 4000 or height <= width:
        raise RuntimeError(f"截图尺寸异常：{width} x {height}")
    return {"name": path.name, "width": width, "height": height}


def app_source_manifest(env):
    files = {}
    for path in sorted((ROOT / "Shiyi").rglob("*")):
        if path.is_file() and not path.name.startswith("."):
            raw = path.read_bytes()
            if path.suffix in {".swift", ".json", ".plist", ".xcprivacy", ".txt"}:
                raw = raw.replace(b"\r\n", b"\n")
            files[str(path.relative_to(ROOT))] = hashlib.sha256(raw).hexdigest()
    return {"files": files, "service_url": env.get("SHIYI_ASSISTANT_SERVICE_URL", "").strip()}


def capture_ready(device_id, screen, path, checker, env):
    required = {
        "welcome": ["刚好适合你"], "today": ["早餐", "午餐"],
        "meals": ["做饭灵感", "筛选菜谱"], "progress": ["近 7 天的节奏", "饮食足迹"],
        "profile": ["我的食宜"], "lifestyle": ["平时运动吗", "平时怎么吃饭"],
        "outside": ["今天想吃什么", "这餐也可以看看"], "takeout": ["今天想吃什么", "黄焖鸡米饭"],
        "outside-future": ["这餐怎么搭", "未来计划"],
        "assistant": ["今天吃饭", "三餐怎么搭"], "assistant-history": ["历史对话", "加班想吃"],
        "assistant-conversation": ["先这样搭", "青菜"], "achievements": ["累计打卡", "勋章与称号"],
        "record": ["自由记录", "实际吃了什么"], "confirm": ["确认这一餐", "半份"],
        "empty-plan": ["暂缺食谱"], "recipe-detail": ["西红柿炒鸡蛋", "蛋白质"],
        "foods": ["食材营养", "食物成分记录"],
        "startup": ["SHIYI", "食宜", "把日常"],
        "weather": ["当前位置附近", "Open-Meteo", "示例天气"],
        "weather-denied": ["位置权限由你决定", "前往系统设置"],
        "progress-empty": ["近 7 天的节奏", "饮食足迹"],
        "progress-body": ["身体变化", "30 天", "实际记录"],
        "growth": ["我的成长", "已加入食宜", "累计打卡"],
    }[screen]
    if screen == "startup":
        versions = set(re.findall(r'"?MARKETING_VERSION"?\s*=\s*"?([0-9.]+)"?;', (ROOT / "Shiyi.xcodeproj/project.pbxproj").read_text()))
        if len(versions) != 1:
            raise RuntimeError("启动页版本检查需要唯一的工程版本。")
        required.append("v" + versions.pop())
    normalize = lambda text: re.sub(r"[\W_]+", "", text).casefold()
    deadline = time.monotonic() + 75
    attempts, consecutive, recognized = 0, 0, ""
    while time.monotonic() < deadline:
        time.sleep(2)
        run(["xcrun", "simctl", "io", device_id, "screenshot", str(path)], env=env)
        validate_capture(path)
        recognized = json.loads(run([str(checker), str(path)], env=env, capture=True))
        attempts += 1
        if all(normalize(word) in normalize(recognized) for word in required):
            consecutive += 1
            if consecutive >= 2:
                result = validate_capture(path)
                result.update(content_verified=True, attempts=attempts, expected=required)
                return result
        else:
            consecutive = 0
        print(f"Waiting for {screen} content, capture attempt {attempts}", flush=True)
    (ARTIFACTS / f"{screen}-capture-text.txt").write_text(recognized, encoding="utf-8")
    raise RuntimeError(f"截图未出现目标页面内容：{screen}")


def main():
    if platform.system() != "Darwin":
        raise RuntimeError("这个脚本需要 macOS + Xcode；Windows 仅可运行本地静态检查。")
    ARTIFACTS.mkdir(parents=True, exist_ok=True)
    version = os.environ.get("XCODE_VERSION", "26.3")
    developer = developer_directory(version)
    env = os.environ.copy()
    env["DEVELOPER_DIR"] = str(developer)
    prepare_assistant_transport(env)
    env["SIMCTL_CHILD_TZ"] = env.get("TZ", "Asia/Singapore")
    capture_only = env.get("SHIYI_CAPTURE_ONLY") == "1"
    report = {"commit": env.get("GITHUB_SHA") or env.get("CM_COMMIT"), "xcode_version": version, "runner_architecture": platform.machine(),
              "native_tests": "not_run", "screenshots": [], "testflight_upload": "not_configured"}
    device_id = None
    failure = None
    try:
        info = run(["sw_vers"], env=env, capture=True)
        info += "\n" + run(["xcodebuild", "-version"], env=env, capture=True)
        info += "\n" + run(["xcodebuild", "-showsdks"], env=env, capture=True)
        (ARTIFACTS / "environment.txt").write_text(info, encoding="utf-8")
        print(info, flush=True)

        devices = json.loads(run(["xcrun", "simctl", "list", "devices", "available", "--json"], env=env, capture=True))
        device = select_device(devices)
        device_id = device["udid"]
        report["simulator"] = {"name": device["name"], "udid": device_id}
        if device.get("state") != "Booted":
            run(["xcrun", "simctl", "boot", device_id], env=env)
        run(["xcrun", "simctl", "bootstatus", device_id, "-b"], env=env)

        if capture_only and env.get("SHIYI_REUSE_RUN"):
            previous = json.loads((BUILD / "reuse/result.json").read_text())
            if previous.get("native_tests") != "passed" or previous.get("runner_architecture") != platform.machine():
                raise RuntimeError("只能复用已通过测试且架构相同的模拟器应用。")
            manifest_file = BUILD / "reuse/app-source-sha256.json"
            if not manifest_file.exists() or json.loads(manifest_file.read_text()) != app_source_manifest(env):
                raise RuntimeError("复用应用的源码或部署地址不同，必须重新编译和验证。")
            run(["ditto", "-x", "-k", str(BUILD / "reuse/Shiyi-simulator.app.zip"), str(BUILD / "reused-app")], env=env)
            app = BUILD / "reused-app/Shiyi.app"
            app_info = plistlib.loads((app / "Info.plist").read_bytes())
            project_text = (ROOT / "Shiyi.xcodeproj/project.pbxproj").read_text()
            versions = set(re.findall(r'MARKETING_VERSION\s*=\s*"?([0-9.]+)"?;', project_text))
            if versions != {app_info.get("CFBundleShortVersionString")}:
                raise RuntimeError("复用应用的版本与当前工程不同，不能用旧版截图冒充新版。")
            for name in ("RecipeCatalog.json", "FoodCatalog.json"):
                if json.loads((app / name).read_text()) != json.loads((ROOT / "Shiyi" / name).read_text()):
                    raise RuntimeError("复用应用的数据资源与当前快照不同。")
            report.update(native_tests="not_run_reused_app", verified_app_commit=previous["commit"],
                          verified_app_run=env["SHIYI_REUSE_RUN"])
        else:
            command = ["xcodebuild", "-project", "Shiyi.xcodeproj", "-scheme", "Shiyi",
                       "-configuration", "Debug", "-destination", f"platform=iOS Simulator,id={device_id}",
                       "-destination-timeout", "120", "-derivedDataPath", str(DERIVED),
                       "CODE_SIGNING_ALLOWED=NO", assistant_build_setting(env)]
            command += ["build"] if capture_only else ["-resultBundlePath", str(RESULT), "-parallel-testing-enabled", "NO", "test"]
            run(command, env=env, log=ARTIFACTS / "xcodebuild.log")
            report["native_tests"] = "not_run_screenshots_only" if capture_only else "passed"
            app = DERIVED / "Build" / "Products" / "Debug-iphonesimulator" / "Shiyi.app"
        if not app.is_dir():
            raise RuntimeError("编译流程未产生 Shiyi.app。")
        (ARTIFACTS / "app-source-sha256.json").write_text(json.dumps(app_source_manifest(env), ensure_ascii=False, indent=2), encoding="utf-8")
        run(["xcrun", "simctl", "install", device_id, str(app)], env=env)
        run(["xcrun", "simctl", "ui", device_id, "appearance", "light"], env=env)
        run(["xcrun", "simctl", "status_bar", device_id, "override", "--time", "9:41",
             "--batteryState", "charged", "--batteryLevel", "100"], env=env)
        captures = ARTIFACTS / "screenshots"
        captures.mkdir(exist_ok=True)
        checker = BUILD / "capture-ocr"
        run(["xcrun", "swiftc", str(ROOT / "tools/capture_ocr.swift"), "-o", str(checker)], env=env)
        for index, screen in enumerate(["welcome", "today", "meals", "progress", "profile", "lifestyle",
                                        "outside", "takeout", "assistant", "achievements", "record", "confirm", "empty-plan", "recipe-detail", "foods", "outside-future", "assistant-history", "assistant-conversation", "startup", "weather", "weather-denied", "progress-empty", "progress-body", "growth"], start=1):
            run(["xcrun", "simctl", "launch", "--terminate-running-process", device_id, BUNDLE_ID,
                 "--ci-screen", screen, "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"], env=env)
            path = captures / f"{index:02d}-{screen}.png"
            report["screenshots"].append(capture_ready(device_id, screen, path, checker, env))
        run(["ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", str(app),
             str(ARTIFACTS / "Shiyi-simulator.app.zip")], env=env)
        (ARTIFACTS / "使用说明.txt").write_text(
            "screenshots 中是云端 iPhone 模拟器生成的真实原生界面截图。\n"
            "Shiyi-simulator.app.zip 用于兼容的 iOS 模拟器。\n"
            "模拟器构建仅供本地检查。\n"
            "截图来自 Debug 内存样例档案，没有读取真实用户记录。\n", encoding="utf-8")
    except Exception as exc:
        failure = exc
        report["error"] = str(exc)
        if report["native_tests"] == "not_run":
            report["native_tests"] = "failed"
    finally:
        if RESULT.exists():
            try:
                run(["xcrun", "xcresulttool", "export", "attachments", "--path", str(RESULT),
                     "--output-path", str(ARTIFACTS / "test-attachments"), "--only-failures"], env=env, check=False)
                run(["ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", str(RESULT),
                     str(ARTIFACTS / "Tests.xcresult.zip")], env=env)
            except Exception as exc:
                report["result_packaging_error"] = str(exc)
        if device_id:
            run(["xcrun", "simctl", "shutdown", device_id], env=env, check=False)
        (ARTIFACTS / "result.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
        summary = os.environ.get("GITHUB_STEP_SUMMARY")
        if summary:
            with open(summary, "a", encoding="utf-8") as output:
                output.write(f"## 食宜原生构建\n\n- Xcode: {version}\n- 测试: {report['native_tests']}\n"
                             f"- 原生截图: {len(report['screenshots'])} 张\n- TestFlight 上传: 尚未配置\n")
        print(json.dumps(report, ensure_ascii=False, indent=2), flush=True)
    if failure:
        raise failure


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"Cloud build failed: {exc}", file=sys.stderr)
        sys.exit(1)
