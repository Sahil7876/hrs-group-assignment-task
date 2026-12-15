const http = require("node:http");

function createServer() {
  return http.createServer((req, res) => {
    if (req.url === "/health") {
      res.writeHead(200, { "Content-Type": "application/json" });
      res.end(JSON.stringify({ status: "ok", service: "frontend" }));
      return;
    }
    res.writeHead(200, { "Content-Type": "text/html" });
    res.end("<h1>HRS Multi-Tenant Platform</h1>");
  });
}

if (require.main === module) {
  const port = process.env.PORT || 8080;
  createServer().listen(port, () => console.log(`Frontend listening on ${port}`));
}

module.exports = { createServer };
