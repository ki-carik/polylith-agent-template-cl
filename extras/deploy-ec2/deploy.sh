#!/usr/bin/env bash
# Builds the server binary and rolls it out to the EC2 instance tagged Name=<app>:
# build-release.sh (Amazon Linux 2023 container) -> S3 -> SSM Run Command
# (install-release.sh). Needs AWS CLI credentials and podman or docker.
# One-time AWS setup: extras/deploy-ec2/README.md.
#
#   extras/deploy-ec2/deploy.sh               # build and deploy
#   SKIP_BUILD=1 extras/deploy-ec2/deploy.sh  # redeploy the binary already built
set -euo pipefail

# Defaults (filled by init.sh or by hand); the environment overrides each one.
# Each default is its own variable: a placeholder written inside "${X:-...}" would
# end a set X with two stray closing braces.
default_region="{{AWS_REGION}}"
default_app="{{PROJECT_NAME}}"
default_domain="{{DOMAIN}}"
default_project="{{SERVER_PROJECT}}" # the folder under projects/ that builds the server
REGION="${AWS_REGION:-$default_region}"
APP="${APP_NAME:-$default_app}"
DOMAIN="${APP_DOMAIN:-$default_domain}"
PROJECT="${APP_PROJECT:-$default_project}"
for value in "$REGION" "$APP" "$DOMAIN" "$PROJECT"; do
  case "$value" in *'{{'*) echo "Fill the placeholder $value (see README) or set it in the environment." >&2; exit 2 ;; esac
done
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
cd "$ROOT"

account="$(aws sts get-caller-identity --query Account --output text)"
bucket="$APP-deploy-$account"
instance="$(aws ec2 describe-instances --region "$REGION" \
  --filters "Name=tag:Name,Values=$APP" "Name=instance-state-name,Values=running" \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)"
if [ -z "$instance" ] || [ "$instance" = "None" ]; then
  echo "No running instance tagged Name=$APP in $REGION" >&2
  exit 1
fi
arch="$(aws ec2 describe-instances --region "$REGION" --instance-ids "$instance" \
  --query 'Reservations[0].Instances[0].Architecture' --output text)"
if [ "$arch" != "x86_64" ]; then
  echo "Instance $instance is $arch; the binary is built for x86_64 (see README)." >&2
  exit 1
fi

if [ "${SKIP_BUILD:-}" != "1" ]; then
  binary="$("$HERE/build-release.sh" "$PROJECT" | tail -n 1)"
else
  binary="$(find "projects/$PROJECT/bin" -maxdepth 1 -type f -perm -u+x | head -n 1)"
fi
[ -n "$binary" ] && [ -f "$binary" ] || { echo "No binary in projects/$PROJECT/bin/" >&2; exit 1; }

release="s3://$bucket/release"
aws s3 cp --region "$REGION" "$binary" "$release/$APP"
for f in Caddyfile caddy.service app.service install-release.sh; do
  aws s3 cp --region "$REGION" "$HERE/$f" "$release/$f"
done

commands="[\"set -e\",\"rm -rf /tmp/app-release\",\"aws s3 cp --region $REGION --recursive $release/ /tmp/app-release\",\"bash /tmp/app-release/install-release.sh $REGION $DOMAIN\"]"
command_id="$(aws ssm send-command --region "$REGION" --instance-ids "$instance" \
  --document-name AWS-RunShellScript --comment "$APP deploy" \
  --parameters "{\"commands\":$commands,\"executionTimeout\":[\"900\"]}" \
  --query Command.CommandId --output text)"
echo "Deploying to $instance (SSM command $command_id)..."

status=InProgress
while [ "$status" = "InProgress" ] || [ "$status" = "Pending" ] || [ "$status" = "Delayed" ]; do
  sleep 5
  status="$(aws ssm get-command-invocation --region "$REGION" --command-id "$command_id" \
    --instance-id "$instance" --query Status --output text 2>/dev/null || echo Pending)"
done
aws ssm get-command-invocation --region "$REGION" --command-id "$command_id" \
  --instance-id "$instance" --query '[StandardOutputContent,StandardErrorContent]' --output text
echo "Deploy status: $status"
[ "$status" = "Success" ]
