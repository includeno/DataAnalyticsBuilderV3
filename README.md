# DataAnalyticsBuilderV3

Monorepo layout for the data analytics workflow builder.

## Apps

- `apps/frontend` - React/Vite/Tauri frontend for the DataFlow Engine.
  - `apps/frontend/src-tauri` - Tauri desktop shell and Rust build configuration.
- `apps/backend` - FastAPI/DuckDB backend, backend tests, fixtures, and backend test data.

The root `DataModelBuildeV2-main` and `knime-ui-releases-STS` directories are ignored reference/source directories and are not part of the tracked app layout.

## Project Scripts

- `scripts/build_web.sh` - repository-level web build wrapper; outputs to `apps/frontend/dist`.
- `scripts/build_tauri.sh` - repository-level Tauri desktop build wrapper; outputs bundles under `apps/frontend/src-tauri/target/release/bundle`.
- `apps/backend/scripts` - backend Docker and release helper scripts.

Docker configuration belongs to `apps/backend` because the container image only packages the FastAPI backend. The compose volumes map local backend runtime data to `/app/backend/data` and logs to `/app/backend/logs` inside the container.

Backend data isolation is rooted at `BACKEND_DATA_ROOT` when set, otherwise `apps/backend/data`. `SESSION_STORAGE_DIR` can select a sessions subdirectory, but it must resolve inside the data root.

## Commands

Run app commands from the repository root:

```bash
npm run test:ci
npm run test:frontend
npm run test:backend
npm run dev
npm run build:web
npm run build:tauri
npm run docker:build
npm run docker:compose:up
```
