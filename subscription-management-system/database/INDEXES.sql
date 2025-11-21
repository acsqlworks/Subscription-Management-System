-- =============================================
-- INDEXES FOR PERFORMANCE OPTIMIZATION
-- =============================================

-- Customers
CREATE NONCLUSTERED INDEX IX_Customers_Status ON customers(customer_status) INCLUDE (customer_code, company_name);
CREATE NONCLUSTERED INDEX IX_Customers_Email ON customers(email);

-- Subscriptions
CREATE NONCLUSTERED INDEX IX_Subscriptions_Customer ON subscriptions(customer_id) INCLUDE (subscription_status, total_amount);
CREATE NONCLUSTERED INDEX IX_Subscriptions_Status ON subscriptions(subscription_status) INCLUDE (next_billing_date);
CREATE NONCLUSTERED INDEX IX_Subscriptions_NextBilling ON subscriptions(next_billing_date) WHERE subscription_status = 'Active';
CREATE NONCLUSTERED INDEX IX_Subscriptions_Plan ON subscriptions(plan_id);

-- Invoices
CREATE NONCLUSTERED INDEX IX_Invoices_Customer ON invoices(customer_id) INCLUDE (invoice_status, total_amount, amount_due);
CREATE NONCLUSTERED INDEX IX_Invoices_Status ON invoices(invoice_status) INCLUDE (due_date, amount_due);
CREATE NONCLUSTERED INDEX IX_Invoices_DueDate ON invoices(due_date) WHERE invoice_status IN ('Sent', 'Overdue');
CREATE NONCLUSTERED INDEX IX_Invoices_Subscription ON invoices(subscription_id);

-- Payments
CREATE NONCLUSTERED INDEX IX_Payments_Customer ON payments(customer_id) INCLUDE (payment_date, payment_amount);
CREATE NONCLUSTERED INDEX IX_Payments_Date ON payments(payment_date) INCLUDE (payment_status, payment_amount);
CREATE NONCLUSTERED INDEX IX_Payments_Status ON payments(payment_status);

-- Revenue Schedules
CREATE NONCLUSTERED INDEX IX_RevenueSchedules_Status ON revenue_schedules(schedule_status) INCLUDE (deferred_revenue);
CREATE NONCLUSTERED INDEX IX_RevenueSchedules_Subscription ON revenue_schedules(subscription_id);

-- Revenue Recognition Entries
CREATE NONCLUSTERED INDEX IX_RevenueEntries_Schedule ON revenue_recognition_entries(schedule_id) INCLUDE (recognition_amount, is_recognized);
CREATE NONCLUSTERED INDEX IX_RevenueEntries_Date ON revenue_recognition_entries(recognition_date) WHERE is_recognized = 0;

-- Audit Logs
CREATE NONCLUSTERED INDEX IX_AuditLogs_Table ON audit_logs(table_name, record_id) INCLUDE (action_type, changed_date);
CREATE NONCLUSTERED INDEX IX_AuditLogs_Date ON audit_logs(changed_date);

PRINT 'Indexes created successfully!';
GO
