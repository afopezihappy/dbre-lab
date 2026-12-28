# Phase 1 infrastructure

All stacks are applied. The commands in order are in `docs/build-runbook.md`.

| Stack | Runs as | Creates |
|---|---|---|
| `bootstrap` | admin profile, once | state bucket, 2 KMS keys, deploy and read-only roles, budget |
| `foundations` | the deploy role | VPC, 3 private subnets, endpoints, security groups, 6 empty secrets |

- Account ID, email and ARNs go in `terraform.tfvars` and `backend.hcl`. Git ignores both.
- `nat_enabled = false` by default. The running lab uses `nat_enabled = true` and `endpoints_enabled = false`.
  Set both in `terraform.tfvars`, otherwise a plain apply removes the NAT gateway.
- To park: `nat_enabled = false` and `endpoints_enabled = false`.
- `bootstrap` state starts local. After the first apply, copy `backend.tf.example` to
  `backend.tf` and `backend.hcl.example` to `backend.hcl`, then run
  `terraform init -migrate-state -backend-config=backend.hcl`. Confirm that
  `terraform state list` works. The local copies hold the account ID and email, so remove
  them only after that.
- Set `secret_recovery_days = 7` and apply it before any secret gets a value. With 0, a
  destroy deletes secrets permanently.
- `foundations`: copy `backend.hcl.example` to `backend.hcl`, then run
  `terraform init -backend-config=backend.hcl`. It refuses to run without the deploy role.
- The budget counts only the `Project` cost tag. The owner must activate that tag once in the
  billing console. It is an account-wide setting, so Terraform does not touch it.
