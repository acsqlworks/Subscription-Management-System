-- =============================================
-- REPORTING VIEWS
-- =============================================

-- =============================================
-- View: Customer Summary
-- =============================================
CREATE VIEW vw_CustomerSummary
AS
SELECT 
    c.customer_id,
    c.customer_code,
    c.company_name,
    c.email,
    c.customer_status,
    COUNT(DISTINCT s.subscription_id) AS total_subscriptions,
    SUM(CASE WHEN s.subscription_status = 'Active' THEN 1 ELSE 0 END) AS active_subscriptions,
    SUM(s.total_amount) AS total_subscription_value,
    COUNT(DISTINCT i.invoice_id) AS total_invoices,
    ISNULL(SUM(i.total_amount), 0) AS total_invoiced,
    ISNULL(SUM(i.amount_paid), 0) AS total_paid,
    ISNULL(SUM(i.amount_due), 0) AS total_outstanding,
    MAX(i.invoice_date) AS last_invoice_date,
    MAX(p.payment_date) AS last_payment_date
FROM customers c
LEFT JOIN subscriptions s ON c.customer_id = s.customer_id
LEFT JOIN invoices i ON c.customer_id = i.customer_id
LEFT JOIN payments p ON c.customer_id = p.customer_id
GROUP BY 
    c.customer_id, c.customer_code, c.company_name, 
    c.email, c.customer_status;
GO

-- =============================================
-- View: Subscription Details
-- =============================================
CREATE VIEW vw_SubscriptionDetails
AS
SELECT 
    s.subscription_id,
    s.subscription_code,
    c.customer_code,
    c.company_name,
    p.plan_name,
    p.billing_frequency,
    s.subscription_status,
    s.start_date,
    s.end_date,
    s.next_billing_date,
    s.total_amount,
    s.currency_code,
    DATEDIFF(DAY, s.start_date, ISNULL(s.end_date, GETDATE())) AS subscription_days,
    CASE 
        WHEN s.subscription_status = 'Active' THEN s.total_amount
        ELSE 0
    END AS mrr, -- Monthly Recurring Revenue
    s.created_date
FROM subscriptions s
INNER JOIN customers c ON s.customer_id = c.customer_id
INNER JOIN subscription_plans p ON s.plan_id = p.plan_id;
GO

-- =============================================
-- View: Invoice Aging Report
-- =============================================
CREATE VIEW vw_InvoiceAging
AS
SELECT 
    i.invoice_id,
    i.invoice_number,
    c.customer_code,
    c.company_name,
    i.invoice_date,
    i.due_date,
    i.invoice_status,
    i.total_amount,
    i.amount_paid,
    i.amount_due,
    DATEDIFF(DAY, i.due_date, GETDATE()) AS days_overdue,
    CASE 
        WHEN i.invoice_status = 'Paid' THEN 'Paid'
        WHEN DATEDIFF(DAY, i.due_date, GETDATE()) <= 0 THEN 'Current'
        WHEN DATEDIFF(DAY, i.due_date, GETDATE()) BETWEEN 1 AND 30 THEN '1-30 Days'
        WHEN DATEDIFF(DAY, i.due_date, GETDATE()) BETWEEN 31 AND 60 THEN '31-60 Days'
        WHEN DATEDIFF(DAY, i.due_date, GETDATE()) BETWEEN 61 AND 90 THEN '61-90 Days'
        ELSE '90+ Days'
    END AS aging_bucket
FROM invoices i
INNER JOIN customers c ON i.customer_id = c.customer_id
WHERE i.invoice_status != 'Void';
GO

-- =============================================
-- View: Revenue Recognition Summary
-- =============================================
CREATE VIEW vw_RevenueRecognitionSummary
AS
SELECT 
    rs.schedule_id,
    i.invoice_number,
    c.company_name,
    s.subscription_code,
    rs.total_revenue,
    rs.recognized_revenue,
    rs.deferred_revenue,
    rs.recognition_start_date,
    rs.recognition_end_date,
    rs.schedule_status,
    CAST(CASE 
        WHEN rs.total_revenue > 0 THEN (rs.recognized_revenue / rs.total_revenue) * 100
        ELSE 0
    END AS DECIMAL(5,2)) AS recognition_percentage
FROM revenue_schedules rs
INNER JOIN invoice_line_items ili ON rs.invoice_line_item_id = ili.line_item_id
INNER JOIN invoices i ON ili.invoice_id = i.invoice_id
INNER JOIN customers c ON i.customer_id = c.customer_id
LEFT JOIN subscriptions s ON rs.subscription_id = s.subscription_id;
GO

-- =============================================
-- View: Monthly Recurring Revenue (MRR)
-- =============================================
CREATE VIEW vw_MRR
AS
SELECT 
    YEAR(s.start_date) AS year,
    MONTH(s.start_date) AS month,
    DATEFROMPARTS(YEAR(s.start_date), MONTH(s.start_date), 1) AS period_date,
    COUNT(DISTINCT s.subscription_id) AS subscription_count,
    SUM(CASE 
        WHEN p.billing_frequency = 'Monthly' THEN s.total_amount
        WHEN p.billing_frequency = 'Quarterly' THEN s.total_amount / 3
        WHEN p.billing_frequency = 'SemiAnnual' THEN s.total_amount / 6
        WHEN p.billing_frequency = 'Annual' THEN s.total_amount / 12
        ELSE 0
    END) AS mrr,
    SUM(CASE 
        WHEN p.billing_frequency = 'Annual' THEN s.total_amount
        ELSE 0
    END) AS arr -- Annual Recurring Revenue
FROM subscriptions s
INNER JOIN subscription_plans p ON s.plan_id = p.plan_id
WHERE s.subscription_status = 'Active'
GROUP BY YEAR(s.start_date), MONTH(s.start_date);
GO

-- =============================================
-- View: Churn Analysis
-- =============================================
CREATE VIEW vw_ChurnAnalysis
AS
SELECT 
    YEAR(s.cancellation_date) AS year,
    MONTH(s.cancellation_date) AS month,
    DATEFROMPARTS(YEAR(s.cancellation_date), MONTH(s.cancellation_date), 1) AS period_date,
    COUNT(DISTINCT s.subscription_id) AS churned_subscriptions,
    SUM(s.total_amount) AS churned_revenue,
    s.cancellation_reason,
    AVG(DATEDIFF(DAY, s.start_date, s.cancellation_date)) AS avg_subscription_lifetime_days
FROM subscriptions s
WHERE s.subscription_status = 'Cancelled'
  AND s.cancellation_date IS NOT NULL
GROUP BY 
    YEAR(s.cancellation_date), 
    MONTH(s.cancellation_date),
    s.cancellation_reason;
GO

-- =============================================
-- View: Payment Success Rate
-- =============================================
CREATE VIEW vw_PaymentMetrics
AS
SELECT 
    YEAR(payment_date) AS year,
    MONTH(payment_date) AS month,
    DATEFROMPARTS(YEAR(payment_date), MONTH(payment_date), 1) AS period_date,
    payment_method,
    payment_status,
    COUNT(*) AS transaction_count,
    SUM(payment_amount) AS total_amount,
    AVG(payment_amount) AS avg_transaction_amount
FROM payments
GROUP BY 
    YEAR(payment_date), 
    MONTH(payment_date),
    payment_method,
    payment_status;
GO

PRINT 'Views created successfully!';
GO
