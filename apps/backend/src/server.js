const express = require("express");

function createApp() {
  const app = express();
  app.use(express.json());

  app.get("/api/health", (req, res) => {
    res.status(200).json({ status: "ok", service: "backend-api" });
  });

  app.get("/api/tenants", (req, res) => {
    // Prefer gateway/JWT-verified tenant claim over raw client header
    const tenantId =
      req.headers["x-verified-tenant-id"] ||
      (process.env.NODE_ENV !== "production" ? req.headers["x-tenant-id"] : null) ||
      "unauthenticated";
    res.status(200).json({ tenant: tenantId, status: "active" });
  });

  return app;
}

if (require.main === module) {
  const port = process.env.PORT || 8081;
  createApp().listen(port, () => console.log(`Backend listening on ${port}`));
}

module.exports = { createApp };
