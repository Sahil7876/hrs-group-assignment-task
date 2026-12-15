from fastapi.testclient import TestClient
from app import app

client = TestClient(app)


def test_ai_health():
    response = client.get("/ai/health")
    assert response.status_code == 200
    assert response.json()["status"] == "ok"
