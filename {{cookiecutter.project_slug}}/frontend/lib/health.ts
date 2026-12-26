type HealthResponse = { status: "ok" };

function isHealthy(data: unknown): data is HealthResponse {
  return typeof data === "object" && data !== null &&
    "status" in data && data.status === "ok";
}

export async function checkBackend(): Promise<boolean> {
  try {
    const response = await fetch(`${process.env.DJANGO_URL}/api/health/`, {
      cache: "no-store",
      signal: AbortSignal.timeout(3000),
    });
    return response.ok && isHealthy(await response.json());
  } catch {
    return false;
  }
}
