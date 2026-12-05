import json
import os

import boto3


def mask(value):
    text = str(value)
    if len(text) <= 4:
        return "*" * len(text)
    return text[:2] + "*" * (len(text) - 4) + text[-2:]


if os.path.exists("/.dockerenv"):
    endpoint = os.environ.get("AWS_ENDPOINT_URL", "http://ministack:4566")
else:
    endpoint = os.environ.get("MINISTACK_HOST_ENDPOINT", "http://localhost:4566")
region = os.environ.get("AWS_REGION", "us-east-1")
secret_id = os.environ.get("DUBZ_SECRET_ID", "dubz/db_creds")

client = boto3.client(
    "secretsmanager",
    endpoint_url=endpoint,
    region_name=region,
    aws_access_key_id=os.environ.get("AWS_ACCESS_KEY_ID", "test"),
    aws_secret_access_key=os.environ.get("AWS_SECRET_ACCESS_KEY", "test"),
)

secret = json.loads(client.get_secret_value(SecretId=secret_id)["SecretString"])
visible = {key: mask(value) for key, value in secret.items()}
print(json.dumps(visible, ensure_ascii=False, indent=2, sort_keys=True))
