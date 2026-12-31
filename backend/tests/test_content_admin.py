from datetime import timedelta
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from app.core.jwt_tokens import create_access_token
from app.core.password_hashing import hash_password
from app.db.account_models import User, UserCredential, UserSession, utcnow
from app.db.pg_database import get_pg_session_factory
from main import app


def account(role, number, settings):
    with get_pg_session_factory()() as db:
        user = User(public_user_id=f"NM{number:06}", display_name=role,
                    email=f"admin-test-{number}@example.com", role=role, email_verified=True)
        db.add(user)
        db.flush()
        db.add(UserCredential(user_id=user.id, password_hash=hash_password("admin-test-password")))
        session = UserSession(user_id=user.id, refresh_token_hash=uuid4().hex,
                              expires_at=utcnow() + timedelta(hours=1))
        db.add(session)
        db.flush()
        token, _ = create_access_token(user_id=user.id, session_id=session.id,
                                       role=user.role, settings=settings)
        db.commit()
    return {"Authorization": f"Bearer {token}"}


def test_content_review_and_visibility(staging_auth_settings):
    main = account("admin", 301, staging_auth_settings)
    editor = account("content_admin", 302, staging_auth_settings)
    other = account("content_admin", 303, staging_auth_settings)
    reader = account("user", 304, staging_auth_settings)
    client = TestClient(app)
    section = "/api/v1/admin/content/bns/103/en"
    queue = "/api/v1/admin/requests"
    public = "/api/v1/content/approved"

    assert client.get(section, headers=reader).status_code == 403
    assert client.get(section, headers=editor).json()["base_id"] is None
    document = {"heading": "Reviewed heading", "blocks": [
        {"kind": "text", "text": "Opening line."},
        {"kind": "subsection", "marker": "(1)", "text": "Subsection."},
        {"kind": "clause", "marker": "(a)", "text": "Clause."},
        {"kind": "subclause", "marker": "(i)", "text": "Subclause."},
        {"kind":"text","text":"Explanation.","parent":1},
    ]}
    payload = {"document": document, "reason": "Corrected layout"}
    first = client.post(section, headers=editor, json=payload)
    second = client.post(section, headers=other, json=payload)
    assert first.status_code == second.status_code == 201
    revision = first.json()
    assert revision["before"]["heading"] != document["heading"]
    assert client.get(public).json() == []
    assert [row["id"] for row in client.get(queue, headers=editor).json()] == [revision["id"]]
    assert len(client.get(queue, headers=main).json()) == 2
    assert client.get("/api/v1/admin/stats", headers=editor).status_code == 403
    path = f"{queue}/{revision['id']}/review"
    assert client.post(path, headers=editor, json={"action": "approve"}).status_code == 403
    assert client.post(path, headers=main, json={"action": "approve"}).status_code == 200
    assert client.post(path, headers=main, json={"action": "reject"}).status_code == 409
    stale = f"{queue}/{second.json()['id']}/review"
    assert client.post(stale, headers=main, json={"action": "approve"}).status_code == 409
    assert client.post(stale, headers=main, json={"action": "reject", "note": "Outdated"}).status_code == 200
    published = client.get(public).json()
    assert len(published) == 1 and published[0]["document"]["heading"] == document["heading"]
    assert published[0]["document"]["blocks"][-2]["marker"] == "(i)"
    assert published[0]["document"]["blocks"][-1]["parent"] == 1
    assert client.get(section, headers=editor).json()["base_id"] == revision["id"]
    assert client.get("/admin/").status_code == 404


def test_main_admin_accounts(staging_auth_settings):
    main = account("admin", 301, staging_auth_settings)
    editor = account("content_admin", 302, staging_auth_settings)
    reader = account("user", 303, staging_auth_settings)
    client = TestClient(app)
    path = "/api/v1/admin/accounts/NM000303"
    suspend = {"admin_password": "admin-test-password", "action": "suspend", "confirmation": "NM000303", "reason": "Test suspension"}
    assert client.post(path, headers=editor, json=suspend).status_code == 403
    assert client.post(path, headers=main, json=suspend).json()["status"] == "suspended"
    assert client.get("/api/v1/users/me", headers=reader).status_code == 403
    assert client.post(path, headers=main, json={**suspend, "action": "delete"}).json()["status"] == "deleted"
    rows = client.get("/api/v1/admin/accounts", headers=main).json()
    deleted = next(row for row in rows if row["id"] == "NM000303")
    assert deleted["display_name"] == "Deleted User"
    assert deleted["email"].endswith("@anonymized.invalid")


