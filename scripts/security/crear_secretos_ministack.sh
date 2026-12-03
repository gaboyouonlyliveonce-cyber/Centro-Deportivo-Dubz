#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
CREDS_FILE="${ROOT_DIR}/dubz_creds.json"
ENV_FILE="${ROOT_DIR}/.env"

[[ -f "${ENV_FILE}" ]] || { printf 'Falta %s\n' "${ENV_FILE}" >&2; exit 1; }
[[ -f "${CREDS_FILE}" ]] || { printf 'Copia dubz_creds.json.example a dubz_creds.json y completa los valores\n' >&2; exit 1; }

set -a
source "${ENV_FILE}"
set +a

export AWS_ENDPOINT_URL="${MINISTACK_HOST_ENDPOINT:-http://localhost:4566}"
export AWS_REGION="${AWS_REGION:-us-east-1}"
export AWS_ACCESS_KEY_ID="${AWS_ACCESS_KEY_ID:-test}"
export AWS_SECRET_ACCESS_KEY="${AWS_SECRET_ACCESS_KEY:-test}"
export LAKEHOUSE_BUCKET="${LAKEHOUSE_BUCKET:-lakehouse-centro-deportivo}"
export CREDS_FILE
SECRET_ID="dubz/db_creds"
export SECRET_ID

for _ in $(seq 1 30); do
    if python3 -c 'import os, urllib.request; urllib.request.urlopen(os.environ["AWS_ENDPOINT_URL"] + "/_ministack/health", timeout=2)' >/dev/null 2>&1; then
        break
    fi
    sleep 2
done

if command -v aws >/dev/null 2>&1; then
    aws --endpoint-url "${AWS_ENDPOINT_URL}" --region "${AWS_REGION}" s3api head-bucket --bucket "${LAKEHOUSE_BUCKET}" >/dev/null 2>&1 \
        || aws --endpoint-url "${AWS_ENDPOINT_URL}" --region "${AWS_REGION}" s3api create-bucket --bucket "${LAKEHOUSE_BUCKET}" >/dev/null
    if aws --endpoint-url "${AWS_ENDPOINT_URL}" --region "${AWS_REGION}" secretsmanager describe-secret --secret-id "${SECRET_ID}" >/dev/null 2>&1; then
        aws --endpoint-url "${AWS_ENDPOINT_URL}" --region "${AWS_REGION}" secretsmanager put-secret-value \
            --secret-id "${SECRET_ID}" --secret-string "file://${CREDS_FILE}" >/dev/null
    else
        aws --endpoint-url "${AWS_ENDPOINT_URL}" --region "${AWS_REGION}" secretsmanager create-secret \
            --name "${SECRET_ID}" --secret-string "file://${CREDS_FILE}" >/dev/null
    fi
else
    python3 <<'PY'
import os
import boto3

endpoint = os.environ["AWS_ENDPOINT_URL"]
region = os.environ["AWS_REGION"]
kwargs = {
    "endpoint_url": endpoint,
    "region_name": region,
    "aws_access_key_id": os.environ["AWS_ACCESS_KEY_ID"],
    "aws_secret_access_key": os.environ["AWS_SECRET_ACCESS_KEY"],
}
with open(os.environ["CREDS_FILE"], encoding="utf-8") as handle:
    secret_string = handle.read()

s3 = boto3.client("s3", **kwargs)
try:
    s3.head_bucket(Bucket=os.environ["LAKEHOUSE_BUCKET"])
except Exception:
    s3.create_bucket(Bucket=os.environ["LAKEHOUSE_BUCKET"])

secrets = boto3.client("secretsmanager", **kwargs)
try:
    secrets.describe_secret(SecretId=os.environ["SECRET_ID"])
except Exception:
    secrets.create_secret(Name=os.environ["SECRET_ID"], SecretString=secret_string)
else:
    secrets.put_secret_value(SecretId=os.environ["SECRET_ID"], SecretString=secret_string)
PY
fi

printf 'Bucket y secreto listos en MiniStack: %s\n' "${SECRET_ID}"
