from fastapi import FastAPI, Header
import os

app = FastAPI(title="HRS Platform AI Service")


@app.get("/ai/health")
def health():
    return {"status": "ok", "service": "ai-service"}


@app.post("/ai/infer")
def infer(
    payload: dict,
    x_verified_tenant_id: str | None = Header(default=None),
    x_tenant_id: str | None = Header(default=None),
):
    tenant = x_verified_tenant_id or (
        x_tenant_id if os.getenv("ENV") != "production" else None
    ) or "unauthenticated"
    return {"tenant": tenant, "prediction": "ok", "input_keys": list(payload.keys())}
