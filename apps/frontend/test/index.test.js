const test = require("node:test");
const assert = require("node:assert/strict");
const { createServer } = require("../src/index");

test("GET /health returns 200 ok", async () => {
  const server = createServer().listen(0);
  const { port } = server.address();
  try {
    const res = await fetch(`http://127.0.0.1:${port}/health`);
    assert.equal(res.status, 200);
    const body = await res.json();
    assert.equal(body.status, "ok");
  } finally {
    server.close();
  }
});
