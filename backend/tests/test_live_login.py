"""Exercise email login over real HTTP with disposable PostgreSQL and captured mail."""

import re
import socket
import threading
from contextlib import contextmanager
from time import monotonic, sleep

import httpx
import uvicorn

from app.core.auth_config import get_auth_settings
from app.routes.api_v1_routes import get_email_provider_dependency
from conftest import FakeEmailProvider
from main import app


@contextmanager
def live_client():
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
        server = uvicorn.Server(
            uvicorn.Config(app, log_level="warning", timeout_graceful_shutdown=3)
        )
        worker = threading.Thread(target=server.run, kwargs={"sockets": [listener]}, daemon=True)
        worker.start()
        try:
            deadline = monotonic() + 10
            while not server.started and worker.is_alive() and monotonic() < deadline:
                sleep(0.02)
            assert server.started, "Uvicorn did not start"
            with httpx.Client(base_url=f"http://127.0.0.1:{port}", timeout=5) as client:
                yield client
        finally:
            server.should_exit = True
            worker.join(timeout=10)
            assert not worker.is_alive(), "Uvicorn did not stop"


def test_email_login_success_and_failure_over_http(staging_auth_settings):
    mailbox = FakeEmailProvider()
    app.dependency_overrides[get_auth_settings] = lambda: staging_auth_settings
    app.dependency_overrides[get_email_provider_dependency] = lambda: mailbox
    credentials = {"email": "live-login@example.com", "password": "local test passphrase 123"}

    with live_client() as client:
        register = client.post(
            "/api/v1/auth/register", json={**credentials, "display_name": "Login Test"}
        )
        assert register.status_code == 202
        assert len(mailbox.sent_messages) == 1
        otp = re.search(r"\b\d{6}\b", mailbox.sent_messages[0].text_body)
        assert otp is not None

        assert client.post("/api/v1/auth/login", json=credentials).status_code == 403
        bad_credentials = {**credentials, "password": "incorrect test passphrase"}
        wrong = client.post("/api/v1/auth/login", json=bad_credentials)
        assert wrong.status_code == 401
        assert "access_token" not in wrong.json()

        verified = client.post(
            "/api/v1/auth/verify-email", json={"email": credentials["email"], "otp": otp[0]}
        )
        assert verified.status_code == 200
        signed_in = client.post("/api/v1/auth/login", json=credentials)
        assert signed_in.status_code == 200
        tokens = signed_in.json()
        profile = client.get(
            "/api/v1/users/me", headers={"Authorization": f"Bearer {tokens['access_token']}"}
        )
        assert profile.status_code == 200
        assert profile.json()["email"] == credentials["email"]
        assert client.get("/api/v1/users/me").status_code == 401


def test_only_public_content_is_compressed_over_http():
    with live_client() as client:
        health = client.get("/")
        assert health.status_code == 200
        assert re.fullmatch(r"origin;dur=\d+\.\d", health.headers["server-timing"])
        path = "/sections/?act=bns&page_size=100"
        compressed = client.get(path, headers={"Accept-Encoding": "gzip"})
        plain = client.get(path, headers={"Accept-Encoding": "identity"})
        assert compressed.status_code == plain.status_code == 200
        assert compressed.headers["content-encoding"] == "gzip"
        assert "accept-encoding" in compressed.headers["vary"].lower()
        assert "content-encoding" not in plain.headers
        assert compressed.json() == plain.json()
        account = client.get("/api/v1/users/me", headers={"Accept-Encoding": "gzip"})
        assert account.status_code == 401
        assert "content-encoding" not in account.headers
        assert "server-timing" not in account.headers
