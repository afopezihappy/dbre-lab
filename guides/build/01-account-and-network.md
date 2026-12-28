# Account and Network

**Estimated time:** 30 minutes

**What you will learn:**
- Why Terraform needs a place for its state
- How to read a plan before applying it
- Why private servers need a NAT gateway

**Prerequisites:**
- An AWS CLI profile with admin rights
- Terraform, Ansible, the AWS CLI, `session-manager-plugin`, `jq`, `openssl`, Docker and `python3` with `boto3` and `psycopg2` are installed
- One free Elastic IP in us-east-1

---

## The idea

Terraform compares your files with a list of what it already built. That list is the **state**. It lives in an S3 bucket, so
it survives the loss of your laptop.

There are three stacks: `bootstrap` (account base), `foundations` (network), `cluster` (servers and RDS). Each has its own
state, so a mistake in one cannot damage the others.

---

## Step 1: Prepare the account settings

The example file lists every value that you must choose. The real file is never committed to Git.

On your **Mac**, in the project folder:

```bash
cp infra/bootstrap/terraform.tfvars.example infra/bootstrap/terraform.tfvars
```

Open the new file with `vi` and fill in the values.

---

## Step 2: Move the backend file away

The state bucket does not exist yet. For the first run Terraform keeps the state on your Mac.

On your **Mac**, in the project folder:

```bash
mv infra/bootstrap/backend.tf /tmp/backend.tf
```

---

## Step 3: Prepare Terraform

`init` downloads the AWS plugin. `-chdir` tells Terraform which folder to use.

On your **Mac**, in the project folder:

```bash
terraform -chdir=infra/bootstrap init -input=false
```

The last lines say that Terraform has been successfully initialized.

---

## Step 4: Make a plan

`tf.sh plan` saves the plan to a file and hides account numbers. The last word is the name of the plan.

On your **Mac**, in the project folder:

```bash
scripts/tf.sh plan bootstrap base
```

Look at the line that starts with `Plan:`. On a new account it must say `0 to destroy`.

---

## Step 5: Apply that plan

**This creates resources that cost money.** Read the plan before you go on. Apply uses exactly the saved plan, nothing newer.

On your **Mac**, in the project folder:

```bash
scripts/tf.sh apply bootstrap base
```

---

## Step 6: Bring the backend file back

Now the bucket exists.

On your **Mac**, in the project folder:

```bash
mv /tmp/backend.tf infra/bootstrap/backend.tf
```

Copy `backend.hcl.example` to `backend.hcl` and fill it in. `terraform -chdir=infra/bootstrap output` shows the values.

---

## Step 7: Move the state into the bucket

`-migrate-state` copies the local list to S3.

On your **Mac**, in the project folder:

```bash
terraform -chdir=infra/bootstrap init -migrate-state -force-copy -backend-config=backend.hcl
```

---

## Step 8: Prepare the network settings

Copy the example files in `infra/foundations` in the same way and fill them in.

On your **Mac**, in the project folder:

```bash
cp infra/foundations/terraform.tfvars.example infra/foundations/terraform.tfvars
```

Keep `nat_enabled = true`. Without the NAT gateway the private servers cannot download packages.

---

## Step 9: Prepare Terraform for the network

Same command, other folder.

On your **Mac**, in the project folder:

```bash
terraform -chdir=infra/foundations init -input=false -backend-config=backend.hcl
```

---

## Step 10: Plan the network

It creates the VPC, three private subnets and the endpoints.

On your **Mac**, in the project folder:

```bash
scripts/tf.sh plan foundations network
```

---

## Step 11: Apply the network

**This creates resources that cost money.** Read the plan before you go on.

On your **Mac**, in the project folder:

```bash
scripts/tf.sh apply foundations network
```

In our run the NAT gateway alone took 1 min 54 s.

---

## Step 12: Plan the account stack again

The roles look up the lab network by its tag, and it exists only now.

On your **Mac**, in the project folder:

```bash
scripts/tf.sh plan bootstrap roles
```

---

## Step 13: Apply it

This connects the roles to the network.

On your **Mac**, in the project folder:

```bash
scripts/tf.sh apply bootstrap roles
```

---

## Step 14: Store the passwords

The script makes a random value for each empty secret. It never prints one.

On your **Mac**, in the project folder:

```bash
python3 scripts/set-secrets.py [PROFILE]
```

It prints `value stored` for each secret.

---

## Check

- [ ] `scripts/tf.sh plan bootstrap check` says `No changes`
- [ ] `scripts/tf.sh plan foundations check` says `No changes`
