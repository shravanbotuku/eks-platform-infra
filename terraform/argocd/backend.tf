# State lives in the bootstrap bucket. Bucket and key are passed at init, so
# the account ID stays out of Git. scripts/argocd.sh does this for you:
#   terraform init -backend-config="bucket=<state bucket>" -backend-config="key=<env>/argocd.tfstate"
terraform {
  backend "s3" {
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true # lock with a .tflock file in the bucket, no DynamoDB table
  }
}
