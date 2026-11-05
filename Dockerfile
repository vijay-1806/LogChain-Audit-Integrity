FROM python:3.12-slim
WORKDIR /app

ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 SOLCX_BINARY_PATH=/opt/solcx
COPY requirements-local.txt .
COPY scripts/download_geth.py scripts/start_local.sh ./scripts/
RUN pip install --no-cache-dir -r requirements-local.txt \
    && python scripts/download_geth.py \
    && install -d -m 0755 "$SOLCX_BINARY_PATH" \
    && python -c "import solcx.install; solcx.install.BINARY_DOWNLOAD_BASE = 'https://binaries.soliditylang.org/{}-amd64/{}'; solcx.install_solc('0.8.19')" \
    && chmod 0755 "$SOLCX_BINARY_PATH/solc-v0.8.19" \
    && install -d -m 0700 -o 10001 -g 10001 /data

COPY localchain ./localchain
COPY backend/LogIntegrityV3_abi.json ./backend/
COPY contracts/LogIntegrityV3.sol ./contracts/
USER 10001:10001
RUN "$SOLCX_BINARY_PATH/solc-v0.8.19" --version
CMD ["bash", "scripts/start_local.sh", "--container"]
