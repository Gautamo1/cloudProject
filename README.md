# AWS High-Availability Web App Demo

This is a simple demo showing how to build a reliable web app on AWS that stays online even if one server fails. Here's what we use:

- **2 web servers** (Amazon Linux 2 with Nginx) running in different data centers
- **A load balancer** that splits traffic between both servers
- **Health checks** that automatically stop sending traffic to a server if it goes down
- **Network rules** that keep the web servers locked down and only talking to the load balancer

---

## Architecture

```
            Internet (HTTP :80)
                    |
       ┌────────────────────────┐
       │  Application Load      │
       │  Balancer (ALB)        │
       └────────────────────────┘
            /              \
  ┌──────────────┐   ┌──────────────┐
  │ EC2 web-1    │   │ EC2 web-2    │
  │ us-east-1a   │   │ us-east-1b   │
  │ Nginx :80    │   │ Nginx :80    │
  └──────────────┘   └──────────────┘
         └──────── VPC ──────────┘
```
## Manual Setup (AWS Console)

If you prefer to create resources manually through the AWS console, follow these steps:

### **Step 1: Create Security Groups**

1. Go to **EC2 Dashboard → Security Groups**
2. Create `alb-sg`:
   - Inbound: HTTP (port 80) from `0.0.0.0/0`
   - Outbound: All traffic
3. Create `ec2-web-sg`:
   - Inbound: HTTP (port 80) from `alb-sg` (select ALB SG as source)
   - Outbound: All traffic

### **Step 2: Launch EC2 Instances**

Go to **EC2 → Instances → Launch Instance**

**Instance 1 (web-1):**
- Name: `web-1`
- AMI: Amazon Linux 2
- Availability Zone: `us-east-1a`
- Subnet: `subnet-0d8d17366c6b94c87`
- Security Group: `ec2-web-sg`
- **User Data** (Advanced Details):

```bash
#!/bin/bash
yum update -y
yum install -y nginx
systemctl enable nginx
systemctl start nginx

INSTANCE_ID=$(curl -s http://169.254.169.254/latest/meta-data/instance-id)
AZ=$(curl -s http://169.254.169.254/latest/meta-data/placement/availability-zone)

cat > /usr/share/nginx/html/index.html <<'HTML'
<!DOCTYPE html>
<html>
<head>
  <title>HA Demo</title>
  <style>
    body { font-family: sans-serif; text-align: center; padding: 60px; background: #f8fafc; }
    .badge { background: #0ea5e9; color: white; padding: 6px 18px; border-radius: 20px; font-size: 14px; }
    .info  { color: #64748b; font-size: 14px; margin-top: 12px; }
  </style>
</head>
<body>
  <h1>High-Availability Demo</h1>
  <p class="badge">Served by: Instance 1 (us-east-1a)</p>
  <p class="info">Instance ID: INSTANCE_ID</p>
  <p class="info">AZ: AZ</p>
</body>
</html>
HTML
sed -i "s|INSTANCE_ID|$INSTANCE_ID|g" /usr/share/nginx/html/index.html
sed -i "s|AZ|$AZ|g" /usr/share/nginx/html/index.html
```

**Instance 2 (web-2):**
- Same as Instance 1, but:
  - Name: `web-2`
  - Availability Zone: `us-east-1b`
  - Subnet: `subnet-0b8f394d249c507fd`
  - Change badge color to purple `#8b5cf6` and text to "Instance 2 (us-east-1b)"

Wait ~3 minutes for both instances to pass Status Checks.

### **Step 3: Create Application Load Balancer**

1. Go to **EC2 → Load Balancers → Create Load Balancer**
2. Choose **Application Load Balancer**
3. Name: `ha-web-alb`
4. Scheme: **Internet-facing**
5. VPC: Your VPC
6. Subnets: Select both `subnet-0d8d17366c6b94c87` and `subnet-0b8f394d249c507fd`
7. Security Group: `alb-sg`
8. Listener: HTTP port 80

### **Step 4: Create Target Group**

1. Click **Create target group**
2. Name: `web-targets`
3. Protocol: HTTP, Port: 80
4. VPC: Your VPC
5. Health checks:
   - Protocol: HTTP
   - Path: `/`
   - Healthy threshold: 2
   - Unhealthy threshold: 2
   - Interval: 30 sec
6. Register targets: Select both `web-1` and `web-2`
7. Create target group

### **Step 5: Attach Target Group to ALB**

1. Go to **Load Balancers → ha-web-alb**
2. Edit listener (HTTP:80)
3. Change forward action to your target group (`web-targets`)
4. Save

### **Step 6: Test**

1. Copy the ALB DNS name from Load Balancer details
2. Open it in your browser
3. Refresh multiple times — badge should alternate between Instance 1 (blue) and Instance 2 (purple)

### **Step 7: Test Failover**

1. Go to **Instances → web-1 → Instance State → Stop**
2. Wait 70 seconds
3. Refresh ALB URL — should show only Instance 2
4. Restart `web-1` → after 90 seconds, should see both instances again

### **Step 8: Cleanup**

Delete in this order:
1. **Load Balancer** (`ha-web-alb`)
2. **Target Group** (`web-targets`)
3. **Instances** (both `web-1` and `web-2`)
4. **Security Groups** (`alb-sg` and `ec2-web-sg`)
