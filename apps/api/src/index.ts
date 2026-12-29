import express, { Request, Response } from "express";
import { QueueServiceClient } from "@azure/storage-queue";
import { SecretClient } from "@azure/keyvault-secrets";
import { DefaultAzureCredential } from "@azure/identity";
import { randomUUID } from "crypto";
import path from "path";

// Configuration from environment variables
const PORT = parseInt(process.env.PORT || "3000", 10);
const ENVIRONMENT = process.env.ENVIRONMENT || "unknown";
const QUEUE_NAME = process.env.AZURE_STORAGE_QUEUE_NAME || "jobs";
const KEY_VAULT_URL = process.env.AZURE_KEY_VAULT_URL || "";
const STORAGE_CONNECTION_STRING = process.env.AZURE_STORAGE_CONNECTION_STRING || "";
// Worker internal URL — set by Terraform to the worker's Container Apps internal hostname
const WORKER_URL = process.env.WORKER_URL || "";

const app = express();
app.use(express.json());
app.use(express.static(path.join(__dirname, "../public")));

const startTime = new Date();

let queueClient: ReturnType<QueueServiceClient["getQueueClient"]> | null = null;
let secretClient: SecretClient | null = null;

async function initializeClients(): Promise<void> {
  // Queue client — connection string is fetched from Key Vault by the Container Apps
  // runtime and injected as AZURE_STORAGE_CONNECTION_STRING at startup.
  if (STORAGE_CONNECTION_STRING) {
    const queueServiceClient = QueueServiceClient.fromConnectionString(STORAGE_CONNECTION_STRING);
    queueClient = queueServiceClient.getQueueClient(QUEUE_NAME);
    await queueClient.createIfNotExists();
    console.log(`[INFO] Connected to Azure Storage Queue: ${QUEUE_NAME}`);
  } else {
    console.warn("[WARN] AZURE_STORAGE_CONNECTION_STRING not set");
  }

  // Key Vault client authenticated via Managed Identity (DefaultAzureCredential
  // picks up the AZURE_CLIENT_ID env var to select the correct user-assigned identity).
  if (KEY_VAULT_URL) {
    try {
      const credential = new DefaultAzureCredential();
      secretClient = new SecretClient(KEY_VAULT_URL, credential);
      console.log(`[INFO] Connected to Azure Key Vault: ${KEY_VAULT_URL}`);

      // Demonstrate pulling a secret from Key Vault at runtime using the SDK.
      // The database connection string is only in Key Vault — never in env or image.
      const dbSecret = await secretClient.getSecret("database-connection-string");
      console.log(
        `[INFO] Fetched database-connection-string from Key Vault (${dbSecret.value?.length ?? 0} chars)`,
      );
    } catch (error) {
      console.warn(`[WARN] Key Vault operation failed: ${error}`);
    }
  }
}

// GET /api/info - Service info (dashboard at "/" reads this)
app.get("/api/info", (_req: Request, res: Response) => {
  const uptime = Math.floor((Date.now() - startTime.getTime()) / 1000);
  res.json({
    service: "api",
    status: "running",
    environment: ENVIRONMENT,
    version: "1.0.0",
    uptime_seconds: uptime,
    timestamp: new Date().toISOString(),
    endpoints: {
      health: "GET /health",
      createJob: "POST /jobs",
      workerStatus: "GET /worker/status",
    },
  });
});

// GET /health - Health check
app.get("/health", (_req: Request, res: Response) => {
  res.status(200).json({
    status: "healthy",
    checks: {
      queue: queueClient ? "connected" : "not configured",
      keyVault: secretClient ? "connected" : "not configured",
      worker: WORKER_URL ? WORKER_URL : "not configured",
    },
    timestamp: new Date().toISOString(),
  });
});

// POST /jobs - Enqueue a background job
app.post("/jobs", async (req: Request, res: Response) => {
  if (!queueClient) {
    res.status(503).json({ error: "Queue service not available" });
    return;
  }

  try {
    const jobId = randomUUID();
    const job = {
      id: jobId,
      task: req.body.task || "default",
      payload: req.body.payload || req.body.data || {},
      createdAt: new Date().toISOString(),
      source: "api",
      environment: ENVIRONMENT,
    };

    const messageText = Buffer.from(JSON.stringify(job)).toString("base64");
    const result = await queueClient.sendMessage(messageText);

    console.log(`[INFO] Job enqueued: id=${jobId}, task=${job.task}, messageId=${result.messageId}`);

    res.status(201).json({
      jobId,
      status: "queued",
      messageId: result.messageId,
      task: job.task,
      createdAt: job.createdAt,
    });
  } catch (error) {
    console.error(`[ERROR] Failed to enqueue job: ${error}`);
    res.status(500).json({
      error: "Failed to create job",
      message: error instanceof Error ? error.message : String(error),
    });
  }
});

// GET /worker/status - Proxy to worker's internal HTTP endpoint.
// Demonstrates service-to-service communication over the Container Apps
// environment's internal networking — the worker URL is never publicly reachable.
app.get("/worker/status", async (_req: Request, res: Response) => {
  if (!WORKER_URL) {
    res.status(503).json({ error: "WORKER_URL not configured" });
    return;
  }

  try {
    const response = await fetch(`${WORKER_URL}/status`, {
      signal: AbortSignal.timeout(5000),
    });

    if (!response.ok) {
      res.status(502).json({ error: `Worker returned ${response.status}` });
      return;
    }

    const data = await response.json();
    res.json(data);
  } catch (error) {
    console.error(`[ERROR] Failed to reach worker at ${WORKER_URL}: ${error}`);
    res.status(502).json({
      error: "Failed to reach worker",
      workerUrl: WORKER_URL,
      message: error instanceof Error ? error.message : String(error),
    });
  }
});

// Graceful shutdown
let server: ReturnType<typeof app.listen>;

function shutdown(signal: string): void {
  console.log(`[INFO] Received ${signal}, shutting down gracefully...`);
  server?.close(() => {
    console.log("[INFO] Server closed");
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 10_000);
}

process.on("SIGTERM", () => shutdown("SIGTERM"));
process.on("SIGINT", () => shutdown("SIGINT"));

async function main(): Promise<void> {
  await initializeClients();

  server = app.listen(PORT, () => {
    console.log(`[INFO] API server started on port ${PORT}`);
    console.log(`[INFO] Environment: ${ENVIRONMENT}`);
    console.log(`[INFO] Queue: ${QUEUE_NAME}`);
    console.log(`[INFO] Worker URL: ${WORKER_URL || "not configured"}`);
  });
}

main().catch((error) => {
  console.error(`[FATAL] Failed to start API: ${error}`);
  process.exit(1);
});
