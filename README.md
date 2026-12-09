# AWS DevSecOps Project

A secure AWS environment built with Terraform that deploys a containerized FastAPI app. A GitHub Actions security pipeline scans every push for leaked secrets, vulnerable dependencies, Terraform misconfigurations, and container vulnerabilities. Security is built in from the start: no SSH, least-privilege IAM, encrypted state, and documented triage of every scanner finding.

## What's deployed

- **Network:** VPC with public and private subnets across two AZs; private subnets have no internet route
- **Security groups:** default SG stripped of all rules; app SG allows HTTP only from my IP and HTTPS outbound only
- **IAM:** least-privilege EC2 role that can only pull from this project's ECR repo, plus SSM access; no stored keys
- **ECR:** private repo with immutable tags and vulnerability scan on push
- **EC2:** Amazon Linux 2023 with IMDSv2 required, encrypted root volume, and no SSH (managed via SSM Session Manager); pulls and runs the container automatically at boot
- **Terraform state:** remote S3 backend with KMS encryption, versioning, public access blocked, state locking, and `prevent_destroy`

## Security pipeline

Runs on every push and pull request to `main` via GitHub Actions.

| Scanner | What it checks |
|---|---|
| Gitleaks | Secrets (API keys, tokens, passwords) across the full commit history |
| pip-audit | Python dependencies for known vulnerabilities (CVEs) |
| Checkov | Terraform for security misconfigurations against best-practice policies |
| Trivy | The built container image (OS packages and libraries) for known vulnerabilities |

## Gate policy and triage

The pipeline fails the build on any detected secret, any vulnerable Python dependency, any unskipped Checkov finding, or any fixable Critical vulnerability in the container image. Checkov findings were triaged individually: real gaps were fixed, and accepted risks are documented in code with `checkov:skip` comments explaining the reason (e.g., public subnets are intentional to avoid NAT gateway cost).

## Roadmap

- [x] **Week 1 – Foundation:** dev tools, AWS account setup and lockdown (MFA, temporary credentials, billing protection), Terraform fundamentals
- [x] **Week 2 – Infrastructure as Code:** secure S3 bucket (public access blocked, encryption, versioning), remote Terraform state, VPC with public/private subnets, least-privilege IAM roles
- [x] **Week 3 – Application:** small Python API, containerized with Docker, deployed to AWS
- [x] **Week 4 – Security Pipeline:** GitHub Actions workflow running Gitleaks (secrets), pip-audit (dependencies), Checkov (Terraform misconfigurations), and Trivy (container images); builds fail on secrets, vulnerable dependencies, unskipped misconfigurations, and fixable Critical image vulnerabilities
- [ ] **Week 5 – Detection & Monitoring:** CloudTrail and GuardDuty, logs sent to a SIEM with detection rules, Python (boto3) script auditing for common misconfigurations
- [ ] **Week 6 – Documentation:** architecture diagram, security controls write-up, lessons learned