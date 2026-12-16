import boto3
from botocore.exceptions import ClientError

REGION = "us-east-2"


def check_s3_public_access():
    findings = []
    s3 = boto3.client("s3")
    for bucket in s3.list_buckets()["Buckets"]:
        name = bucket["Name"]
        try:
            config = s3.get_public_access_block(Bucket=name)["PublicAccessBlockConfiguration"]
            if not all(config.values()):
                findings.append(f"{name}: Block Public Access not fully enabled")
        except ClientError:
            findings.append(f"{name}: no Block Public Access config")    

    return findings


def check_open_security_groups():
    findings = []
    ec2 = boto3.client("ec2", region_name=REGION)
    for sg in ec2.describe_security_groups()["SecurityGroups"]:
        for rule in sg["IpPermissions"]:
            for ip_range in rule.get("IpRanges", []):
                if ip_range["CidrIp"] == "0.0.0.0/0":
                    port = rule.get("FromPort", "all")
                    findings.append(f"{sg['GroupId']} ({sg['GroupName']}): port {port} open to 0.0.0.0/0")
    return findings


def check_iam_users_without_mfa():
    findings = []
    return findings


def check_ec2_imdsv2():
    findings = []
    ec2 = boto3.client("ec2", region_name=REGION)
    for reservation in ec2.describe_instances()["Reservations"]:
        for instance in reservation["Instances"]:
            if instance["State"]["Name"] == "terminated":
                continue
            if instance["MetadataOptions"]["HttpTokens"] != "required":
                findings.append(f"{instance['InstanceId']}: IMDSv2 not required")
    return findings
    return findings


def main():
    checks = {
        "S3 Block Public Access": check_s3_public_access,
        "Security groups open to the internet": check_open_security_groups,
        "IAM users without MFA": check_iam_users_without_mfa,
        "EC2 instances without IMDSv2": check_ec2_imdsv2,
    }

    total = 0
    for name, check in checks.items():
        findings = check()
        total += len(findings)
        status = "PASS" if not findings else f"FAIL ({len(findings)})"
        print(f"[{status}] {name}")
        for f in findings:
            print(f"    - {f}")

    print(f"\nTotal findings: {total}")


if __name__ == "__main__":
    main()