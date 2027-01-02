name: infra Terraform

on:
  workflow_dispatch:
    inputs:
      apply:
        description: "Run terraform apply after plan"
        type: boolean
        default: false
      cluster_version:
        description: "EKS Kubernetes version"
        type: string
        default: "1.37"

env:
  AWS_REGION: us-east-1
  TF_VERSION: "1.17.3"
  TF_WORKING_DIR: EKS-Terraform

concurrency:
  group: terraform-${{ github.ref }}
  cancel-in-progress: false

permissions:
  contents: read

jobs:
  terraform:
    name: Terraform Validate, Plan & Apply
    runs-on: ubuntu-latest

    steps:
      # ============================================================
      # CHECKOUT REPOSITORY
      # ============================================================
      - name: Checkout Repository
        uses: actions/checkout@v7

      # ============================================================
      # AWS AUTHENTICATION
      # ============================================================
      - name: Configure AWS Credentials
        uses: aws-actions/configure-aws-credentials@v6.3.3
        with:
          aws-access-key-id: ${{ secrets.AWS_ACCESS_KEY_ID }}
          aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          aws-region: ${{ env.AWS_REGION }}

      - name: Verify AWS Identity
        run: aws sts get-caller-identity

      # ============================================================
      # TERRAFORM SETUP
      # ============================================================
      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v4
        with:
          terraform_version: ${{ env.TF_VERSION }}

      - name: Terraform Version
        run: terraform version

      # ============================================================
      # TERRAFORM FORMAT, INIT & VALIDATE
      # ============================================================
      - name: Terraform Format Check
        working-directory: ${{ env.TF_WORKING_DIR }}
        run: terraform fmt -check -diff

      - name: Terraform Init
        working-directory: ${{ env.TF_WORKING_DIR }}
        run: terraform init -input=false

      - name: Terraform Validate
        working-directory: ${{ env.TF_WORKING_DIR }}
        run: terraform validate

      # ============================================================
      # TERRAFORM PLAN
      # ============================================================
      - name: Terraform Plan
        working-directory: ${{ env.TF_WORKING_DIR }}
        run: terraform plan -input=false -var="cluster_version=${{ inputs.cluster_version }}" -out=tfplan

      # ============================================================
      # TERRAFORM APPLY
      # ============================================================
      - name: Terraform Apply
        if: inputs.apply
        working-directory: ${{ env.TF_WORKING_DIR }}
        run: terraform apply -input=false -auto-approve tfplan

      # ============================================================
      # TERRAFORM OUTPUTS
      # ============================================================
      - name: Terraform Outputs
        if: inputs.apply
        working-directory: ${{ env.TF_WORKING_DIR }}
        run: terraform output
