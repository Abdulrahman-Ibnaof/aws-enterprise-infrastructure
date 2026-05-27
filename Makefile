# Makefile — AWS Enterprise Infrastructure
# Usage: make <target> ENV=dev|staging|prod

ENV     ?= dev
REGION  ?= us-east-1
TFVARS  := environments/$(ENV)/terraform.tfvars
PLAN    := /tmp/tfplan-aws-$(ENV)

.DEFAULT_GOAL := help

.PHONY: help bootstrap init validate fmt lint plan apply destroy output kubeconfig costs clean

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-18s\033[0m %s\n", $$1, $$2}'

bootstrap: ## Create S3 state bucket + DynamoDB lock table (run once)
	@bash scripts/bootstrap.sh $(REGION)

init: ## Init Terraform for ENV
	terraform init -reconfigure \
		-backend-config="key=$(ENV)/infrastructure.tfstate" \
		-backend-config="region=$(REGION)"

validate: init ## Validate Terraform config
	terraform validate

fmt: ## Format all .tf files
	terraform fmt -recursive

lint: ## Run security scans (tfsec + checkov)
	@command -v tfsec    >/dev/null || (echo "brew install tfsec" && exit 1)
	@command -v checkov  >/dev/null || (echo "pip install checkov" && exit 1)
	tfsec . --tfvars-file $(TFVARS)
	checkov -d . --framework terraform --var-file $(TFVARS)

plan: init ## Plan for ENV
	terraform plan \
		-var-file=$(TFVARS) \
		-out=$(PLAN) \
		-detailed-exitcode

apply: ## Apply plan for ENV
	terraform apply $(PLAN)

apply-auto: init ## Plan + Apply without confirmation (CI only)
	terraform apply -var-file=$(TFVARS) -auto-approve

destroy: ## Destroy all resources for ENV (DANGEROUS)
	@echo "⚠️  About to DESTROY $(ENV) on AWS. Type 'yes' to confirm:"
	@read C && [ "$$C" = "yes" ] || (echo "Aborted." && exit 1)
	terraform destroy -var-file=$(TFVARS) -auto-approve

output: ## Show Terraform outputs
	terraform output -json | jq .

kubeconfig: ## Update local kubeconfig for EKS
	$(eval CLUSTER=$(shell terraform output -raw eks_cluster_name))
	aws eks update-kubeconfig --name $(CLUSTER) --region $(REGION)
	kubectl get nodes -o wide

costs: ## Estimate monthly costs with infracost
	@command -v infracost >/dev/null || (echo "brew install infracost && infracost auth login" && exit 1)
	infracost breakdown --path . --terraform-var-file $(TFVARS)

clean: ## Remove local Terraform state files
	rm -rf .terraform .terraform.lock.hcl $(PLAN) terraform.tfstate*
