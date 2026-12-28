"""Gives each empty lab secret a random value. Never prints a value, never replaces one.

Usage: python3 scripts/set-secrets.py <aws profile>
"""
import pathlib
import secrets
import subprocess
import sys

import boto3

project = subprocess.check_output([pathlib.Path(__file__).with_name("lab-name.sh")], text=True).strip()
client = boto3.Session(profile_name=sys.argv[1], region_name="us-east-1").client("secretsmanager")
pages = client.get_paginator("list_secrets").paginate(
    Filters=[{"Key": "name", "Values": [project + "/"]}]
)
for item in (secret for page in pages for secret in page["SecretList"]):
    versions = client.describe_secret(SecretId=item["ARN"]).get("VersionIdsToStages", {})
    if any("AWSCURRENT" in stages for stages in versions.values()):
        print("already set ", item["Name"])
        continue
    client.put_secret_value(SecretId=item["ARN"], SecretString=secrets.token_urlsafe(32))
    print("value stored", item["Name"])
