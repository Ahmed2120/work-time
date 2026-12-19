/**
 * Local Admin Dashboard Server + Free FCM Push Relay (Zero Dependencies)
 * Usage: node dashboard_server.js
 * Requires: service-account.json in the project root (downloaded from Firebase Console -> Project Settings -> Service Accounts)
 */

const http = require("http");
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");

const PORT = 8080;
const DOCS_DIR = path.join(__dirname, "docs");
const PROJECT_ID = "worktime-33fa5";

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".svg": "image/svg+xml",
  ".json": "application/json",
  ".ico": "image/x-icon",
};

function findServiceAccount() {
  const candidates = [
    path.join(__dirname, "service-account.json"),
    path.join(__dirname, "functions", "service-account.json"),
  ];
  // Also auto-detect any *-firebase-adminsdk-*.json in root
  try {
    const files = fs.readdirSync(__dirname);
    for (const f of files) {
      if (f.includes("firebase-adminsdk") && f.endsWith(".json")) {
        candidates.unshift(path.join(__dirname, f));
      }
    }
  } catch (_) {}

  for (const p of candidates) {
    if (fs.existsSync(p)) {
      return JSON.parse(fs.readFileSync(p, "utf8"));
    }
  }
  return null;
}

function base64UrlEncode(input) {
  return Buffer.from(input)
    .toString("base64")
    .replace(/=/g, "")
    .replace(/\+/g, "-")
    .replace(/\//g, "_");
}

async function getGoogleAccessToken(sa) {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    })
  );

  const signingInput = `${header}.${claim}`;
  const sign = crypto.createSign("RSA-SHA256");
  sign.update(signingInput);
  const signature = sign
    .sign(sa.private_key, "base64")
    .replace(/=/g, "")
    .replace(/\+/g, "-")
    .replace(/\//g, "_");

  const jwt = `${signingInput}.${signature}`;
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=${jwt}`,
  });

  const data = await res.json();
  if (!res.ok || !data.access_token) {
    throw new Error(data.error_description || "Failed to obtain OAuth2 token");
  }
  return data.access_token;
}

async function sendFcmPush({ token, topic, title, body }) {
  const sa = findServiceAccount();
  if (!sa) {
    throw new Error(
      "ملف service-account.json غير موجود في مجلد المشروع. قم بتحميله من Firebase Console."
    );
  }

  const accessToken = await getGoogleAccessToken(sa);
  const projectId = sa.project_id || PROJECT_ID;

  const message = {
    notification: { title, body },
    android: {
      priority: "HIGH",
      notification: {
        channel_id: "attendance_reminder_channel_v2",
        sound: "default",
      },
    },
  };

  if (topic) {
    message.topic = topic;
  } else if (token) {
    message.token = token;
  } else {
    throw new Error("Either token or topic is required");
  }

  const fcmRes = await fetch(
    `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${accessToken}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ message }),
    }
  );

  const fcmData = await fcmRes.json();
  if (!fcmRes.ok) {
    throw new Error(fcmData.error?.message || `FCM HTTP ${fcmRes.status}`);
  }
  return fcmData;
}

const server = http.createServer(async (req, res) => {
  const reqUrl = req.url.split("?")[0];

  // API endpoint for local Push Notification sending
  if (req.method === "POST" && reqUrl === "/api/send-push") {
    let rawBody = "";
    req.on("data", (chunk) => (rawBody += chunk));
    req.on("end", async () => {
      try {
        const payload = JSON.parse(rawBody || "{}");
        const result = await sendFcmPush(payload);
        res.writeHead(200, { "Content-Type": "application/json; charset=utf-8" });
        res.end(JSON.stringify({ ok: true, result }));
      } catch (err) {
        res.writeHead(400, { "Content-Type": "application/json; charset=utf-8" });
        res.end(JSON.stringify({ ok: false, error: err.message }));
      }
    });
    return;
  }

  // Serve static files from docs/
  const safePath = path.normalize(reqUrl === "/" ? "/index.html" : reqUrl).replace(/^(\.\.[/\\])+/, "");
  const filePath = path.join(DOCS_DIR, safePath);

  if (!filePath.startsWith(DOCS_DIR) || !fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
    res.writeHead(404);
    res.end("Not Found");
    return;
  }

  const ext = path.extname(filePath).toLowerCase();
  res.writeHead(200, { "Content-Type": MIME_TYPES[ext] || "application/octet-stream" });
  fs.createReadStream(filePath).pipe(res);
});

server.listen(PORT, "127.0.0.1", () => {
  console.log(`✅ Work Time Dashboard running at http://localhost:${PORT}`);
  const sa = findServiceAccount();
  if (sa) {
    console.log(`🔔 FCM Push Relay READY (project: ${sa.project_id})`);
  } else {
    console.log("⚠️  service-account.json not found yet — In-App Alerts work, place service-account.json in root to enable instant FCM Push.");
  }
});
