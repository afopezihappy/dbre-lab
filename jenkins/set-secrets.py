"""Gives the two Jenkins secrets their value. Never prints one, and never replaces the admin password.

Usage: python3 jenkins/set-secrets.py <aws profile> <private key file of the workers>
"""
import pathlib
import secrets
import sys
import time

import boto3

client = boto3.Session(profile_name=sys.argv[1], region_name="us-east-1").client("secretsmanager")
values = {"admin-password": secrets.token_urlsafe(24), "worker-key": pathlib.Path(sys.argv[2]).read_text()}
for name, value in values.items():
    for attempt in range(60):  # Terraform is making the secrets at the same moment
        try:
            known = client.describe_secret(SecretId=f"dbre-jenkins/{name}").get("VersionIdsToStages", {})
            if name == "admin-password" and any("AWSCURRENT" in stages for stages in known.values()):
                print("already set", name)
                break
            client.put_secret_value(SecretId=f"dbre-jenkins/{name}", SecretString=value)
            print("value stored", name)
            break
        except client.exceptions.ResourceNotFoundException:
            time.sleep(5)
    else:
        sys.exit(f"the secret {name} does not exist")
