# LogChain Audit Integrity

LogChain receives audit logs from your applications, preserves the original records, and anchors SHA-256 commitments on a private Ethereum chain. The dashboard shows observed changes, deletions and restorations. Raw logs stay in the LogChain evidence store.

![Animated flow from a client log file or API exporter through LogChain to a Geth signer and peer observers](docs/assets/logchain-flow.gif)

[Start with Docker](#1-start-logchain-and-geth) · [Connect a log source](#2-connect-a-log-source) · [Add a peer](#3-add-an-observer-peer) · [Troubleshooting](#troubleshooting)

## 1. Start LogChain and Geth

Use a Linux amd64 host with Docker and the Compose plugin. Keep ports `8080`, `8545`, `8551` and `30303` free. If a native LogChain server or Geth signer is already running, stop it before starting Docker.

```bash
git clone https://github.com/vijay-1806/LogChain-Audit-Integrity.git
cd LogChain-Audit-Integrity
sudo docker compose up -d --build
```

Open [LogChain](http://127.0.0.1:8080). On first launch, wait for Geth to start and the integrity contract to deploy. Use `sudo docker compose logs -f logchain` to watch startup. Compose starts LogChain and Geth. Run your application, database and log exporter independently.

A fresh Compose install uses the `logchain-ethereum` named volume for chain data, accounts, credentials and evidence. Stop with `sudo docker compose down` to retain the volume. Create a local account in the dashboard to connect your first source.

### Keep an existing native runtime

Stop the native server and signer, then back up their complete `runtime/` directory before switching. Add these settings to a local `.env` in the checkout:

```dotenv
LOGCHAIN_RUNTIME=/absolute/path/to/LogChain-Audit-Integrity/runtime
LOGCHAIN_USER=1000:1000
LOGCHAIN_NETRESTRICT=10.122.216.0/24
```

Use `id -u` and `id -g` for the runtime owner's numeric IDs. Set the CIDR to your LAN subnet if you use observers. Start with the same Compose command. This mounts the original runtime, preserving the chain, validator identity, accounts and source tokens. Keep one signer per validator key.

## 2. Connect a log source

Sign in and create a separate source for each application. Choose **Watch an existing log file** or **Application API integration**. Keep each source token private.

Clients on the primary use `http://127.0.0.1:8080`. For a client on another PC, use an authorized tunnel or a secured HTTPS proxy and configure the exporter with that endpoint. The dashboard and Ethereum RPC bind to loopback. Peer TCP port `30303` is for Geth replication.

### Option A — Watch a local log file

1. On the client machine, keep your application writing its log file. In LogChain choose **Watch an existing log file**, enter the absolute path as seen by the agent, and select **Plain text**, **JSON Lines**, or **Structured JSON event array**.
2. Download both the agent and its connection config. Keep the config and agent state files with restricted access. Use the command shown by the dashboard, substituting the actual downloaded filenames if necessary:

   ```bash
   python3 logchain-agent.py --config connection.json
   ```

3. Keep the agent running. In **Audit logs**, wait for an existing test record to show **VERIFIED**, then edit or remove that record at the source. Check the original record and **Incident timeline** for **MODIFIED** or **DELETED**. Structured events with stable IDs make it easier to track a specific record across edits.

### Option B — Send structured events via API

Choose **Application API integration** and copy the source ID and token from the dashboard. Start with a separate test source:

```bash
read -rp 'Source ID: ' source_id
read -rsp 'Source token: ' source_token; echo

curl --fail-with-body http://127.0.0.1:8080/v1/ingest/batch \
  -H "X-Source-ID: $source_id" \
  -H "Authorization: Bearer $source_token" \
  -H 'Content-Type: application/json' \
  --data '{"events":[{"event_id":"demo-login-001","event_time":"2026-11-06T00:00:00Z","actor":"demo-user","action":"login","message":"Demo login"}]}'
```

A successful request is accepted for background processing. Check **Audit logs** for the record and wait for **VERIFIED**. For subsequent events, use a unique stable ID per event and the actual event time. Unchanged retries can reuse the same ID.

To detect later changes in an application database, have its exporter send the **complete current record set** to `POST /v1/ingest/snapshot` with the same headers and `{"events":[...]}` structure. Preserve event IDs and source order. A source that switches to snapshot mode then expects snapshots. Send them regularly and send a successful empty snapshot only when the source really has no records. Use a dedicated source per dataset. Batch ingestion anchors what it receives; snapshots let LogChain compare later observations with the original.

See the [account and source guide](ACCOUNT_SOURCE_GUIDE.md) for file formats and reconnection. Your application's exporter runs separately from LogChain.

## 3. Add an observer peer

An observer replicates the ledger and can verify synced commitments. The primary signs blocks. With one validator and one observer, each reports **one connected peer**. If the validator goes offline, the observer retains synced blocks while new block production pauses.

### On the primary

Set `LOGCHAIN_NETRESTRICT` in the repository's local `.env` to include the observer's LAN subnet, such as `10.122.216.0/24`. Allow inbound **TCP 30303** from the observer's LAN IP on the primary firewall. Apply the setting with `sudo docker compose up -d --build`.

Get the primary enode and export its **public genesis file**:

```bash
read -rp 'Primary LAN IPv4 address: ' primary_ip
sudo docker compose exec -T logchain bin/geth attach \
  --exec 'admin.nodeInfo.enode' /data/node/geth.ipc |
  python3 -c 'import ipaddress,json,sys,urllib.parse
u=urllib.parse.urlsplit(json.load(sys.stdin))
ip=ipaddress.IPv4Address(sys.argv[1])
print(u._replace(netloc=f"{u.username}@{ip}:{u.port}").geturl())' "$primary_ip"

sudo docker compose exec -T logchain cat /data/genesis.json > logchain-genesis.json
```

Share the resulting enode and `logchain-genesis.json` with the observer. Keep the validator key, runtime and source tokens private.

### On the observer PC

On Windows, run these commands from Ubuntu WSL. Use the same project checkout with Python and venv support. Put the exported `logchain-genesis.json` in that checkout.

```bash
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements-local.txt
.venv/bin/python scripts/download_geth.py
mkdir -p runtime-observer
cp -n logchain-genesis.json runtime-observer/genesis.json
cmp logchain-genesis.json runtime-observer/genesis.json
```

Proceed if `cmp` reports no difference. Start the observer and leave its terminal running:

```bash
read -rp 'Paste the primary enode URL: ' primary_enode
read -rp 'Enter the primary LAN CIDR (e.g. 10.122.216.0/24): ' lan_subnet
.venv/bin/python -m localchain.setup observer --data runtime-observer \
  --enode "$primary_enode" --netrestrict "$lan_subnet"
```

In a second observer terminal, from the same checkout, run:

```bash
bin/geth attach --exec 'net.peerCount' runtime-observer/observer1/geth.ipc
bin/geth attach --exec 'eth.blockNumber' runtime-observer/observer1/geth.ipc
```

Check for a nonzero peer count and a rising block height. Repeat the observer setup on each additional PC. See [multi-node operations](docs/MULTI_NODE.md) for more detail.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| Dashboard unavailable | Run `sudo docker compose ps -a` and `sudo docker compose logs logchain`. Check for an existing process using ports 8080 or 8545. |
| Existing account or records missing | Confirm Compose is using the original `LOGCHAIN_RUNTIME`. A fresh volume starts a separate chain and workspace. |
| Source waiting or offline | Check the agent/exporter process, endpoint, source ID and token. File agents need access to the path on their own machine. |
| Observer shows zero peers | Confirm the enode uses the primary LAN IP, TCP 30303 is reachable, the subnet is allowed, and both nodes use the same genesis. |

## Development and releases

For native development on Ubuntu, run `bash scripts/start_local.sh`. The optional demo is available with `--demo`. For offline testing, `--simulate` uses a separate runtime and simulation ledger.

```bash
python3 -m unittest discover -s tests/local -v
node tests/local/check_ui.js
bash -n scripts/start_local.sh
```

GitHub Actions runs core and Ethereum checks, then builds and tests the container before publishing on `main`. Configure the repository Actions variable `DOCKERHUB_USERNAME` and secret `DOCKERHUB_TOKEN` for publishing. To run an already published image, set `LOGCHAIN_IMAGE` in `.env` and run `sudo docker compose up -d --no-build --pull always`.

See [local architecture](docs/LOCAL_ARCHITECTURE.md) for the evidence model. Keep runtime data, private keys, credentials and agent configs outside version control.
