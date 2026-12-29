import express, { Request, Response } from "express";
import { Server } from "http";
import { QueueServiceClient, DequeuedMessageItem } from "@azure/storage-queue";
import { SecretClient } from "@azure/keyvault-secrets";
import { DefaultAzureCredential } from "@azure/identity";

// Configuration
const HTTP_PORT = parseInt(process.env.PORT || "3001", 10);
const ENVIRONMENT = process.env.ENVIRONMENT || "unknown";
const QUEUE_NAME = process.env.AZURE_STORAGE_QUEUE_NAME || "jobs";
const KEY_VAULT_URL = process.env.AZURE_KEY_VAULT_URL || "";
const STORAGE_CONNECTION_STRING = process.env.AZURE_STORAGE_CONNECTION_STRING || "";
const POLL_INTERVAL_MS = parseInt(process.env.POLL_INTERVAL_MS || "5000", 10);
const MAX_MESSAGES_PER_POLL = 16;
const VISIBILITY_TIMEOUT_SECONDS = 60;

interface Job {
  id: string;
  task: string;
  payload: Record<string, unknown>;
  createdAt: string;
  source: string;
  environment: string;
}

let isShuttingDown = false;
let secretClient: SecretClient | null = null;
let processedCount = 0;
let server: Server | null = null;

// ── HTTP server ───────────────────────────────────────────────────────────────
// Exposes internal endpoints so the API can reach this worker via the
// Container Apps environment's internal networking.

const app = express();
app.use(express.json());

app.get("/health", (_req: Request, res: Response) => {
  res.json({
    status: "healthy",
    service: "worker",
    environment: ENVIRONMENT,
    timestamp: new Date().toISOString(),
  });
});

app.get("/status", (_req: Request, res: Response) => {
  res.json({
    service: "worker",
    status: isShuttingDown ? "shutting_down" : "running",
    environment: ENVIRONMENT,
    queue: QUEUE_NAME,
    processedCount,
    timestamp: new Date().toISOString(),
  });
});

function startHttpServer(): void {
  server = app.listen(HTTP_PORT, () => {
    console.log(`[INFO] Worker HTTP server started on port ${HTTP_PORT}`);
  });
}

// ── Key Vault ─────────────────────────────────────────────────────────────────

async function initializeKeyVault(): Promise<void> {
  if (!KEY_VAULT_URL) return;
  try {
    const credential = new DefaultAzureCredential();
    secretClient = new SecretClient(KEY_VAULT_URL, credential);
    console.log(`[INFO] Connected to Azure Key Vault: ${KEY_VAULT_URL}`);

    // Demonstrate pulling a secret from Key Vault at runtime using the SDK,
    // mirroring the API's database-connection-string read.
    const apiKey = await secretClient.getSecret("external-api-key");
    console.log(
      `[INFO] Fetched external-api-key from Key Vault (${apiKey.value?.length ?? 0} chars)`,
    );
  } catch (error) {
    console.warn(`[WARN] Key Vault operation failed: ${error}`);
  }
}

// ── Job processing ────────────────────────────────────────────────────────────

async function processJob(job: Job): Promise<void> {
  const startTime = Date.now();
  console.log(`[INFO] Processing job: id=${job.id}, task=${job.task}, source=${job.source}`);

  switch (job.task) {
    case "process-data":
      await sleep(randomBetween(500, 2000));
      break;
    case "send-notification":
      await sleep(randomBetween(200, 1000));
      break;
    case "generate-report":
      await sleep(randomBetween(1000, 5000));
      break;
    default:
      await sleep(randomBetween(100, 500));
      break;
  }

  processedCount++;
  const duration = Date.now() - startTime;
  console.log(`[INFO] Job completed: id=${job.id}, task=${job.task}, duration=${duration}ms`);
}

function parseMessage(message: DequeuedMessageItem): Job | null {
  try {
    const decoded = Buffer.from(message.messageText, "base64").toString("utf-8");
    return JSON.parse(decoded) as Job;
  } catch {
    try {
      return JSON.parse(message.messageText) as Job;
    } catch {
      console.error(`[ERROR] Failed to parse message: ${message.messageId}`);
      return null;
    }
  }
}

async function pollQueue(
  queueClient: ReturnType<QueueServiceClient["getQueueClient"]>,
): Promise<void> {
  while (!isShuttingDown) {
    try {
      const response = await queueClient.receiveMessages({
        numberOfMessages: MAX_MESSAGES_PER_POLL,
        visibilityTimeout: VISIBILITY_TIMEOUT_SECONDS,
      });

      if (response.receivedMessageItems.length === 0) {
        await sleep(POLL_INTERVAL_MS);
        continue;
      }

      console.log(`[INFO] Received ${response.receivedMessageItems.length} message(s)`);

      const results = await Promise.allSettled(
        response.receivedMessageItems.map(async (message) => {
          const job = parseMessage(message);
          if (!job) {
            console.warn(`[WARN] Deleting unparseable message: ${message.messageId}`);
            await queueClient.deleteMessage(message.messageId, message.popReceipt);
            return;
          }
          try {
            await processJob(job);
            await queueClient.deleteMessage(message.messageId, message.popReceipt);
          } catch (error) {
            console.error(`[ERROR] Failed to process job ${job.id}: ${error}`);
          }
        }),
      );

      const failures = results.filter((r) => r.status === "rejected");
      if (failures.length > 0) {
        console.warn(`[WARN] ${failures.length} message(s) failed processing`);
      }
    } catch (error) {
      console.error(`[ERROR] Queue polling error: ${error}`);
      await sleep(POLL_INTERVAL_MS * 2);
    }
  }
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function randomBetween(min: number, max: number): number {
  return Math.floor(Math.random() * (max - min + 1)) + min;
}

// ── Shutdown ──────────────────────────────────────────────────────────────────

function shutdown(signal: string): void {
  console.log(`[INFO] Received ${signal}, shutting down gracefully...`);
  isShuttingDown = true;
  setTimeout(() => {
    console.log("[INFO] Forced shutdown");
    process.exit(0);
  }, 25_000).unref();
}

process.on("SIGTERM", () => shutdown("SIGTERM"));
process.on("SIGINT", () => shutdown("SIGINT"));

// ── Entry point ───────────────────────────────────────────────────────────────

async function main(): Promise<void> {
  console.log(`[INFO] Worker starting...`);
  console.log(`[INFO] Environment: ${ENVIRONMENT}`);
  console.log(`[INFO] Queue: ${QUEUE_NAME}`);
  console.log(`[INFO] Poll interval: ${POLL_INTERVAL_MS}ms`);

  if (!STORAGE_CONNECTION_STRING) {
    console.error("[FATAL] AZURE_STORAGE_CONNECTION_STRING is not set");
    process.exit(1);
  }

  await initializeKeyVault();

  // Start HTTP server for internal service-to-service calls (non-blocking)
  startHttpServer();

  const queueServiceClient = QueueServiceClient.fromConnectionString(STORAGE_CONNECTION_STRING);
  const queueClient = queueServiceClient.getQueueClient(QUEUE_NAME);
  await queueClient.createIfNotExists();

  console.log(`[INFO] Connected to Azure Storage Queue: ${QUEUE_NAME}`);
  console.log(`[INFO] Worker ready, polling for messages...`);

  await pollQueue(queueClient);

  server?.close();
  server?.closeIdleConnections();
  console.log("[INFO] Worker stopped");
}

main().catch((error) => {
  console.error(`[FATAL] Worker failed: ${error}`);
  process.exit(1);
});
