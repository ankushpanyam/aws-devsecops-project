# Lessons learned

What broke while building this project, why, and what I took from it.

### GuardDuty was blocked even with full admin access

**What broke:** `terraform apply` for GuardDuty failed with `AccessDenied`, even though I was using a full-access role.

**Why:** My account is on the AWS Free plan, which sits inside an AWS Organization with a Service Control Policy (SCP) that explicitly denies GuardDuty. A plain `aws guardduty create-detector` from the CLI was denied too, which confirmed it wasn't a Terraform problem.

**Fix:** Instead of upgrading the plan, I built my own detections: CloudTrail streaming to CloudWatch Logs, five CIS benchmark metric filters, and alarms that email me through SNS.

**Lesson:** In AWS, an explicit deny always wins. An SCP deny overrides any IAM permission, even admin. Building the detections myself also taught me how threat detection works under the hood instead of treating it as a black box.

### Private subnet vs. budget: a design trade-off

**What broke:** I planned to put the app server in a private subnet, but my private subnets have no route to the internet, so the server couldn't reach ECR to pull its image or Session Manager for admin access.

**Why:** Private subnets normally reach AWS services through a NAT gateway, which costs about $32/month. On a portfolio budget I skipped it.

**Fix:** I moved the server to a public subnet with compensating controls: inbound HTTP only from my IP, no SSH or port 22, admin access through Session Manager, IMDSv2, and a least-privilege role. The private subnets are reserved for a future database.

**Lesson:** Security decisions are trade-offs, not absolutes. In production I'd keep the server private and use a NAT gateway or VPC endpoints (private connections to ECR, S3, and SSM that never touch the internet). When the ideal setup isn't available, document the decision and add compensating controls.

### Reading the plan caught a change I didn't mean to make

**What broke:** While deleting a comment in `compute.tf`, I accidentally deleted the `from_port = 443` line on the app security group's egress rule.

**Why it mattered:** The plan showed `from_port = 443 -> null`. That egress rule is how the EC2 reaches ECR and Session Manager over HTTPS, so applying it would have stopped the server from pulling its image or accepting admin sessions.

**Fix:** I restored the line before applying, and the plan then showed only the intended change.

**Lesson:** Always read the full plan before `apply`, especially the `->` lines, which show exactly what will change. A "harmless" edit to a comment can still change infrastructure.

### A refactor that changed nothing in AWS (on purpose)

**What broke:** I refactored my CIS detections from separate hardcoded blocks into one `for_each` loop, using `moved` blocks so Terraform would migrate the existing root-account alarm instead of destroying and recreating it. The targeted apply failed with "Moved resource instances excluded by targeting."

**Why:** My `-target` flags only named the new addresses. A `moved` block needs both its old and new addresses included in the apply.

**Fix:** I added `-target` flags for the old addresses too. After the apply, the root-account alarm still showed its original last-updated timestamp, proving it was migrated, not recreated.

**Lesson:** A pure refactor should change nothing in AWS. Recreating the alarm would have left a gap in monitoring and lost its history. `moved` blocks avoid that, and `-target` is a sharp tool: it skips anything you don't name, including both ends of a move.

### A check that has only ever passed hasn't been tested

**The risk:** My audit script returned all PASS on the first run. That could mean my account was clean, or that a check was broken. A typo in a field name, for example, would also print PASS forever.

**How I tested it:** I created a temporary security group with SSH (port 22) open to `0.0.0.0/0`, then ran the script. It reported `[FAIL (1)]` with the group's ID and port. The `security-group-changes` CloudWatch alarm also emailed me within minutes, so both detection layers caught the same change. I then deleted the group and the script returned to all PASS.

**Lesson:** A check that has never failed is unproven. Testing detections against a known-bad case is the only way to trust them, which is the same idea behind security teams running attack simulations against their own alerts.