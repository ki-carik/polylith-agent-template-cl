# Optional: deploy to one small EC2 instance

For an app that is **one always-on JVM process** (e.g. in-memory state or WebSockets): a single arm64 instance running the uberjar, Caddy in front for automatic HTTPS, no SSH needed (SSM), settings in SSM Parameter Store. About $11-12/month on a `t4g.micro` in most regions (instance + public IPv4 + 8 GiB disk). Lightsail 1 GB (~$7 with IPv4) is a cheaper option for the same workload once you pay out of pocket; these scripts would need small changes there (no SSM by default).

Files: `bootstrap.sh` (EC2 user data: Java 21, a pinned checksum-verified Caddy, swap, users, dirs), `Caddyfile`, `caddy.service`, `app.service` (hardened systemd unit), `install-release.sh` (runs on the instance each deploy), `deploy.sh` (runs on your machine).

Before first use: replace the placeholders (`scripts/init.sh` does `{{PROJECT_NAME}}`; set `{{MAIN_NS}}`, `{{AWS_REGION}}`, `{{DOMAIN}}` by hand), make the app listen on `$PORT` (8080 here), and re-pin Caddy in `bootstrap.sh` to the current release and its sha512 from the release's `_checksums.txt`.

## One-time setup (AWS CLI, in your region)

```bash
APP=<project-name>; REGION=<region>; DOMAIN=<domain>
ACCT=$(aws sts get-caller-identity --query Account --output text)

# 1. Private bucket for releases
aws s3api create-bucket --bucket $APP-deploy-$ACCT --region $REGION \
  --create-bucket-configuration LocationConstraint=$REGION
aws s3api put-public-access-block --bucket $APP-deploy-$ACCT --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

# 2. Settings: parameter name = env var name. Secrets as SecureString, never echoed.
aws ssm put-parameter --region $REGION --name /$APP/APP_ADMIN_TOKEN --type SecureString \
  --value "$(openssl rand -hex 32)"

# 3. Instance role: SSM agent + read of this bucket's release/ and /$APP/ parameters
aws iam create-role --role-name $APP-ec2-role --assume-role-policy-document \
  '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}'
aws iam attach-role-policy --role-name $APP-ec2-role \
  --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
aws iam put-role-policy --role-name $APP-ec2-role --policy-name $APP-release-and-settings --policy-document "{
 \"Version\":\"2012-10-17\",\"Statement\":[
  {\"Effect\":\"Allow\",\"Action\":\"s3:GetObject\",\"Resource\":\"arn:aws:s3:::$APP-deploy-$ACCT/release/*\"},
  {\"Effect\":\"Allow\",\"Action\":\"s3:ListBucket\",\"Resource\":\"arn:aws:s3:::$APP-deploy-$ACCT\",\"Condition\":{\"StringLike\":{\"s3:prefix\":[\"release/*\"]}}},
  {\"Effect\":\"Allow\",\"Action\":[\"ssm:GetParametersByPath\",\"ssm:GetParameters\",\"ssm:GetParameter\"],
   \"Resource\":[\"arn:aws:ssm:$REGION:$ACCT:parameter/$APP\",\"arn:aws:ssm:$REGION:$ACCT:parameter/$APP/*\"]}]}"
aws iam create-instance-profile --instance-profile-name $APP-ec2-profile
aws iam add-role-to-instance-profile --instance-profile-name $APP-ec2-profile --role-name $APP-ec2-role

# 4. Firewall: web only (add 22 from your own /32 only if you want plain SSH)
VPC=$(aws ec2 describe-vpcs --region $REGION --filters Name=is-default,Values=true --query 'Vpcs[0].VpcId' --output text)
SG=$(aws ec2 create-security-group --region $REGION --group-name $APP-web --description "$APP web" \
  --vpc-id $VPC --query GroupId --output text)
aws ec2 authorize-security-group-ingress --region $REGION --group-id $SG --ip-permissions \
  'IpProtocol=tcp,FromPort=80,ToPort=80,IpRanges=[{CidrIp=0.0.0.0/0}],Ipv6Ranges=[{CidrIpv6=::/0}]' \
  'IpProtocol=tcp,FromPort=443,ToPort=443,IpRanges=[{CidrIp=0.0.0.0/0}],Ipv6Ranges=[{CidrIpv6=::/0}]'

# 5. Instance (Amazon Linux 2023 arm64) + fixed IP
AMI=$(aws ssm get-parameters --region $REGION --names /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64 \
  --query 'Parameters[0].Value' --output text)
ID=$(aws ec2 run-instances --region $REGION --image-id $AMI --instance-type t4g.micro \
  --security-group-ids $SG --iam-instance-profile Name=$APP-ec2-profile \
  --user-data file://extras/deploy-ec2/bootstrap.sh \
  --metadata-options HttpTokens=required,HttpEndpoint=enabled \
  --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=8,VolumeType=gp3,Encrypted=true}' \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$APP}]" \
  --query 'Instances[0].InstanceId' --output text)   # retry after ~10 s if the profile is "invalid" (IAM propagation)
aws ec2 wait instance-running --region $REGION --instance-ids $ID
EIP=$(aws ec2 allocate-address --region $REGION --domain vpc --query AllocationId --output text)
aws ec2 associate-address --region $REGION --instance-id $ID --allocation-id $EIP
aws ec2 describe-addresses --region $REGION --allocation-ids $EIP --query 'Addresses[0].PublicIp' --output text
```

Point the domain's `A` record at that IP (with Cloudflare: **DNS only**, grey cloud — Caddy gets the certificate itself, and the app sees real client IPs). Then `extras/deploy-ec2/deploy.sh`.

## Before you rely on it
- Check the account can launch in your region at all (organization policies can deny regions or services).
- Back up anything the app writes under `/var/lib/<app>` (e.g. a daily EBS snapshot via Data Lifecycle Manager).
- Set a billing alert; a free-plan account closes when its plan ends unless upgraded.
- Run `sudo dnf upgrade` now and then (no automatic OS updates are configured).
