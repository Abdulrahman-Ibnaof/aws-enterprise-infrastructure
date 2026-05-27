#!/usr/bin/env bash
# =============================================================================
# bootstrap.sh — Creates S3 state bucket + DynamoDB lock table for Terraform
# Run ONCE before the first `terraform init`
# Usage: ./scripts/bootstrap.sh [region] [project-name]
# =============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
info()  { echo -e "${GREEN}[INFO]${NC}  $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*" >&2; exit 1; }
head()  { echo -e "\n${CYAN}━━━ $* ━━━${NC}"; }

AWS_REGION="${1:-us-east-1}"
PROJECT="${2:-myapp}"

# ── Check prerequisites ───────────────────────────────────────────────────────
command -v aws >/dev/null || error "AWS CLI not found. Install: https://aws.amazon.com/cli/"
command -v jq  >/dev/null || error "jq not found. Install: brew install jq / apt install jq"

head "AWS Identity Check"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
CALLER=$(aws sts get-caller-identity --query Arn --output text)
info "Account ID : $ACCOUNT_ID"
info "Caller     : $CALLER"
info "Region     : $AWS_REGION"

BUCKET_NAME="tf-state-${ACCOUNT_ID}-${PROJECT}"
TABLE_NAME="terraform-state-lock-${PROJECT}"

# ── S3 State Bucket ───────────────────────────────────────────────────────────
head "S3 State Bucket"
if aws s3api head-bucket --bucket "$BUCKET_NAME" 2>/dev/null; then
  warn "Bucket $BUCKET_NAME already exists — skipping creation"
else
  info "Creating bucket: $BUCKET_NAME"
  if [ "$AWS_REGION" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "$BUCKET_NAME" --region "$AWS_REGION" --no-cli-pager
  else
    aws s3api create-bucket \
      --bucket "$BUCKET_NAME" \
      --region "$AWS_REGION" \
      --create-bucket-configuration LocationConstraint="$AWS_REGION" \
      --no-cli-pager
  fi
fi

info "Enabling versioning..."
aws s3api put-bucket-versioning \
  --bucket "$BUCKET_NAME" \
  --versioning-configuration Status=Enabled

info "Enabling AES-256 encryption..."
aws s3api put-bucket-encryption \
  --bucket "$BUCKET_NAME" \
  --server-side-encryption-configuration '{
    "Rules": [{
      "ApplyServerSideEncryptionByDefault": { "SSEAlgorithm": "AES256" },
      "BucketKeyEnabled": true
    }]
  }'

info "Blocking all public access..."
aws s3api put-public-access-block \
  --bucket "$BUCKET_NAME" \
  --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

info "Adding lifecycle rule (expire old state versions after 90 days)..."
aws s3api put-bucket-lifecycle-configuration \
  --bucket "$BUCKET_NAME" \
  --lifecycle-configuration '{
    "Rules": [{
      "ID": "expire-old-versions",
      "Status": "Enabled",
      "NoncurrentVersionExpiration": { "NoncurrentDays": 90 }
    }]
  }'

# ── DynamoDB Lock Table ───────────────────────────────────────────────────────
head "DynamoDB Lock Table"
if aws dynamodb describe-table --table-name "$TABLE_NAME" --region "$AWS_REGION" 2>/dev/null | jq -e '.Table.TableStatus' >/dev/null; then
  warn "Table $TABLE_NAME already exists — skipping creation"
else
  info "Creating DynamoDB table: $TABLE_NAME"
  aws dynamodb create-table \
    --table-name "$TABLE_NAME" \
    --attribute-definitions AttributeName=LockID,AttributeType=S \
    --key-schema AttributeName=LockID,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST \
    --region "$AWS_REGION" \
    --tags Key=ManagedBy,Value=terraform Key=Project,Value="$PROJECT" \
    --no-cli-pager

  info "Waiting for table to be active..."
  aws dynamodb wait table-exists --table-name "$TABLE_NAME" --region "$AWS_REGION"
fi

# ── Output ────────────────────────────────────────────────────────────────────
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo -e "${GREEN}✅  Bootstrap complete!${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "Update backend block in main.tf:"
echo ""
echo '  backend "s3" {'
echo "    bucket         = \"$BUCKET_NAME\""
echo '    key            = "${ENV}/infrastructure.tfstate"'
echo "    region         = \"$AWS_REGION\""
echo '    encrypt        = true'
echo "    dynamodb_table = \"$TABLE_NAME\""
echo '  }'
echo ""
echo "Next steps:"
echo "  make init ENV=dev"
echo "  make plan ENV=dev"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
