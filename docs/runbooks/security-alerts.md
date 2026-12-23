# Security alerts by email

When the firewall blocks five or more SQL injection attempts within a minute, a CloudWatch alarm writes to the SNS topic
`<project>-<environment>-security-alerts`. Terraform creates both (`terraform/modules/network/alerts.tf`).

The email address is not in Terraform: this repository is public, and plans are shown on pull requests. Add it once after
each rebuild of the network layer. The command asks for the address:

```bash
read -r -p "Email: " address; topic=$(aws sns list-topics --region us-east-1 --query "Topics[?ends_with(TopicArn, ':platform-dev-security-alerts')].TopicArn" --output text | tr -d '\r'); aws sns subscribe --region us-east-1 --topic-arn "$topic" --protocol email --notification-endpoint "$address"
```

AWS then sends an email with a link. No alert arrives until that link is opened.
