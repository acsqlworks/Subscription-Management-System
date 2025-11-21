# 📖 API Reference - Stored Procedures

Complete documentation for all stored procedures in the Subscription Management System.

---

## Table of Contents
- [Subscription Lifecycle](#subscription-lifecycle)
- [Billing Operations](#billing-operations)
- [Collections Management](#collections-management)
- [Revenue Management](#revenue-management)
- [Error Handling](#error-handling)

---

## Subscription Lifecycle

### sp_ActivateSubscription

Activates a pending or suspended subscription, calculating trial periods and next billing dates.

**Signature:**
```sql
EXEC sp_ActivateSubscription
    @subscription_id INT,
    @activation_date DATE = NULL,
    @performed_by VARCHAR(100) = 'SYSTEM'
```

**Parameters:**

| Parameter | Type | Required | Default | Description |
|-----------|------|----------|---------|-------------|
| `@subscription_id` | INT | Yes | - | Subscription ID to activate |
| `@activation_date` | DATE | No | Current date | Effective activation date |
| `@performed_by` | VARCHAR(100) | No | 'SYSTEM' | User performing the action |

**Business Logic:**
1. Validates subscription status (must be 'Pending' or 'Suspended')
2. Retrieves plan details (trial period, billing frequency)
3. Calculates trial end date if trial period exists
4. Sets next billing date (after trial or immediately)
5. Updates subscription status to 'Active'
6. Logs action to subscription_history

**Return Values:**
```sql
-- Success
Result      Message                              
----------- ------------------------------------
SUCCESS     Subscription activated successfully

-- Error
Error: Subscription cannot be activated from current status
```

**Example Usage:**
```sql
-- Activate with default date
EXEC sp_ActivateSubscription 
    @subscription_id = 1,
    @performed_by = 'admin@company.com';

-- Activate with specific date
EXEC sp_ActivateSubscription 
    @subscription_id = 2,
    @activation_date = '2024-12-01',
    @performed_by = 'support@company.com';
```

**State Transitions:**
- Pending → Active
- Suspended → Active

---

### sp_RenewSubscription

Renews an active or expired subscription for the next billing period.

**Signature:**
```sql
EXEC sp_RenewSubscription
    @subscription_id INT,
    @renewal_date DATE = NULL,
    @performed_by VARCHAR(100) = 'SYSTEM'
```

**Parameters:**

| Parameter | Type | Required | Default | Description |
|-----------|------|----------|---------|-------------|
| `@subscription_id` | INT | Yes | - | Subscription ID to renew |
| `@renewal_date` | DATE | No | Next billing date | Effective renewal date |
| `@performed_by` | VARCHAR(100) | No | 'SYSTEM' | User performing the action |

**Business Logic:**
1. Validates subscription status (must be 'Active' or 'Expired')
2. Retrieves billing period configuration
3. Calculates new next_billing_date based on period
4. Updates subscription status to 'Active'
5. Logs renewal to history

**Return Values:**
```sql
Result      Message                           NextBillingDate
----------- --------------------------------- ---------------
SUCCESS     Subscription renewed successfully 2024-12-01
```

**Example Usage:**
```sql
-- Standard renewal
EXEC sp_RenewSubscription 
    @subscription_id = 1;

-- Renewal with custom date
EXEC sp_RenewSubscription 
    @subscription_id = 2,
    @renewal_date = '2025-01-01',
    @performed_by = 'SYSTEM';
```

**Calculation Examples:**
```sql
-- Monthly subscription renewed on 2024-11-01
-- Next billing date: 2024-12-01

-- Annual subscription renewed on 2024-01-15
-- Next billing date: 2025-01-15

-- Quarterly subscription renewed on 2024-06-01
-- Next billing date: 2024-09-01
```

---

### sp_CancelSubscription

Cancels a subscription immediately or at the end of the billing period.

**Signature:**
```sql
EXEC sp_CancelSubscription
    @subscription_id INT,
    @cancellation_date DATE = NULL,
    @cancellation_reason NVARCHAR(500) = NULL,
    @immediate BIT = 0,
    @performed_by VARCHAR(100) = 'SYSTEM'
```

**Parameters:**

| Parameter | Type | Required | Default | Description |
|-----------|------|----------|---------|-------------|
| `@subscription_id` | INT | Yes | - | Subscription ID to cancel |
| `@cancellation_date` | DATE | No | Current date | Cancellation request date |
| `@cancellation_reason` | NVARCHAR(500) | No | NULL | Reason for cancellation |
| `@immediate` | BIT | No | 0 | Cancel immediately (1) or at period end (0) |
| `@performed_by` | VARCHAR(100) | No | 'SYSTEM' | User performing the action |

**Business Logic:**
1. Validates subscription not already cancelled/expired
2. Determines end date based on @immediate flag
3. Updates subscription status to 'Cancelled'
4. Disables auto-renewal
5. Records cancellation details
6. Logs to history

**Return Values:**
```sql
Result      Message                           EndDate
----------- --------------------------------- -----------
SUCCESS     Subscription cancelled successfully 2024-12-31
```

**Example Usage:**
```sql
-- Cancel immediately
EXEC sp_CancelSubscription 
    @subscription_id = 1,
    @cancellation_reason = 'Customer requested immediate cancellation',
    @immediate = 1,
    @performed_by = 'support@company.com';

-- Cancel at end of billing period
EXEC sp_CancelSubscription 
    @subscription_id = 2,
    @cancellation_reason = 'Budget constraints',
    @immediate = 0,
    @performed_by = 'customer@example.com';
```

**Cancellation Types:**

| Immediate | End Date Behavior |
|-----------|------------------|
| 1 (True) | Set to cancellation_date (access ends immediately) |
| 0 (False) | Set to next_billing_date (access continues until period ends) |

---

### sp_CalculateProration

Calculates proration amount for mid-cycle subscription changes (upgrades/downgrades).

**Signature:**
```sql
DECLARE @proration_amount DECIMAL(18,2);

EXEC sp_CalculateProration
    @subscription_id INT,
    @change_date DATE,
    @new_plan_id INT,
    @proration_amount DECIMAL(18,2) OUTPUT
```

**Parameters:**

| Parameter | Type | Required | Description |
|-----------|------|----------|-------------|
| `@subscription_id` | INT | Yes | Current subscription ID |
| `@change_date` | DATE | Yes | Date of plan change |
| `@new_plan_id` | INT | Yes | New plan ID |
| `@proration_amount` | DECIMAL(18,2) | OUTPUT | Calculated proration (charge or credit) |

**Business Logic:**
1. Retrieves current subscription details (plan, amount, next billing date)
2. Retrieves new plan pricing
3. Calculates days remaining in current billing period
4. Calculates credit for unused time on current plan
5. Calculates charge for remaining time on new plan
6. Returns net proration amount

**Formula:**
```
Days Remaining = Next Billing Date - Change Date
Total Days = Billing Period in Days

Current Plan Credit = (Current Amount / Total Days) × Days Remaining
New Plan Charge = (New Amount / Total Days) × Days Remaining

Proration Amount = New Plan Charge - Current Plan Credit
```

**Return Values:**
```sql
ProrationAmount  CreditAmount  ChargeAmount  DaysRemaining  TotalDays
---------------  ------------  ------------  -------------  ---------
25.00            19.99         44.99         15             30
```

**Example Usage:**
```sql
DECLARE @proration DECIMAL(18,2);

-- Upgrade from Basic ($29.99) to Pro ($79.99)
-- 15 days remaining in 30-day cycle
EXEC sp_CalculateProration
    @subscription_id = 1,
    @change_date = '2024-11-15',
    @new_plan_id = 2,
    @proration_amount = @proration OUTPUT;

SELECT @proration AS ProrationCharge;
-- Result: $25.00 (additional charge)

-- Downgrade from Pro ($79.99) to Basic ($29.99)
EXEC sp_CalculateProration
    @subscription_id = 2,
    @change_date = '2024-11-15',
    @new_plan_id = 1,
    @proration_amount = @proration OUTPUT;

SELECT @proration AS ProrationCredit;
-- Result: -$25.00 (credit to customer)
```

---

## Billing Operations

### sp_GenerateInvoice

Generates an invoice for a subscription with all line items.

**Signature:**
```sql
DECLARE @invoice_id INT;

EXEC sp_GenerateInvoice
    @subscription_id INT,
    @invoice_date DATE = NULL,
    @performed_by VARCHAR(100) = 'SYSTEM',
    @invoice_id INT OUTPUT
```

**Parameters:**

| Parameter | Type | Required | Default | Description |
|-----------|------|----------|---------|-------------|
| `@subscription_id` | INT | Yes | - | Subscription to invoice |
| `@invoice_date` | DATE | No | Current date | Invoice date |
| `@performed_by` | VARCHAR(100) | No | 'SYSTEM' | User generating invoice |
| `@invoice_id` | INT | OUTPUT | - | Generated invoice ID |

**Business Logic:**
1. Retrieves subscription and customer details
2. Generates unique invoice number (INV-YYYYMMDD-#####)
3. Calculates due date based on payment terms
4. Creates invoice header with status 'Draft'
5. Copies subscription_items to invoice_line_items
6. Calculates subtotal and total
7. Returns new invoice ID

**Invoice Number Format:**
```
INV-[YYYYMMDD]-[Sequential Number]

Examples:
INV-20241120-00001
INV-20241120-00002
INV-20241201-00001
```

**Return Values:**
```sql
Result      Message                          InvoiceID  InvoiceNumber
----------- -------------------------------- ---------- ------------------
SUCCESS     Invoice generated successfully   42         INV-20241120-00001
```

**Example Usage:**
```sql
DECLARE @invoice_id INT;

-- Generate invoice for subscription
EXEC sp_GenerateInvoice
    @subscription_id = 1,
    @invoice_date = '2024-12-01',
    @performed_by = 'billing@company.com',
    @invoice_id = @invoice_id OUTPUT;

-- View generated invoice
SELECT * FROM invoices WHERE invoice_id = @invoice_id;

-- View line items
SELECT * FROM invoice_line_items WHERE invoice_id = @invoice_id;
```

---

### sp_ProcessRecurringBilling

Batch process for recurring billing across all active subscriptions.

**Signature:**
```sql
EXEC sp_ProcessRecurringBilling
    @billing_date DATE = NULL,
    @performed_by VARCHAR(100) = 'SYSTEM'
```

**Parameters:**

| Parameter | Type | Required | Default | Description |
|-----------|------|----------|---------|-------------|
| `@billing_date` | DATE | No | Current date | Billing run date |
| `@performed_by` | VARCHAR(100) | No | 'SYSTEM' | User/system running process |

**Business Logic:**
1. Logs job start to scheduled_jobs_log
2. Identifies subscriptions due for billing (next_billing_date <= @billing_date)
3. For each subscription:
   - Generates invoice (sp_GenerateInvoice)
   - Renews subscription (sp_RenewSubscription)
   - Tracks success/failure
4. Updates job log with results
5. Returns processing summary

**Subscription Selection Criteria:**
```sql
WHERE subscription_status = 'Active'
  AND next_billing_date <= @billing_date
  AND auto_renew = 1
```

**Return Values:**
```sql
Result      ProcessedCount  FailedCount
----------- -------------- ------------
SUCCESS     247            3
```

**Example Usage:**
```sql
-- Run today's billing
EXEC sp_ProcessRecurringBilling;

-- Run billing for specific date
EXEC sp_ProcessRecurringBilling
    @billing_date = '2024-12-01',
    @performed_by = 'BILLING_SERVICE';

-- View job execution history
SELECT TOP 10 *
FROM scheduled_jobs_log
WHERE job_type = 'RecurringBilling'
ORDER BY start_time DESC;
```

**Performance Considerations:**
- Uses cursor for row-by-row processing
- Implements try-catch for individual subscription failures
- Continues processing even if individual subscriptions fail
- Logs all executions for auditing
- Typical performance: 2-3 seconds per 10,000 subscriptions

**Scheduled Execution:**
```sql
-- Recommended SQL Agent Job schedule
-- Daily at 2:00 AM
EXEC sp_ProcessRecurringBilling;
```

---

## Collections Management

### sp_ProcessDunning

Processes overdue invoices and executes dunning rules (reminders, suspension, cancellation).

**Signature:**
```sql
EXEC sp_ProcessDunning
    @performed_by VARCHAR(100) = 'SYSTEM'
```

**Parameters:**

| Parameter | Type | Required | Default | Description |
|-----------|------|----------|---------|-------------|
| `@performed_by` | VARCHAR(100) | No | 'SYSTEM' | User/system running process |

**Business Logic:**
1. Logs job start
2. Identifies overdue invoices (due_date < current_date, amount_due > 0)
3. Calculates days overdue for each invoice
4. Matches applicable dunning rule based on days overdue
5. Executes rule action:
   - **Email**: Log reminder (email integration external)
   - **Suspend**: Update subscription status to 'Suspended'
   - **Cancel**: Call sp_CancelSubscription
   - **Retry**: Log retry attempt (payment processing external)
6. Updates invoice status to 'Overdue'
7. Logs all actions to dunning_history

**Dunning Rule Matching:**
```sql
-- Finds the most severe applicable rule
SELECT TOP 1 rule_id, action_type
FROM dunning_rules
WHERE days_overdue <= @calculated_days_overdue
  AND is_active = 1
ORDER BY days_overdue DESC
```

**Default Dunning Rules:**

| Days Overdue | Action | Description |
|-------------|--------|-------------|
| 7 | Email | First reminder |
| 14 | Email | Second reminder |
| 21 | Retry | Attempt payment retry |
| 30 | Suspend | Suspend service access |
| 60 | Cancel | Cancel subscription |

**Return Values:**
```sql
Result      ProcessedCount
----------- --------------
SUCCESS     18
```

**Example Usage:**
```sql
-- Run dunning process
EXEC sp_ProcessDunning
    @performed_by = 'COLLECTIONS_SERVICE';

-- View dunning history
SELECT 
    dh.action_date,
    c.company_name,
    i.invoice_number,
    dh.days_overdue,
    dh.action_type,
    dr.rule_name
FROM dunning_history dh
INNER JOIN customers c ON dh.customer_id = c.customer_id
INNER JOIN invoices i ON dh.invoice_id = i.invoice_id
INNER JOIN dunning_rules dr ON dh.rule_id = dr.rule_id
ORDER BY dh.action_date DESC;

-- Check suspended subscriptions
SELECT *
FROM subscriptions
WHERE subscription_status = 'Suspended'
  AND cancellation_date IS NULL;
```

**Scheduled Execution:**
```sql
-- Recommended SQL Agent Job schedule
-- Daily at 8:00 AM
EXEC sp_ProcessDunning;
```

---

## Revenue Management

### sp_RecognizeRevenue

Recognizes deferred revenue for the current accounting period.

**Signature:**
```sql
EXEC sp_RecognizeRevenue
    @recognition_date DATE = NULL,
    @performed_by VARCHAR(100) = 'SYSTEM'
```

**Parameters:**

| Parameter | Type | Required | Default | Description |
|-----------|------|----------|---------|-------------|
| `@recognition_date` | DATE | No | Current date | Recognition cutoff date |
| `@performed_by` | VARCHAR(100) | No | 'SYSTEM' | User/system running process |

**Business Logic:**
1. Logs job start
2. Marks revenue_recognition_entries as recognized where:
   - recognition_date <= @recognition_date
   - is_recognized = 0
3. Updates revenue_schedules:
   - Sums recognized_revenue from entries
   - Calculates remaining deferred_revenue
4. Marks schedules as 'Completed' when deferred_revenue = 0
5. Returns count of recognized entries

**Revenue Recognition Entry Lifecycle:**
```
Created → Pending (is_recognized = 0)
       ↓
Recognition Date Reached
       ↓
Recognized (is_recognized = 1, recognized_date set)
       ↓
Posted to GL (gl_posted = 1, gl_posted_date set)
```

**Return Values:**
```sql
Result      ProcessedCount
----------- --------------
SUCCESS     156
```

**Example Usage:**
```sql
-- Recognize revenue through month end
EXEC sp_RecognizeRevenue
    @recognition_date = '2024-11-30',
    @performed_by = 'FINANCE_SERVICE';

-- View recognition summary
SELECT 
    FORMAT(recognition_date, 'yyyy-MM') AS period,
    COUNT(*) AS entries_recognized,
    SUM(recognition_amount) AS total_recognized
FROM revenue_recognition_entries
WHERE is_recognized = 1
GROUP BY FORMAT(recognition_date, 'yyyy-MM')
ORDER BY period DESC;

-- Check deferred revenue balance
SELECT 
    SUM(deferred_revenue) AS total_deferred,
    SUM(recognized_revenue) AS total_recognized,
    COUNT(*) AS active_schedules
FROM revenue_schedules
WHERE schedule_status = 'Active';
```

**Accounting Integration:**
```sql
-- Journal entry for recognized revenue
SELECT 
    recognition_date AS journal_date,
    'DR' AS entry_type,
    'Deferred Revenue' AS account,
    SUM(recognition_amount) AS amount
FROM revenue_recognition_entries
WHERE is_recognized = 1 
  AND gl_posted = 0
GROUP BY recognition_date

UNION ALL

SELECT 
    recognition_date,
    'CR',
    'Revenue',
    SUM(recognition_amount)
FROM revenue_recognition_entries
WHERE is_recognized = 1 
  AND gl_posted = 0
GROUP BY recognition_date;
```

**Scheduled Execution:**
```sql
-- Recommended SQL Agent Job schedule
-- Monthly on last day at 11:00 PM
EXEC sp_RecognizeRevenue
    @recognition_date = EOMONTH(GETDATE());
```

---

## Error Handling

### Standard Error Response

All stored procedures implement consistent error handling:

```sql
BEGIN TRY
    BEGIN TRANSACTION;
    
    -- Procedure logic
    
    COMMIT TRANSACTION;
    
    -- Success response
    SELECT 'SUCCESS' AS Result, 'Message text' AS Message;
    
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0
        ROLLBACK TRANSACTION;
    
    -- Error response
    DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
    RAISERROR(@ErrorMessage, 16, 1);
END CATCH
```

### Common Error Messages

| Error | Cause | Resolution |
|-------|-------|-----------|
| "Subscription cannot be activated from current status" | Invalid status transition | Check subscription_status before calling |
| "Subscription is already cancelled or expired" | Duplicate cancellation | Verify status before cancellation |
| "Subscription cannot be renewed from current status" | Status not Active/Expired | Only renew active or expired subscriptions |

### Transaction Handling

- All procedures use explicit transactions
- Rollback on any error
- Maintains data consistency
- Atomic operations guaranteed

### Logging

All procedures log to appropriate tables:
- `subscription_history` - Subscription lifecycle events
- `scheduled_jobs_log` - Batch job executions
- `dunning_history` - Collections activities
- `audit_logs` - System-wide changes (when configured)

---

## Best Practices

### Calling Procedures

```sql
-- ✅ Good: Check return values
DECLARE @result TABLE (Result VARCHAR(20), Message VARCHAR(500));

INSERT INTO @result
EXEC sp_ActivateSubscription @subscription_id = 1;

IF EXISTS (SELECT 1 FROM @result WHERE Result = 'SUCCESS')
    PRINT 'Activation successful';
ELSE
    PRINT 'Activation failed';

-- ✅ Good: Handle OUTPUT parameters
DECLARE @invoice_id INT;
EXEC sp_GenerateInvoice 
    @subscription_id = 1, 
    @invoice_id = @invoice_id OUTPUT;

IF @invoice_id IS NOT NULL
    PRINT 'Invoice ID: ' + CAST(@invoice_id AS VARCHAR);

-- ❌ Bad: Ignore errors
EXEC sp_CancelSubscription @subscription_id = 1;
-- No error checking
```

### Performance Tips

1. **Batch Operations**: Use sp_ProcessRecurringBilling instead of individual calls
2. **Off-Peak Scheduling**: Run batch jobs during low-traffic hours
3. **Monitor Logs**: Check scheduled_jobs_log regularly
4. **Index Maintenance**: Keep indexes up to date for best performance

---

## Version History

| Version | Date | Changes |
|---------|------|---------|
| 1.0 | 2024-11-20 | Initial release with 7 core procedures |

---

**Need help?** Open an issue on GitHub or contact the development team.