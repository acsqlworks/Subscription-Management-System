-- =============================================
-- SAMPLE DATA FOR TESTING
-- =============================================

-- Insert System Configuration
INSERT INTO system_config (config_key, config_value, config_type, description)
VALUES 
    ('DefaultCurrency', 'USD', 'String', 'Default currency code'),
    ('DefaultPaymentTerms', '30', 'Integer', 'Default payment terms in days'),
    ('TaxRate', '0.08', 'Decimal', 'Default tax rate'),
    ('CompanyName', 'Subscription Services Inc.', 'String', 'Company name for invoices'),
    ('SupportEmail', 'support@subscriptionservices.com', 'String', 'Support email address');
GO

-- Insert Dunning Rules
INSERT INTO dunning_rules (rule_name, days_overdue, action_type, is_active)
VALUES 
    ('First Reminder', 7, 'Email', 1),
    ('Second Reminder', 14, 'Email', 1),
    ('Payment Retry', 21, 'Retry', 1),
    ('Suspend Service', 30, 'Suspend', 1),
    ('Cancel Subscription', 60, 'Cancel', 1);
GO

-- Insert Proration Rules
INSERT INTO proration_rules (rule_name, proration_type, calculation_method, credit_unused, charge_immediately, is_default)
VALUES 
    ('Daily Proration', 'Daily', 'Actual365', 1, 1, 1),
    ('Monthly Proration', 'Monthly', '30360', 1, 0, 0),
    ('No Proration', 'None', 'Actual365', 0, 1, 0);
GO

-- Insert Sample Subscription Plans
INSERT INTO subscription_plans (plan_code, plan_name, plan_description, billing_frequency, billing_period_months, base_price, setup_fee, trial_period_days, is_active)
VALUES 
    ('BASIC-M', 'Basic Monthly', 'Basic plan with monthly billing', 'Monthly', 1, 29.99, 0, 14, 1),
    ('PRO-M', 'Professional Monthly', 'Professional plan with monthly billing', 'Monthly', 1, 79.99, 49.99, 14, 1),
    ('ENT-M', 'Enterprise Monthly', 'Enterprise plan with monthly billing', 'Monthly', 1, 199.99, 99.99, 0, 1),
    ('BASIC-A', 'Basic Annual', 'Basic plan with annual billing (2 months free)', 'Annual', 12, 299.99, 0, 14, 1),
    ('PRO-A', 'Professional Annual', 'Professional plan with annual billing (2 months free)', 'Annual', 12, 799.99, 0, 14, 1);
GO

-- Insert Sample Customers
INSERT INTO customers (customer_code, company_name, email, phone, billing_address, customer_status, currency_code, payment_terms, created_by)
VALUES 
    ('CUST001', 'Acme Corporation', 'billing@acme.com', '555-0101', '123 Main St, New York, NY 10001', 'Active', 'USD', 30, 'SYSTEM'),
    ('CUST002', 'TechStart Inc', 'accounts@techstart.com', '555-0102', '456 Tech Ave, San Francisco, CA 94102', 'Active', 'USD', 15, 'SYSTEM'),
    ('CUST003', 'Global Solutions Ltd', 'finance@globalsolutions.com', '555-0103', '789 Business Blvd, Chicago, IL 60601', 'Active', 'USD', 30, 'SYSTEM'),
    ('CUST004', 'Innovation Labs', 'billing@innovationlabs.com', '555-0104', '321 Innovation Dr, Austin, TX 78701', 'Active', 'USD', 30, 'SYSTEM'),
    ('CUST005', 'Enterprise Systems', 'ap@enterprisesys.com', '555-0105', '654 Enterprise Way, Seattle, WA 98101', 'Active', 'USD', 45, 'SYSTEM');
GO

-- Insert Customer Contacts
INSERT INTO customer_contacts (customer_id, contact_name, contact_email, contact_phone, contact_type, is_primary)
SELECT customer_id, 'John Doe', email, phone, 'Primary', 1
FROM customers WHERE customer_code = 'CUST001'
UNION ALL
SELECT customer_id, 'Jane Smith', 'jane@techstart.com', '555-0202', 'Billing', 1
FROM customers WHERE customer_code = 'CUST002';
GO

-- Insert Sample Subscriptions
DECLARE @customer1_id INT = (SELECT customer_id FROM customers WHERE customer_code = 'CUST001');
DECLARE @customer2_id INT = (SELECT customer_id FROM customers WHERE customer_code = 'CUST002');
DECLARE @customer3_id INT = (SELECT customer_id FROM customers WHERE customer_code = 'CUST003');

DECLARE @plan_basic_m INT = (SELECT plan_id FROM subscription_plans WHERE plan_code = 'BASIC-M');
DECLARE @plan_pro_m INT = (SELECT plan_id FROM subscription_plans WHERE plan_code = 'PRO-M');
DECLARE @plan_ent_m INT = (SELECT plan_id FROM subscription_plans WHERE plan_code = 'ENT-M');

INSERT INTO subscriptions (
    subscription_code, customer_id, plan_id, subscription_status, 
    start_date, next_billing_date, billing_frequency, billing_period_months,
    quantity, unit_price, total_amount, created_by
)
VALUES 
    ('SUB-001', @customer1_id, @plan_pro_m, 'Active', '2024-01-01', '2024-12-01', 'Monthly', 1, 1, 79.99, 79.99, 'SYSTEM'),
    ('SUB-002', @customer2_id, @plan_basic_m, 'Active', '2024-02-15', '2024-12-15', 'Monthly', 1, 1, 29.99, 29.99, 'SYSTEM'),
    ('SUB-003', @customer3_id, @plan_ent_m, 'Active', '2024-03-01', '2024-12-01', 'Monthly', 1, 1, 199.99, 199.99, 'SYSTEM');
GO

PRINT 'Sample data inserted successfully!';
GO
