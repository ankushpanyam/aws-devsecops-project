# Security controls

Every security control in this project, the threat it addresses, and where it lives in the code.

## Identity and access

| Control | Threat it addresses | Where |
|---|---|---|
| Temporary credentials (no long-lived access keys) | A leaked or stolen credential expires within hours, so the damage window is short instead of permanent. | AWS CLI profile setup |
| No SSH; Session Manager for shell access | No port 22 open for bots to brute-force and no SSH key files to lose or leak. Access goes through IAM and every session is logged in CloudTrail. | `iam.tf`, `compute.tf` |
| Least-privilege EC2 role (SSM + ECR pull only) | If the server is compromised, the attacker can't use its role to read data, create users, disable logging, or touch anything else in the account. | `iam.tf` |
| Read-only pipeline token (`contents: read`) | If a third-party action is compromised (as trivy-action was in March 2026), it can't push malicious code or modify the workflow to disable the scanners. | `.github/workflows/security.yml` |

## Network

| Control | Threat it addresses | Where |
|---|---|---|
| Default security group stripped of all rules | Anything launched without a security group gets no network access instead of open access between resources, preventing accidental exposure and lateral movement (CIS benchmark). | `network.tf` |
| App security group: port 80 from my IP only | Nobody else on the internet can reach the app, so scanners and bots never find it, and even an unknown app bug can't be exploited by anyone else. | `compute.tf` |

## Compute and containers

| Control | Threat it addresses | Where |
|---|---|---|
| IMDSv2 required | Blocks SSRF attacks that trick the server into fetching its own IAM credentials from the metadata service (the cause of the 2019 Capital One breach). | `compute.tf` |
| Encrypted EBS root volume | Disk data and snapshots are unreadable without the KMS key, protecting against leaked snapshots and detached volumes. | `compute.tf` |
| Non-root user in the container | If the app is exploited, the attacker gets an unprivileged user instead of root, so they can't modify the system or easily escape to the host. | `app/Dockerfile` |
| ECR immutable tags + scan on push | A tag can never be overwritten, so a malicious image can't be swapped in under a trusted version. Scan on push reports known CVEs for every image. | `ecr.tf` |

## Data and secrets

| Control | Threat it addresses | Where |
|---|---|---|
| Terraform state in encrypted, versioned S3 with a customer-managed KMS key | State can contain sensitive values; reading it requires access to both the bucket and the key. Versioning allows recovery from a corrupted or deleted state file. | `main.tf` |
| Sensitive values only in gitignored `terraform.tfvars` | My IP (the only address allowed in) and alert email (a phishing target) are never committed, since anything in a public repo's history is permanent. | `variables.tf`, `.gitignore` |

## Pipeline (shift left)

| Control | Threat it addresses | Where |
|---|---|---|
| Gitleaks | Secrets committed anywhere in git history (full-history scan). | `security.yml` |
| pip-audit | Python dependencies with known vulnerabilities. | `security.yml` |
| Checkov | Insecure Terraform configurations; findings are fixed or skipped with a documented reason. | `security.yml` |
| Trivy | Known CVEs in the container image (OS packages and libraries); fails on fixable Criticals. | `security.yml` |

## Detection and audit

| Control | Threat it addresses | Where |
|---|---|---|
| CloudTrail with log file validation | Records every API call; signed hourly digests make edited or deleted logs detectable, so attackers can't cover their tracks (integrity and non-repudiation). | `monitoring.tf` |
| 5 CIS benchmark alarms with SNS email alerts | CloudTrail only records; these alarms watch for the highest-risk events and email me within minutes, turning stored logs into real-time detection. | `monitoring.tf` |
| boto3 audit script | Catches drift and misconfigurations in the live account (public buckets, open security groups, users without MFA, IMDSv1) that code scanning can't see. | `scripts/audit.py` |

## Themes
- **Least privilege** at every layer: the EC2 role, the container user, the pipeline token.
- **Defense in depth:** IMDSv2 makes credentials hard to steal; least privilege limits the damage if they are. Gitleaks prevents leaks; temporary credentials limit them.
- **Secure defaults:** the default security group fails closed.
- **Prevent, then detect:** the pipeline stops problems before deployment; CloudTrail, alarms, and the audit script catch what gets through.