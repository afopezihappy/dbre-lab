# TargetDown

**What it means:** Prometheus gets no numbers from one program.

**Impact:** The service may be fine, but you are blind there.

## Look

1. On **mon1, as ec2-user**:

```
curl -s 'http://127.0.0.1:9090/api/v1/query?query=up==0'
```

   One program, or everything on one server? Everything means the server is down.

## Fix

Start the exporter named in the alert, or the server.
