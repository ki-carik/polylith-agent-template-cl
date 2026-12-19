# Optional: deploy to one small EC2 instance

For an app that is **one always-on server process** (e.g. in-memory state or WebSockets): a single x86_64 instance running the project's SBCL binary, Caddy in front for automatic HTTPS, no SSH needed (SSM), settings in SSM Parameter Store. About $11-12/month on a `t3a.micro` in most regions (instance + public IPv4 + 8 GiB disk). Lightsail 1 GB (~$7 with IPv4) is a cheaper option for the same workload once you pay out of pocket; these scripts would need small changes there (no SSM by default).

Files:
- `build-release.sh` + `build.Containerfile` (your machine): build the server binary inside an Amazon Linux 2023 container;
- `deploy.sh` (your machine): build, upload, install, health-check;
- `bootstrap.sh` (EC2 user data, first boot only): a pinned, checksum-verified Caddy, swap, users, folders;
- `install-release.sh` (on the instance, every deploy), `app.service` (hardened systemd unit), `caddy.service`, `Caddyfile`.

## How the binary is built

`scripts/gate.sh --release` builds binaries with your own SBCL, and they link against your machine's glibc. A binary built on a newer distro fails on Amazon Linux 2023 (glibc 2.34) with `GLIBC_2.xx not found`. So `build-release.sh` builds in a container of the instance's OS:

- the image is Amazon Linux 2023 plus SBCL at the version in `.lisp-versions`, compiled from source in the container (SBCL's own recent binaries need a newer glibc too), starting from an older official SBCL binary; both downloads are checksum-pinned in `build.Containerfile`;
- it mounts the repo (with `.qlot/`) and runs `scripts/lisp.sh sbcl '(ws:build "<top>.projects.<project>")'`, the same build as the gate;
- it checks that the binary finds every library it links on Amazon Linux 2023, and prints its path.

It needs podman or docker. The first run builds the image, compiling SBCL: about 10 minutes, and about 1.4 GB of disk while it runs. Afterwards it keeps one image of about 210 MB (Amazon Linux plus SBCL) and removes the rest. Later builds take seconds and reuse `target/deploy/home/`. `extras/deploy-ec2/build-release.sh --clean` removes the image and `target/deploy/` again.

The instance must be x86_64: SBCL publishes no arm64 Linux binary to start the compile from, and `deploy.sh` refuses an arm64 instance.

Try it before you have an AWS account: `extras/deploy-ec2/build-release.sh hello-cli` builds the example binary the same way.

## Before first use

- Fill the placeholders: `scripts/init.sh` does `{{PROJECT_NAME}}`; set by hand `{{SERVER_PROJECT}}` (the folder under `projects/` that builds your server, e.g. `server`), `{{AWS_REGION}}` and `{{DOMAIN}}`, or pass them as `APP_PROJECT`, `AWS_REGION` and `APP_DOMAIN` when you run `deploy.sh`.
- Make the server listen on `127.0.0.1:$PORT` (8080 here) and keep running: its entry point must not return while the server runs (e.g. join the server thread).
- Optionally point `HEALTH_URL` in `install-release.sh` at a cheap health endpoint.
- Re-pin Caddy in `bootstrap.sh` to the current release and its sha512 from the release's `_checksums.txt` (`linux_amd64`).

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

# 5. Instance (Amazon Linux 2023 x86_64) + fixed IP
AMI=$(aws ssm get-parameters --region $REGION --names /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --query 'Parameters[0].Value' --output text)
ID=$(aws ec2 run-instances --region $REGION --image-id $AMI --instance-type t3a.micro \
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

Point the domain's `A` record at that IP (with Cloudflare: **DNS only**, grey cloud — Caddy gets the certificate itself, and the app sees real client IPs). Then `extras/deploy-ec2/deploy.sh` (or `APP_PROJECT=server AWS_REGION=... APP_DOMAIN=... extras/deploy-ec2/deploy.sh` if you left the placeholders).

## Before you rely on it
- Check the account can launch in your region at all (organization policies can deny regions or services).
- Back up anything the app writes under `/var/lib/<app>` (e.g. a daily EBS snapshot via Data Lifecycle Manager).
- Set a billing alert; a free-plan account closes when its plan ends unless upgraded.
- Run `sudo dnf upgrade` now and then (no automatic OS updates are configured).
