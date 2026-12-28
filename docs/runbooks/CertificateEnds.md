# CertificateEnds

**What it means:** A certificate ends within 30 days.

**Impact:** After that every TLS connection to that server fails.

## Look

1. On **the server in the alert, as ec2-user**:

```
sudo openssl x509 -noout -subject -enddate -in <file from the alert>
```

   Which one, and when?

## Fix

On the Mac delete the `.san` file of that server in `.lab/pki`, then run `scripts/make-pki.sh` and the playbooks again.
