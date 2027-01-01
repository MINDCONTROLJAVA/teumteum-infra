# AWS Budgets Monthly $1 Cost Guard
# Sends email alerts at 80% actual spend and 100% forecasted spend to prevent
# accidental lingering resources after a Cold DR drill.
resource "aws_budgets_budget" "monthly_cost_guard" {
  name         = "${var.project_name}-${var.environment}-monthly-1usd-budget"
  budget_type  = "COST"
  limit_amount = var.monthly_budget_limit_usd
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = var.budget_alert_emails
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = var.budget_alert_emails
  }
}
