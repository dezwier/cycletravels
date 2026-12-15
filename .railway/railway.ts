// Cycle Travels' Railway services, as code (Railway Infrastructure as Code; replaces railway.toml).
// It owns only the services built from this repo: the database and every variable stay in the
// Railway dashboard. Taking a service out of this file deletes it on the next apply.
//
// Nothing applies on a push. After changing this file:
//   railway link --project e6aae756-95ae-41c3-a72c-5f282b1c41b9 --environment staging
//   railway config plan     # what would change
//   railway config apply
// Production: make promote plans it before moving main and applies it after (learnfromdata
// shared/deploy README, "Railway services").
import { defineRailway, github, project, service } from "railway/iac";

export const partial = "cycletravels";

export default defineRailway((ctx) => {
  const staging = ctx.isEnvironment("staging");
  // Staging deploys development, production deploys main (make promote).
  const cycletravels = github("dezwier/cycletravels", {
    branch: staging ? "development" : "main",
    checkSuites: false,
    rootDirectory: "/backend",
  });
  const region = "europe-west4-drams3a";
  // Railpack builds backend/ (no Dockerfile).
  const railpack = { buildEnvironment: "V3", builder: "RAILPACK" } as const;

  // Start command: the Procfile's web line. It sleeps when idle.
  const api = service("api", {
    source: cycletravels,
    // Production's API still builds on the older build environment.
    build: staging ? railpack : { builder: "RAILPACK" },
    preDeploy: "python -m alembic upgrade head",
    replicas: { [region]: 1 },
    deploy: { limitOverride: { containers: { cpu: 24, memoryBytes: 2000000000 } }, sleepApplication: true },
    networking: { privateNetworkEndpoint: "cycletravels" },
  });
  const worker = service("worker", {
    source: cycletravels,
    build: railpack,
    start: "python -m app.workers.activity_sync_worker",
    replicas: { [region]: 1 },
    deploy: { limitOverride: { containers: { cpu: 24, memoryBytes: 1000000000 } } },
    networking: { privateNetworkEndpoint: "activity-sync" },
  });
  // The shared lfd-jobs scheduler (backend/app/crons/crons.yaml) runs the due jobs.
  const cron = service("cron", {
    source: cycletravels,
    build: railpack,
    start: "python -m app.crons.scheduler",
    replicas: { [region]: 1 },
    deploy: { cronSchedule: "*/15 * * * *", restartPolicyType: "NEVER" },
  });

  // The project id pins the file to this project (deploy promote reads it too).
  return project("cycletravels", {
    id: "e6aae756-95ae-41c3-a72c-5f282b1c41b9",
    variables: { managed: false },
    resources: [api, worker, cron],
  });
});
