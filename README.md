# LogChain Audit Integrity — Private blockchain audit-log integrity

Connect an existing application's logs to a local integrity dashboard backed by a private Ethereum blockchain. LogChain preserves original log contents, anchors SHA-256 commitments, detects observed edits/deletions, and keeps an incident timeline even when a log is restored.

**Create account → connect a log source → forward live logs → verify → retain tamper/restoration history.**

The default network has one Clique validator. Optional observer nodes replicate the ledger; they are not additional validators. Python, SQLite and the included dashboard provide the local workflow without MongoDB or cloud accounts.

## Start

On Ubuntu, install Python 3.12 and its venv support. Clone `https://github.com/vijay-1806/LogChain-Audit-Integrity.git` and open its folder:

```bash
bash scripts/start_local.sh
```

The launcher installs Python dependencies, downloads pinned Geth 1.13.15, creates fresh private-network keys on first use, deploys the existing Solidity V3 contract, and starts the dashboard:

**http://127.0.0.1:8080**

Open **Create account**, enter your name/email/password, then configure your application's log source during registration. Email identifies a local account; there is no email verification or delivery service.

Choose **Watch an existing log file** for the full external tamper-monitoring flow. Enter its absolute path and select plain text, JSON Lines or a structured JSON event array. Download the supplied agent and source-specific connection config, then run the exact command shown in setup. Keep your application, agent and LogChain running.

The agent forwards snapshots every two seconds; the dashboard refreshes automatically and the verifier runs on a one-second schedule. Blockchain confirmation and processing backlog add latency. Changes and restorations appear without clicking Verify now.

See [the account/source guide](ACCOUNT_SOURCE_GUIDE.md) for formats, direct API integration, reconnecting and limits.

Press Ctrl+C in the launcher terminal to stop. Subsequent starts preserve evidence and blockchain data. Do not run multiple launchers against one runtime directory or delete runtime data to troubleshoot.

## Accounts and sources

- Password authentication with salted scrypt hashes and expiring HttpOnly sessions.
- Separate evidence/log directories and blockchain namespaces for each account.
- Source-specific tokens for file agents or application backend API calls.
- File snapshots preserve first commitments and reveal observed modifications, deletions, reordering and restorations.
- Offline/missing/malformed sources appear unavailable, rather than verified from stale external contents.
- Search, filters, before/after inspection, permanent incident timeline and evidence export.
- Durable blockchain outbox and safe unchanged-event retries.
- Background verification continues when the dashboard is closed.

Existing pre-account records are available through **Open an existing token workspace**, using the token in `runtime/admin.token`. They are not automatically assigned to a new account.

The optional Northstar test application is available explicitly:

```bash
bash scripts/start_local.sh --demo
```

It runs on http://127.0.0.1:8081 and sends records to the existing token workspace.

## API integration

Choose API mode when your application's backend can send structured events:

```text
POST /api/sources/SOURCE_ID/events
Authorization: Bearer SOURCE_TOKEN
Content-Type: application/json

{"events":[{"event_id":"login-001","sequence":1,"timestamp":"2026-11-04T12:00:00Z","actor":"user-42","action":"login","message":"User signed in"}]}
```

Send stable IDs and increasing sequences. Unchanged retries are safe. Direct event ingestion protects the copy received by LogChain; use the file agent to detect later changes to the application's original file.

## Verify the implementation

```bash
python3 -m unittest discover -s tests/local -v
node tests/local/check_ui.js
node --check localchain/static/app.js
bash -n scripts/start_local.sh
```

For an explicitly labeled offline test ledger:

```bash
bash scripts/start_local.sh --simulate
```

Simulation uses a separate runtime directory and is not blockchain verification.

After starting and deploying a real node, run:

```bash
.venv/bin/python -m localchain.setup smoke
```

The GitHub Actions workflow exercises core tests and real-node smoke/observer replication. Local validation covers 39 Python tests and JavaScript flow/syntax checks. Real browser rendering and real Ethereum execution were not verified in the restricted build session; see [validation details](docs/VALIDATION.md).

## Project layout

| Location | Purpose |
| --- | --- |
| `localchain/accounts.py` | Password accounts and workspace isolation |
| `localchain/agent.py` | Downloadable standalone log-file forwarder |
| `localchain/core.py` | Evidence, original comparisons, durable outbox and incident history |
| `localchain/ledger.py` | Shared Ethereum writer and explicit simulation adapter |
| `localchain/server.py` | Dashboard API, sessions and background monitoring |
| `localchain/static/` | Account setup and integrity dashboard |
| `localchain/setup.py` | Validator initialization, deployment, observers and smoke test |
| `contracts/LogIntegrityV3.sol` | Append-only commitment contract |
| `tests/local/` | Local account, agent, integrity and HTTP regression checks |

This repository contains the LogChain platform. Start it with the local launcher or Docker Compose.

## Boundaries

Original log contents live in local evidence storage; cryptographic commitments and incident proofs are anchored on-chain. Blockchain provides tamper evidence relative to first received input, not proof that the input was truthful.

