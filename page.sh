#!/bin/bash
yum update -y
yum install -y nginx
systemctl enable nginx
systemctl start nginx

INSTANCE_ID=$(curl -s http://169.254.169.254/latest/meta-data/instance-id)
AZ=$(curl -s http://169.254.169.254/latest/meta-data/placement/availability-zone)

cat > /usr/share/nginx/html/index.html <<HTML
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
  <p class="info">Instance ID: $INSTANCE_ID</p>
  <p class="info">AZ: $AZ</p>
</body>
</html>
HTML
