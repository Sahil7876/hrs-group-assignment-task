const test = require("node:test");
const assert = require("node:assert/strict");
const { createApp } = require("../src/server");

test("GET /api/health returns 200 ok", async () => {
  const server = createApp().listen(0);
  const { port } = server.address();
  try {
    const res = await fetch(`http://127.0.0.1:${port}/api/health`);
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.status, "ok");
    assert.equal(body.service, "backend-api");
  } finally {
    server.close();
  }
});
