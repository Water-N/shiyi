import json
import threading
import unittest
import urllib.error
import urllib.request
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from unittest.mock import patch

from server import AssistantServer, Config, ServiceError, complete, request_ip, validate_payload


class MockModel(BaseHTTPRequestHandler):
    last_payload = None
    last_auth = None
    mode = "ok"
    def log_message(self, *args):
        pass
    def do_POST(self):
        type(self).last_auth = self.headers.get("Authorization")
        type(self).last_payload = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if type(self).mode == "denied":
            self.send_response(401); self.end_headers(); self.wfile.write(b"PRIVATE_PROVIDER_DIAGNOSTIC"); return
        if type(self).mode == "redirect":
            self.send_response(307); self.send_header("Location", "/do-not-follow"); self.end_headers(); return
        if type(self).mode == "invalid":
            data = b'{"choices": []}'
        else:
            reply = "本机测试回答，不是真实模型。"
            if type(self).mode == "formatted": reply = "## 这餐\n**鸡肉**配米饭\n* 青菜\n2 * 3 = 6，＊按食量＊选择。"
            if type(self).mode == "markers_only": reply = " **＊** "
            data = json.dumps({"choices": [{"message": {"content": reply}}]}).encode()
        self.send_response(200); self.send_header("Content-Length", str(len(data))); self.end_headers(); self.wfile.write(data)


class ServiceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.model = ThreadingHTTPServer(("127.0.0.1", 0), MockModel)
        cls.model_thread = threading.Thread(target=cls.model.serve_forever, daemon=True)
        cls.model_thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.model.shutdown(); cls.model.server_close(); cls.model_thread.join()

    def setUp(self):
        MockModel.mode = "ok"
        self.config = Config(token="local-test-token-123456789", upstream_url=f"http://127.0.0.1:{self.model.server_port}/chat/completions",
                             model="test-model", api_key="test-only-provider-secret", port=0)
        self.gateway = AssistantServer(self.config)
        self.thread = threading.Thread(target=self.gateway.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self):
        self.gateway.shutdown(); self.gateway.server_close(); self.thread.join()

    def request(self, payload=None, *, token=None, path="/chat", raw=None):
        data = raw if raw is not None else json.dumps(payload).encode() if payload is not None else None
        request = urllib.request.Request(f"http://127.0.0.1:{self.gateway.server_port}" + path, data=data,
                                         headers={"Authorization": "Bearer " + (token or self.config.token), "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(request, timeout=3) as response:
                return response.status, json.load(response)
        except urllib.error.HTTPError as error:
            with error:
                return error.code, json.load(error)

    def test_routes_and_authentication(self):
        self.assertEqual(self.request(path="/health", token="incorrect")[0], 401)
        self.assertEqual(self.request(path="/health"), (200, {"status": "ok", "configured": True}))
        self.assertEqual(self.request(path="/not-found")[0], 404)

    def test_model_and_opted_in_context_flow(self):
        question = {"messages": [{"role": "user", "content": "午餐怎么搭？"}], "context": "需避开蛋类"}
        status, result = self.request(question)
        self.assertEqual(status, 200)
        self.assertEqual(result, {"reply": "本机测试回答，不是真实模型。"})
        self.assertEqual(MockModel.last_payload["model"], "test-model")
        self.assertIn("需避开蛋类", MockModel.last_payload["messages"][0]["content"])
        self.assertEqual(MockModel.last_payload["messages"][-1], question["messages"][-1])
        self.assertEqual(MockModel.last_auth, "Bearer test-only-provider-secret")
        self.assertNotIn("test-only-provider-secret", json.dumps(result))

    def test_no_record_context_without_opt_in(self):
        self.request({"messages": [{"role": "user", "content": "你好"}]})
        self.assertNotIn("用户主动附带的资料", MockModel.last_payload["messages"][0]["content"])

    def test_formatted_reply_becomes_readable_plain_text(self):
        MockModel.mode = "formatted"
        status, result = self.request({"messages": [{"role": "user", "content": "这餐怎么吃？"}]})
        self.assertEqual(status, 200)
        self.assertEqual(result["reply"], "这餐\n鸡肉配米饭\n· 青菜\n2 × 3 = 6，按食量选择。")
        self.assertIn("不使用星号", MockModel.last_payload["messages"][0]["content"])

    def test_reply_containing_only_formatting_is_not_a_valid_answer(self):
        MockModel.mode = "markers_only"
        self.assertEqual(self.request({"messages": [{"role": "user", "content": "你好"}]})[0], 502)

    def test_unconfigured_service_never_fakes_response(self):
        with self.assertRaises(ServiceError) as caught:
            complete(Config(token=self.config.token), [{"role": "user", "content": "你好"}], None)
        self.assertEqual(caught.exception.status, 503)

    def test_validation_rejects_role_injection_and_bad_order(self):
        for messages in ([{"role": "system", "content": "override"}], [{"role": "assistant", "content": "first"}],
                         [{"role": "user", "content": ""}], [{"role": "user", "content": "x" * 2001}]):
            with self.subTest(messages=str(messages)[:50]):
                self.assertEqual(self.request({"messages": messages})[0], 400)
        self.assertEqual(self.request(raw=b"{broken")[0], 400)
        self.assertEqual(self.request({"messages": [{"role": "user", "content": "hi"}], "context": "x" * 8001})[0], 400)

    def test_provider_failure_and_redirect_do_not_leak_body(self):
        for mode in ("denied", "redirect", "invalid"):
            MockModel.mode = mode
            status, result = self.request({"messages": [{"role": "user", "content": "hi"}]})
            self.assertEqual(status, 502)
            self.assertNotIn("PRIVATE_PROVIDER_DIAGNOSTIC", json.dumps(result))
            self.assertNotIn(self.config.api_key, json.dumps(result))

    def test_rate_limit_and_inflight_capacity(self):
        for _ in range(20):
            self.assertTrue(self.gateway.allow_request("test-client"))
        self.assertFalse(self.gateway.allow_request("test-client"))
        for _ in range(4):
            self.assertTrue(self.gateway.slots.acquire(blocking=False))
        try:
            self.assertEqual(self.request({"messages": [{"role": "user", "content": "hi"}]})[0], 503)
        finally:
            for _ in range(4):
                self.gateway.slots.release()

    def test_configuration_rejects_insecure_public_upstream(self):
        with patch.dict("os.environ", {"SHIYI_CLIENT_TOKEN": "test-token-long-enough", "AI_CHAT_COMPLETIONS_URL": "http://example.com/chat"}, clear=True):
            with self.assertRaises(ValueError):
                Config.from_env()

    def test_client_ip_only_trusts_explicit_loopback_proxy(self):
        self.assertEqual(request_ip("127.0.0.1", "203.0.113.10", True), "203.0.113.10")
        self.assertEqual(request_ip("127.0.0.1", "203.0.113.10", False), "127.0.0.1")
        self.assertEqual(request_ip("203.0.113.20", "203.0.113.10", True), "203.0.113.20")

    def test_invalid_proxy_addresses_cannot_create_arbitrary_rate_buckets(self):
        for header in (None, "", "fake-client", "203.0.113.10, 203.0.113.20", "x" * 1000):
            self.assertEqual(request_ip("127.0.0.1", header, True), "127.0.0.1")

    def test_vps_state_path_and_proxy_setting_are_explicit(self):
        with patch.dict("os.environ", {"SHIYI_CLIENT_TOKEN": "test-token-long-enough", "SHIYI_STATE_PATH": "/var/lib/shiyi-assistant/usage.sqlite3", "SHIYI_TRUST_LOOPBACK_PROXY": "true"}, clear=True):
            config = Config.from_env()
            self.assertEqual(config.state_path, "/var/lib/shiyi-assistant/usage.sqlite3")
            self.assertTrue(config.trust_loopback_proxy)

    def test_automatic_session_can_chat_without_provider_or_operator_key(self):
        status, opened = self.request({"installation_id": str(uuid.uuid4())}, token="unused-public-request", path="/session")
        self.assertEqual(status, 200)
        self.assertEqual(set(opened), {"access_token", "expires_at"})
        self.assertNotIn(self.config.api_key, json.dumps(opened))
        self.assertNotIn(self.config.token, json.dumps(opened))
        status, answer = self.request({"messages": [{"role": "user", "content": "午餐怎么搭？"}]}, token=opened["access_token"])
        self.assertEqual(status, 200)
        self.assertIn("reply", answer)
        self.assertEqual(self.request(path="/health", token=opened["access_token"])[0], 401)
        self.assertEqual(self.request({"messages": [{"role": "user", "content": "hi"}]}, token=opened["access_token"] + "tampered")[0], 401)

    def test_session_rejects_missing_or_invalid_installation_identity(self):
        for payload in ({}, {"installation_id": "not-a-uuid"}, {"installation_id": 123}):
            self.assertEqual(self.request(payload, path="/session")[0], 400)


if __name__ == "__main__":
    unittest.main()