def test_reserved_access(staging_auth_settings):
    client = TestClient(app)
    main = account("admin", 1, staging_auth_settings)
    editor = account("content_admin", 41, staging_auth_settings)
    reader = account("user", 301, staging_auth_settings)
    url = "/api/v1/admin/accounts"
    rows = client.get(url, headers=main).json()
    key = next(row["account_key"] for row in rows if row["id"] == "NM000301")

    def grant(token, number, action, target=key):
        public_id = f"NM{number:06d}"
        return client.post(f"{url}/{public_id}", headers=token, json={
            "admin_password": "admin-test-password", "action": action, "confirmation": public_id, "account_key": target, "reason": "Grant access",
        })

    assert grant(editor, 301, "admin").status_code == 403
    assert grant(reader, 301, "tester").status_code == 403
    assert grant(main, 1, "user").status_code == 409
    assert grant(main, 301, "admin", "stale").status_code == 409
    assert grant(main, 301, "tester").json()["id"] == "NM000151"
    assert client.get(url, headers=reader).status_code == 401
    assert grant(main, 151, "content_admin").json()["id"] == "NM000042"
    assert grant(main, 42, "admin").json()["id"] == "NM000002"
    assert grant(main, 2, "user").json()["id"] == "NM000301"
    assert grant(main, 301, "tester").json()["id"] == "NM000151"
    stats = client.get("/api/v1/admin/stats", headers=main).json()
    assert stats["active_accounts_by_role"] == {"admin": 1, "content_admin": 1, "tester": 1}


@pytest.mark.parametrize("access,first,last", [
    ("admin", 2, 40),
    ("content_admin", 41, 150),
    ("tester", 151, 300),
])
def test_reserved_range_limit(staging_auth_settings, access, first, last):
    client = TestClient(app)
    main = account("admin", 1, staging_auth_settings)
    url = "/api/v1/admin/accounts"
    account("user", 301, staging_auth_settings)
    account("user", 302, staging_auth_settings)
    keys = {row["id"]: row["account_key"] for row in client.get(url, headers=main).json()}
    with get_pg_session_factory().begin() as db:
        for number in range(first, last):
            db.add(User(public_user_id=f"NM{number:06d}", display_name="Reserved",
                        email=f"slot{number}@example.com", email_verified=True,
                        is_testing_account=access == "tester",
                        role="user" if access == "tester" else access))

    def assign(public_id):
        return client.post(f"{url}/{public_id}", headers=main, json={
            "admin_password": "admin-test-password", "action": access, "confirmation": public_id, "account_key": keys[public_id],
            "reason": "Fill reserved range",
        })

    assert assign("NM000301").json()["id"] == f"NM{last:06d}"
    response = assign("NM000302")
    assert response.status_code == 409
    assert "in use" in response.json()["detail"]


def test_account_search(staging_auth_settings):
    client = TestClient(app)
    main = account("admin", 1, staging_auth_settings)
    editor = account("content_admin", 41, staging_auth_settings)
    path = "/api/v1/admin/accounts/search"
    with get_pg_session_factory().begin() as db:
        for number in range(301, 360):
            db.add(User(public_user_id=f"NM{number:06d}", display_name=f"Reader_{number}",
                        email=f"mail{number}@example.com"))
    assert client.post(path, headers=editor, json={"query": "mail"}).status_code == 403
    for term in [" READER_359 ", "Mail359@", "nm000359"]:
        rows = client.post(path, headers=main, json={"query": term}).json()
        assert [row["id"] for row in rows] == ["NM000359"]
        assert rows[0]["account_key"]
    assert client.post(path, headers=main, json={"query": "%"}).json() == []
    assert len(client.post(path, headers=main, json={"query": "Reader", "offset": 50}).json()) == 9