The dashboard and Ethereum RPC bind to loopback. Observer nodes connect over private P2P networking. File snapshots target small log files under 900 KB and under the serialized request limit. Register a new source when rotating files. Plain-text identity uses physical line numbers; structured stable IDs give more precise deletion tracking. Keep each agent's state file across restarts. A change made and restored entirely between agent reads may be missed.

One validator depends on its signing key and chain data remaining trusted. The pinned legacy Geth/Clique setup is an educational private network. Review [multi-node instructions](docs/MULTI_NODE.md) and [local architecture](docs/LOCAL_ARCHITECTURE.md) for its trust and expansion model. Runtime data, keys, credentials and agent connection configs must remain outside version control.

See [the build plan reconciliation](docs/BUILD_PLAN.md) for the versioned ingest API and Ubuntu Compose setup.

## Docker and Docker Hub

### Start LogChain and Geth

From the repository on Linux amd64, stop any existing LogChain and Geth
processes, then run one command:

```bash
sudo docker compose up -d --build
```

Open [LogChain](http://127.0.0.1:8080). To see startup output, run
`sudo docker compose logs -f logchain`. The named volume stores the chain,
accounts, source tokens and audit evidence. An empty volume creates a new
workspace. `sudo docker compose down` retains the data.

### Reuse an existing chain and enable LAN peers

If you already ran LogChain outside Docker, stop the native signer and dashboard
and back up their complete runtime before switching. In the repository's local
`.env` file, add these settings with your actual path, owner IDs and LAN subnet:

```dotenv
LOGCHAIN_RUNTIME=/home/vijay/Downloads/LogChain-Audit-Integrity/runtime
LOGCHAIN_USER=1000:1000
LOGCHAIN_NETRESTRICT=10.122.216.0/24
```

Use `id -u` and `id -g` to get the numeric IDs of the account that owns
`runtime/`. Run the same Compose command. The container uses that runtime
directly and refuses to initialize an incomplete mounted backup. Run only
one signer against this runtime. For a new Docker chain with LAN peers,
set only `LOGCHAIN_NETRESTRICT`.

### Connect a log-producing application

Run the application and its log exporter separately. In LogChain, create or
sign in to a workspace, add a source, and download its connection configuration.

- **Log file:** Choose the file agent, then run
  `python3 logchain-agent.py --config connection.json` beside the client
  application's logs. Use the actual downloaded filenames.
- **Structured API:** Use the source token and the [API integration](#api-integration)
  example. To check changes or deletions in a source system through the API,
  send complete snapshots to `POST /v1/ingest/snapshot` with
  `X-Source-ID` and `Authorization: Bearer SOURCE_TOKEN`. Keep event IDs
  stable, preserve the source order, and send the full current record set
  in the `events` array. A snapshot-enabled source then expects snapshots.
  Keep the exporter running so LogChain can compare subsequent snapshots.

Clients on the primary can use `http://127.0.0.1:8080`. For a client on another
machine, use an authorized tunnel or a secured HTTPS proxy to the dashboard
and API. Ethereum RPC stays local.

### Add an observer on another PC

1. Set `LOGCHAIN_NETRESTRICT` on the primary to include the observer's LAN
   subnet. Allow inbound TCP `30303` from the observer's LAN IP on the primary
   firewall. Apply the settings with `sudo docker compose up -d --build`.
2. On the primary, print the enode and export the public genesis file:

   ```bash
   sudo docker compose exec -T logchain bin/geth attach \
     --exec 'admin.nodeInfo.enode' /data/node/geth.ipc
   sudo docker compose exec -T logchain cat /data/genesis.json > logchain-genesis.json
   ```

   Use the printed enode without quotes and replace its host after `@`
   with the primary's LAN IP (for example, `10.122.216.100`).
3. On the observer PC (Ubuntu WSL for Windows), use the same project checkout
   with its Python environment and pinned Geth installed. Copy
   `logchain-genesis.json` to `runtime-observer/genesis.json` and run:

   ```bash
   read -rp 'Primary enode URL: ' primary_enode
   .venv/bin/python -m localchain.setup observer --data runtime-observer \
     --enode "$primary_enode" --netrestrict 10.122.216.0/24
   ```

   Replace the CIDR with the subnet containing the primary's LAN address.
   From a second observer terminal, check the peer count and block height:

   ```bash
   bin/geth attach --exec 'net.peerCount' runtime-observer/observer1/geth.ipc
   bin/geth attach --exec 'eth.blockNumber' runtime-observer/observer1/geth.ipc
   ```

   One connected peer is expected with two nodes. A rising block height shows
   that replication is progressing. Observers replicate the chain; signer
   takeover is manual.

On GitHub, set the repository Actions variable `DOCKERHUB_USERNAME` and the
Actions secret `DOCKERHUB_TOKEN` (a Docker Hub token with write access).
The workflow runs the Python and Ethereum checks, builds the container and tests
a blockchain commitment inside it. Successful runs on `main` publish
`DOCKERHUB_USERNAME/logchain-audit-integrity` with commit SHA and `latest` tags.
To run the published image on Linux from this checkout, set `LOGCHAIN_IMAGE` to
the published tag and use `docker compose up -d --no-build --pull always`.
