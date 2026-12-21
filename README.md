## Docs
- [Security controls](docs/security-controls.md): every control and the threat it addresses
- [Lessons learned](docs/lessons-learned.md): what broke, why, and how I fixed it

# AWS DevSecOps Project

A secure AWS environment built with Terraform that deploys a containerized FastAPI app. A GitHub Actions security pipeline scans every push for leaked secrets, vulnerable dependencies, Terraform misconfigurations, and container vulnerabilities. Security is built in from the start: no SSH, least-privilege IAM, encrypted state, and documented triage of every scanner finding.

## Architecture

### Build, deploy, and access
```mermaid
flowchart LR
    Dev[Developer] -->|git push| GH[GitHub repo]
    GH --> Scans["CI scans<br/>Gitleaks · pip-audit · Checkov · Trivy"]

    Me["Me (my Mac)"] -->|docker push| ECR
    Me --> SSM

    subgraph AWS[AWS us-east-2]
        ECR[(ECR<br/>devsecops-app)]
        SSM[Session Manager]
        subgraph VPC[VPC 10.0.0.0/16]
            IGW[Internet Gateway] --> SG["Security group<br/>port 80 from my IP only"]
            SG --> EC2["EC2 t3.micro<br/>IMDSv2 required"]
            EC2 --> App["Docker container<br/>FastAPI"]
        end
        ECR -->|pull via IAM role| EC2
        SSM -->|shell, no SSH| EC2
    end

    User[Browser] -->|HTTP GET| IGW
```

### Monitoring and detection

```mermaid
flowchart LR
    Event["API call in the account<br/>e.g. security group change"] --> CT[CloudTrail]
    CT --> S3[(S3 log bucket<br/>365-day retention)]
    FL[VPC flow logs] --> S3
    CT --> CWL[CloudWatch Logs]
    CWL --> MF[5 CIS metric filters]
    MF --> Alarm[CloudWatch alarms]
    Alarm --> SNS[SNS topic]
    SNS -->|email| Inbox[My inbox]

    Audit["audit.py (boto3)"] -.->|read-only checks| APIs["S3 · EC2 · IAM APIs"]
```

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

The pipeline fails the build on any detected secret, any vulnerable Python dependency, any unskipped Checkov finding, or any fixable Critical vulnerability in the container image. Checkov findings were triaged individually: real gaps were fixed, and accepted risks are documented in code with `checkov:skip` comments explaining the reason (e.g., public subnets are intentional to avoid NAT gateway 
cost).


## Monitoring and detection

### Logging
- **CloudTrail:** multi-region trail with log file validation (proves logs weren't altered), recording every API call in the account. Logs are stored in a private, versioned S3 bucket with a 365-day lifecycle and streamed to CloudWatch Logs for real-time detection.
- **VPC flow logs:** all network traffic metadata for the VPC, delivered to S3.

### Detections
CloudWatch metric filters watch the CloudTrail log stream, based on the CIS AWS Foundations Benchmark. Each one has an alarm that fires on a single matching event.

| Alarm | What it catches | Why it matters |
|---|---|---|
| `root-account-usage` | Any activity by the root user | Root should almost never be used; activity may mean compromise |
| `cloudtrail-changes` | CloudTrail modified, stopped, or deleted | Attackers disable logging to cover their tracks |
| `iam-policy-changes` | IAM policies created, changed, or attached | Privilege escalation usually starts here |
| `security-group-changes` | Security group rules added or removed | Could expose resources to the internet |
| `console-login-failures` | Failed AWS console sign-ins | Possible password guessing |

The detections are defined once in a `locals` map and created with `for_each`, so adding a new detection is one map entry.

### Alerting
All alarms notify an SNS topic with an email subscription. The email address is passed in as a Terraform variable whose value lives in a gitignored `terraform.tfvars`, so it never appears in the public repo.

### Why not GuardDuty?
GuardDuty was the first choice, but an AWS Organizations SCP on the Free plan explicitly denies it, and an explicit deny overrides any IAM permission. Instead of upgrading, I built the detections above myself, which also meant learning how they work under the hood.

### Audit script
`scripts/audit.py` is a read-only boto3 script that checks the live account for drift and common misconfigurations:
- S3 buckets without Block Public Access fully enabled
- Security groups that allow inbound traffic from `0.0.0.0/0`
- IAM users without MFA
- EC2 instances that don't require IMDSv2

Run with `python scripts/audit.py`.

### Testing it
To prove both layers work, I created a temporary security group with SSH (port 22) open to `0.0.0.0/0`. The audit script flagged it (`[FAIL (1)] Security groups open to the internet`), and the `security-group-changes` alarm sent an email alert within minutes. I then deleted the group and the script returned to all PASS.



## Roadmap

- [x] **Week 1 – Foundation:** dev tools, AWS account setup and lockdown (MFA, temporary credentials, billing protection), Terraform fundamentals
- [x] **Week 2 – Infrastructure as Code:** secure S3 bucket (public access blocked, encryption, versioning), remote Terraform state, VPC with public/private subnets, least-privilege IAM roles
- [x] **Week 3 – Application:** small Python API, containerized with Docker, deployed to AWS
- [x] **Week 4 – Security Pipeline:** GitHub Actions workflow running Gitleaks (secrets), pip-audit (dependencies), Checkov (Terraform misconfigurations), and Trivy (container images); builds fail on secrets, vulnerable dependencies, unskipped misconfigurations, and fixable Critical image vulnerabilities
- [x] **Week 5 – Detection & Monitoring:** CloudTrail to S3 and CloudWatch Logs, VPC flow logs, 5 CIS benchmark alarms with SNS email alerts, and a boto3 audit script, tested end to end with a deliberately misconfigured security groupauditing for common misconfigurations
- [x] **Week 6 – Documentation:** architecture diagram, security controls write-up, lessons learned