def test_daily_traffic(staging_auth_settings, monkeypatch):
    from app.services.account_common import _record_security_event
    monkeypatch.setenv("RENDER_EXTERNAL_HOSTNAME", "nyaya-mitra-dpho.onrender.com")
    main = account("admin", 1, staging_auth_settings)
    editor = account("content_admin", 41, staging_auth_settings)
    url = "/api/v1/admin/traffic"
    with TestClient(app) as client:
        assert client.get(url, headers=editor).status_code == 403
        assert client.get("/", headers=main).status_code == 200
        client.get("/api/v1/content/approved")
        app.state.traffic.flush()
        app.state.traffic.record(503, 1.5)
        app.state.traffic.flush()
        with get_pg_session_factory().begin() as db:
            user = db.query(User).filter_by(role="admin").one()
            for event in ["login_success", "login_success", "registration_created"]:
                _record_security_event(db, user_id=user.id, event_type=event, status="success")
            _record_security_event(db, user_id=user.id, event_type="login_success",
                                   status="success", metadata={"new_account": True})
            monkeypatch.setenv("RENDER_EXTERNAL_HOSTNAME", "nyaya-mitra-api-preview.onrender.com")
            _record_security_event(db, user_id=user.id, event_type="registration_created", status="success")
        assert client.get(url, headers=main).json()["days"][-1]["requests"] is None
        monkeypatch.setenv("RENDER_EXTERNAL_HOSTNAME", "nyaya-mitra-dpho.onrender.com")
        report = client.get(url, headers=main).json()
        assert report["source"] == "production"
        days = report["days"]
        assert days[-1]["logins"] == 3
        assert days[-1]["people"] == 1
        assert len(days) == 7
        assert days[0]["requests"] is None
        assert days[-1]["requests"] == 2
        assert days[-1]["errors"] == 1
        assert days[-1]["slow"] >= 1
        assert days[-1]["signups"] == 2


def test_video_assignment_and_taps(staging_auth_settings, monkeypatch):
    from app.routes import videos
    from fastapi import HTTPException

    client = TestClient(app)
    editor = account("content_admin", 41, staging_auth_settings)
    main = account("admin", 1, staging_auth_settings)
    reader = account("user", 301, staging_auth_settings)
    url = "/api/v1/admin/videos/"
    key = "abcdEF12345"
    payload = {"act": "bns", "sections": "101-103, 103", "link": "https://youtu.be/" + key}
    monkeypatch.setattr(videos, "verify_videos", lambda ids: {k: "Explanation" for k in ids if k == key})
    assert client.post(url+"preview", headers=reader, json=payload).status_code == 403
    assert client.get(url+"analytics", headers=editor).status_code == 403
    assert client.post(url+"preview", headers=editor, json=dict(payload, link="https://youtu.be/00000000000")).status_code == 422
    with pytest.raises(HTTPException):
        videos.video_id("https://youtube.com.example.com/watch?v=" + key)
    def preview(data):
        response = client.post(url+"preview", headers=editor, json=data)
        assert response.status_code == 200, response.text
        return response.json()

    def publish(data, plan):
        return client.post(url+"publish", headers=editor, json=dict(data, versions=plan["versions"]))

    first = preview(payload)
    assert first["add"] == ["101","102","103"]
    assert publish(payload, first).json() == {"changed": 3}
    assert publish(payload, first).status_code == 409
    assert len(client.get("/api/v1/videos").json()) == 3
    assert preview(dict(payload,sections="103-104"))["skip"] == ["103"]
    tap = dict(id=str(uuid4()),act="bns",section="103",target="video",video=key)
    for _ in range(2):
        assert client.post("/api/v1/videos/taps",json=tap).status_code == 200
    report = client.get(url+"analytics",headers=main).json()
    assert sum(report["daily"].values()) == sum(report["weekly"].values()) == 1
    assert report["sections"] == [["BNS 103",1]]
    assert "103" not in report["coverage"]["bns"]["missing"]
    remove = dict(act="bns",sections="103",remove=True)
    assert publish(remove,preview(remove)).json()["changed"] == 1
    assert len(client.get("/api/v1/videos").json()) == 2
    assert client.post("/api/v1/videos/taps",json=dict(tap,id=str(uuid4()),target="channel",video=None)).status_code == 200


def test_video_channel_and_privacy(monkeypatch):
    from app.routes import videos
    from fastapi import HTTPException
    import httpx

    monkeypatch.delenv("YOUTUBE_API_KEY", raising=False)
    with pytest.raises(HTTPException) as unavailable:
        videos.verify_videos(["abcdEF12345"])
    assert unavailable.value.status_code == 503

    def item(video, channel, privacy):
        return {"id": video, "snippet": {"channelId": channel, "title": "Explanation"},
                "status": {"privacyStatus": privacy, "uploadStatus": "processed"}}

    def google(url, **options):
        assert options["headers"]["X-Goog-Api-Key"] == "fake"
        return httpx.Response(200, request=httpx.Request("GET", url), json={"items": [
            item("abcdEF12345", videos.CHANNEL, "public"),
            item("abcdEF12346", "other", "public"),
            item("abcdEF12347", videos.CHANNEL, "private"),
        ]})

    monkeypatch.setenv("YOUTUBE_API_KEY", "fake")
    monkeypatch.setattr(videos.httpx, "get", google)
    assert videos.verify_videos(["abcdEF12345", "abcdEF12346", "abcdEF12347"]) == {
        "abcdEF12345": "Explanation"
    }
