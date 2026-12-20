terraform {
  required_version = ">= 1.10, < 2.0"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.0" }
  }
}
provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.aws_account_id]
  default_tags { tags = { Project = var.project, Session = "24", ManagedBy = "Terraform" } }
}
variable "aws_account_id" {
  type = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Supply the intended 12-digit sandbox AWS account ID."
  }
}
variable "aws_region" { default = "ap-south-1" }
variable "project" {
  default = "devops49-s24"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,19}$", var.project))
    error_message = "Use a lowercase project name of 3 to 20 characters."
  }
}
variable "repository_url" {
  type = string
  validation {
    condition     = can(regex("^https://github.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+(\\.git)?$", var.repository_url))
    error_message = "Supply the public classroom GitHub repository HTTPS URL without credentials."
  }
}
variable "instructor_cidr" {
  type = string
  validation {
    condition     = can(cidrhost(var.instructor_cidr, 0)) && endswith(var.instructor_cidr, "/32")
    error_message = "Supply your public IPv4 address as a /32."
  }
}
variable "enable_ci_host" { default = true }
variable "ci_instance_type" { default = "t3.large" }
data "aws_availability_zones" "available" { state = "available" }
data "aws_ssm_parameter" "ami" { name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64" }
locals {
  bucket    = "${var.project}-${var.aws_account_id}-${var.aws_region}-tfstate"
  role_base = "arn:aws:iam::${var.aws_account_id}:role/${var.project}"
  trust_ci  = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { AWS = aws_iam_role.ci.arn }, Action = "sts:AssumeRole" }] })
}
resource "aws_s3_bucket" "state" {
  bucket        = local.bucket
  force_destroy = false
  lifecycle { prevent_destroy = true }
}
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration { status = "Enabled" }
}
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}
resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_policy" "tls" {
  bucket = aws_s3_bucket.state.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{ Sid = "RequireTLS", Effect = "Deny", Principal = "*", Action = "s3:*", Resource = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"], Condition = { Bool = { "aws:SecureTransport" = "false" } } }] })
}
resource "aws_iam_role" "ci" {
  name               = "${var.project}-ci-host"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { Service = "ec2.amazonaws.com" }, Action = "sts:AssumeRole" }] })
}
resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ci.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
resource "aws_iam_role" "infra" {
  name                 = "${var.project}-infra"
  max_session_duration = 7200
  assume_role_policy   = local.trust_ci
}
resource "aws_iam_role" "app" {
  name               = "${var.project}-app"
  assume_role_policy = local.trust_ci
}
resource "aws_iam_role_policy" "assume" {
  name   = "pipeline-roles"
  role   = aws_iam_role.ci.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Action = "sts:AssumeRole", Resource = [aws_iam_role.infra.arn, aws_iam_role.app.arn] }] })
}
resource "aws_iam_role_policy" "infra" {
  name = "classroom-provisioning"
  role = aws_iam_role.infra.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    { Sid = "NetworkProvisioning", Effect = "Allow", Action = ["ec2:Describe*", "ec2:CreateVpc", "ec2:DeleteVpc", "ec2:ModifyVpcAttribute", "ec2:CreateSubnet", "ec2:DeleteSubnet", "ec2:ModifySubnetAttribute", "ec2:CreateInternetGateway", "ec2:DeleteInternetGateway", "ec2:AttachInternetGateway", "ec2:DetachInternetGateway", "ec2:CreateRouteTable", "ec2:DeleteRouteTable", "ec2:CreateRoute", "ec2:DeleteRoute", "ec2:AssociateRouteTable", "ec2:DisassociateRouteTable", "ec2:ReplaceRouteTableAssociation", "ec2:CreateLaunchTemplate", "ec2:CreateLaunchTemplateVersion", "ec2:DeleteLaunchTemplate", "ec2:DeleteLaunchTemplateVersions", "ec2:ModifyLaunchTemplate", "ec2:CreateNatGateway", "ec2:DeleteNatGateway", "ec2:AllocateAddress", "ec2:ReleaseAddress", "ec2:CreateSecurityGroup", "ec2:DeleteSecurityGroup", "ec2:AuthorizeSecurityGroupIngress", "ec2:RevokeSecurityGroupIngress", "ec2:AuthorizeSecurityGroupEgress", "ec2:RevokeSecurityGroupEgress", "ec2:CreateTags", "ec2:DeleteTags"], Resource = "*" },
    { Sid = "EKS", Effect = "Allow", Action = "eks:*", Resource = ["arn:aws:eks:${var.aws_region}:${var.aws_account_id}:cluster/${var.project}-*", "arn:aws:eks:${var.aws_region}:${var.aws_account_id}:nodegroup/${var.project}-*/*/*", "arn:aws:eks:${var.aws_region}:${var.aws_account_id}:addon/${var.project}-*/*/*", "arn:aws:eks:${var.aws_region}:${var.aws_account_id}:access-entry/${var.project}-*/*", "arn:aws:eks:${var.aws_region}:${var.aws_account_id}:podidentityassociation/${var.project}-*/*"] },
    { Sid = "EKSDiscovery", Effect = "Allow", Action = ["eks:ListClusters", "eks:DescribeAddonVersions", "eks:DescribeClusterVersions"], Resource = "*" },
    { Sid = "ClassIAM", Effect = "Allow", Action = ["iam:CreateRole", "iam:DeleteRole", "iam:GetRole", "iam:UpdateAssumeRolePolicy", "iam:TagRole", "iam:UntagRole", "iam:ListRolePolicies", "iam:GetRolePolicy", "iam:ListInstanceProfilesForRole", "iam:ListAttachedRolePolicies", "iam:AttachRolePolicy", "iam:DetachRolePolicy", "iam:PassRole", "iam:CreatePolicy", "iam:DeletePolicy", "iam:GetPolicy", "iam:GetPolicyVersion", "iam:CreatePolicyVersion", "iam:DeletePolicyVersion", "iam:ListPolicyVersions", "iam:TagPolicy", "iam:UntagPolicy"], Resource = ["${local.role_base}-eks-*", "arn:aws:iam::${var.aws_account_id}:policy/${var.project}-*"] },
    { Sid = "ServiceLinkedRoles", Effect = "Allow", Action = "iam:CreateServiceLinkedRole", Resource = "*", Condition = { StringEquals = { "iam:AWSServiceName" = ["eks.amazonaws.com", "eks-nodegroup.amazonaws.com", "autoscaling.amazonaws.com", "elasticloadbalancing.amazonaws.com"] } } },
    { Sid = "Repo", Effect = "Allow", Action = ["ecr:CreateRepository", "ecr:DeleteRepository", "ecr:DescribeRepositories", "ecr:ListTagsForResource", "ecr:TagResource", "ecr:UntagResource", "ecr:PutLifecyclePolicy", "ecr:GetLifecyclePolicy", "ecr:DeleteLifecyclePolicy", "ecr:PutImageTagMutability", "ecr:PutImageScanningConfiguration"], Resource = "arn:aws:ecr:${var.aws_region}:${var.aws_account_id}:repository/${var.project}-*" },
    { Sid = "Logs", Effect = "Allow", Action = ["logs:CreateLogGroup", "logs:DeleteLogGroup", "logs:DescribeLogGroups", "logs:PutRetentionPolicy", "logs:TagResource", "logs:UntagResource", "logs:ListTagsForResource"], Resource = "*" },
    { Sid = "StateBucket", Effect = "Allow", Action = ["s3:ListBucket", "s3:GetBucketLocation"], Resource = aws_s3_bucket.state.arn },
    { Sid = "PlatformState", Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"], Resource = "${aws_s3_bucket.state.arn}/platform/*" }
  ] })
}
resource "aws_iam_role_policy" "app" {
  name = "application-release"
  role = aws_iam_role.app.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    { Effect = "Allow", Action = "ecr:GetAuthorizationToken", Resource = "*" },
    { Effect = "Allow", Action = ["ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:DescribeImages", "ecr:DescribeRepositories"], Resource = "arn:aws:ecr:${var.aws_region}:${var.aws_account_id}:repository/${var.project}-cloudcart" },
    { Effect = "Allow", Action = "eks:DescribeCluster", Resource = "arn:aws:eks:${var.aws_region}:${var.aws_account_id}:cluster/${var.project}-eks" }
  ] })
}
resource "aws_iam_instance_profile" "ci" {
  name = "${var.project}-ci"
  role = aws_iam_role.ci.name
}
resource "aws_vpc" "ci" {
  cidr_block           = "172.30.0.0/24"
  enable_dns_support   = true
  enable_dns_hostnames = true
}
resource "aws_internet_gateway" "ci" { vpc_id = aws_vpc.ci.id }
resource "aws_subnet" "ci" {
  vpc_id                  = aws_vpc.ci.id
  cidr_block              = "172.30.0.0/26"
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true
}
resource "aws_route_table" "ci" {
  vpc_id = aws_vpc.ci.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.ci.id
  }
}
resource "aws_route_table_association" "ci" {
  subnet_id      = aws_subnet.ci.id
  route_table_id = aws_route_table.ci.id
}
resource "aws_security_group" "ci" {
  name    = "${var.project}-ci"
  vpc_id  = aws_vpc.ci.id
  ingress = []
  # SSM provides browser/terminal access. No inbound ports, SSH keys, or public Jenkins UI.
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
resource "aws_instance" "ci" {
  count                  = var.enable_ci_host ? 1 : 0
  ami                    = data.aws_ssm_parameter.ami.value
  instance_type          = var.ci_instance_type
  subnet_id              = aws_subnet.ci.id
  vpc_security_group_ids = [aws_security_group.ci.id]
  iam_instance_profile   = aws_iam_instance_profile.ci.name
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }
  root_block_device {
    volume_size           = 60
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }
  user_data  = templatefile("${path.module}/userdata.sh.tftpl", { repository_url = var.repository_url })
  tags       = { Name = "${var.project}-jenkins" }
  depends_on = [aws_route_table_association.ci, aws_iam_role_policy.assume, aws_iam_role_policy_attachment.ssm]
}
resource "aws_eip" "ci" {
  count    = var.enable_ci_host ? 1 : 0
  domain   = "vpc"
  instance = aws_instance.ci[0].id
}
output "environment" {
  value = { project = var.project, aws_account_id = var.aws_account_id, aws_region = var.aws_region, state_bucket = aws_s3_bucket.state.id, infra_role_arn = aws_iam_role.infra.arn, app_role_arn = aws_iam_role.app.arn, cluster_name = "${var.project}-eks", namespace = "cloudcart", ecr_repository = "${var.project}-cloudcart", instructor_cidr = var.instructor_cidr, ci_public_cidr = var.enable_ci_host ? "${aws_eip.ci[0].public_ip}/32" : null, kubernetes_version = "1.37", node_instance_type = "t3.medium" }
}
output "ci_instance_id" { value = var.enable_ci_host ? aws_instance.ci[0].id : null }
output "state_bucket" { value = aws_s3_bucket.state.id }
