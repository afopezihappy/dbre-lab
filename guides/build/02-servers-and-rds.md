# Servers and RDS

**Estimated time:** 40 minutes

**What you will learn:**
- How servers without a public address are reached
- Why every server gets its own certificate

**Prerequisites:**
- Build 01 is done

---

## The idea

No server has a public address and no port is open from outside. We reach them through **AWS Session Manager**: the server
calls AWS, and AWS connects us. Ansible uses SSH inside that connection.

---

## Step 1: Make a private folder

`.lab` holds the SSH key and the certificates. Git ignores it.

On your **Mac**, in the project folder:

```bash
mkdir -p .lab
```

---

## Step 2: Close it for others

`700` means that only you can open the folder.

On your **Mac**, in the project folder:

```bash
chmod 700 .lab
```

---

## Step 3: Create the SSH key

`-t ed25519` is the key type, `-N ''` means no passphrase, `-f` is the file name.

On your **Mac**, in the project folder:

```bash
ssh-keygen -q -t ed25519 -N '' -C dbre-lab -f .lab/id_ed25519
```

**Do this only once.** A new key locks you out of running servers.

---

## Step 4: Check the package versions

A missing version is cheap to find now and expensive to find later.

On your **Mac**, in the project folder:

```bash
bash scripts/check-packages.sh
```

---

## Step 5: Prepare the settings

Fill in both example files, as in Build 01.

On your **Mac**, in the project folder:

```bash
cp infra/cluster/terraform.tfvars.example infra/cluster/terraform.tfvars
```

---

## Step 6: Prepare Terraform

Same as before, for the third stack.

On your **Mac**, in the project folder:

```bash
terraform -chdir=infra/cluster init -input=false -backend-config=backend.hcl
```

---

## Step 7: Plan the servers

Eight servers, their disks, the load balancer, RDS and the RDS Proxy.

On your **Mac**, in the project folder:

```bash
scripts/tf.sh plan cluster all
```

---

## Step 8: Apply

**This creates resources that cost money.** Read the plan before you go on. This is the expensive stack.

On your **Mac**, in the project folder:

```bash
scripts/tf.sh apply cluster all
```

RDS alone took 16 min 33 s in our run.

---

## Step 9: Create the certificates

Every connection in the lab uses TLS. Each server gets its own certificate from our own small authority.

On your **Mac**, in the project folder:

```bash
scripts/make-pki.sh
```

---

## Step 10: Write the server list

Ansible needs to know the servers. The script reads them from Terraform.

On your **Mac**, in the project folder:

```bash
scripts/make-inventory.sh [PROFILE]
```

---

## Step 11: Go to the Ansible folder

Ansible reads its settings from here.

On your **Mac**, in the project folder:

```bash
cd ansible
```

---

## Step 12: Say hello to every server

`-m ping` logs in and answers `pong`. It does not change anything.

On your **Mac**, in the `ansible` folder:

```bash
ansible all -m ping -o
```

Expected output (yours will differ):

```text
etcd1 | SUCCESS
etcd3 | SUCCESS
etcd2 | SUCCESS
pg3 | SUCCESS
pg1 | SUCCESS
pg2 | SUCCESS
mon1 | SUCCESS
ops1 | SUCCESS
```

A new server can need a few minutes. In our run one was slower because it was still downloading packages.

---

## Check

- [ ] All eight servers answer
