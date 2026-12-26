# AWS High-Availability Web App Demo

A learning demo that shows how to run a small web app on AWS so it stays reachable when one server fails. Two Nginx instances sit in different Availability Zones behind an internet-facing Application Load Balancer (ALB); the ALB continuously health-checks both instances and stops sending traffic to an unhealthy one. The page served by each instance shows its instance ID and Availability Zone, so refreshing the ALB DNS name reveals which backend answered.

This repository is course/self-study material for practising core AWS building blocks (VPC subnets, security groups, EC2 user data, target groups, health checks and failover). It is not an application codebase and has no automated tests.

## Architecture

```text
            Internet (HTTP :80)
                    |
       +------------------------+
       |  Application Load      |
       |  Balancer (ALB)        |
       +------------------------+
            /              \
  +--------------+   +--------------+
  | EC2 web-1    |   | EC2 web-2    |
  | us-east-1a   |   | us-east-1b   |
  | Nginx :80    |   | Nginx :80    |
  +--------------+   +--------------+
         +-------- VPC ---------+
```

- `alb-sg` allows inbound HTTP (80) from anywhere and outbound traffic.
- `ec2-web-sg` allows inbound HTTP (80) only from `alb-sg`; the instances are not directly reachable from the internet.
- Both instances run the Nginx install and page-generation commands from [`page.sh`](page.sh) as EC2 user data.

## Repository contents

```text
cloudProject/
├── README.md   # this guide
└── page.sh     # example user-data script: installs Nginx and writes an info page
```

`page.sh` installs Nginx with `yum`, enables and starts it, reads the instance ID and Availability Zone from instance metadata, and writes `/usr/share/nginx/html/index.html`. The page's badge text (`Instance 1 (us-east-1a)`) is hardcoded; for the second instance change the badge text/colour (for example to "Instance 2 (us-east-1b)", purple `#8b5cf6`) in that instance's copy of the user data so the two backends are visually distinguishable.

## Manual setup (AWS Console)

The steps below use placeholder subnet IDs — replace `<SUBNET_A_ID>` and `<SUBNET_B_ID>` with the IDs of two **private or public subnets in different Availability Zones** in your own VPC (for example `us-east-1a` and `us-east-1b`). Do not copy subnet IDs from another account.

### 1. Security groups

1. Open **EC2 → Security Groups**.
2. Create `alb-sg`:
   - Inbound: HTTP (port 80) from `0.0.0.0/0`
   - Outbound: all traffic
3. Create `ec2-web-sg`:
   - Inbound: HTTP (port 80) from source `alb-sg`
   - Outbound: all traffic

### 2. Launch EC2 instances

1. Open **EC2 → Instances → Launch Instance**.
2. **Instance 1 (`web-1`):**
   - AMI: an Amazon Linux image. The `page.sh` commands use `yum` and target Amazon Linux 2, which is past end of standard support; prefer a current Amazon Linux AMI and change `yum` to `dnf` if needed.
   - Availability Zone: `us-east-1a` (or your first AZ)
   - Subnet: `<SUBNET_A_ID>`
   - Security group: `ec2-web-sg`
   - **User data** (Advanced Details): paste the contents of `page.sh`
3. **Instance 2 (`web-2`):** same as Instance 1, but:
   - Availability Zone: `us-east-1b` (your second AZ)
   - Subnet: `<SUBNET_B_ID>`
   - Change the badge text and colour in the user data so it identifies Instance 2.

Wait about three minutes for both instances to pass status checks.

> **Instance metadata note:** `page.sh` reads `http://169.254.169.254/latest/meta-data/...`, which is the IMDSv1 style request. Newer AMIs default to IMDSv2 (session-token based). If the instance ID/AZ come out empty, either allow IMDSv1 on the instance or update the script to request a token first:
>
> ```bash
> TOKEN=$(curl -sX PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
> INSTANCE_ID=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)
> AZ=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/availability-zone)
> ```

### 3. Create the Application Load Balancer

1. Open **EC2 → Load Balancers → Create Load Balancer → Application Load Balancer**.
2. Name `ha-web-alb`, scheme **internet-facing**, select your VPC.
3. Select the two subnets `<SUBNET_A_ID>` and `<SUBNET_B_ID>`.
4. Security group: `alb-sg`. Listener: HTTP port 80.

### 4. Create the target group

1. **Create target group**: name `web-targets`, protocol HTTP, port 80, your VPC.
2. Health checks: HTTP, path `/`, healthy threshold 2, unhealthy threshold 2, interval 30 seconds.
3. Register both `web-1` and `web-2`.

### 5. Attach the target group to the ALB

Edit the ALB's HTTP:80 listener and forward to `web-targets`.

### 6. Test

Open the ALB DNS name in a browser and refresh several times: the badge should alternate between the blue Instance 1 page and the purple Instance 2 page.

### 7. Test failover

1. Stop `web-1` (Instances → web-1 → Instance State → Stop).
2. Wait roughly 60–70 seconds for the ALB health check to mark it unhealthy.
3. Refresh the ALB URL — only Instance 2 should answer.
4. Start `web-1` again; after the instance and health checks recover (roughly 90 seconds), both should answer again.

### 8. Clean up

Delete in this order: the load balancer (`ha-web-alb`), the target group (`web-targets`), both instances, and the security groups (`alb-sg`, `ec2-web-sg`). Leaving these running may incur AWS charges.

## Scope and notes

- The demo serves a static HTML page; there is no application server, database or TLS certificate. HTTP only.
- The page's Availability Zone comes from instance metadata, while the badge text is hardcoded in `page.sh`; keep the two consistent if you customise the script.
- Health-check timing is approximate and depends on the target group settings you choose.
- No license file is included; this is coursework/demo material.

## What you can learn from it

- How an ALB, listener, target group and health check fit together.
- Why application instances should accept traffic only from the load balancer's security group.
- How user data bootstraps an instance and how to read EC2 instance metadata.
- How the load balancer removes an unhealthy target and re-adds it after recovery.
