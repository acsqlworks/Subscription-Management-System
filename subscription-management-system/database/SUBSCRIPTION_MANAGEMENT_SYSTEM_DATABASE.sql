-- =============================================
-- SUBSCRIPTION MANAGEMENT SYSTEM DATABASE
-- Version: 1.0
-- Description: Enterprise-grade subscription billing system
-- =============================================

USE master;
GO

-- Create Database
IF NOT EXISTS (SELECT * FROM sys.databases WHERE name = 'SubscriptionManagementDB')
BEGIN
    CREATE DATABASE SubscriptionManagementDB;
END
GO

USE SubscriptionManagementDB;
GO

-- =============================================
-- SECTION 1: CUSTOMER MANAGEMENT TABLES
-- =============================================

-- Customers Table
CREATE TABLE customers (
    customer_id INT IDENTITY(1,1) PRIMARY KEY,
    customer_code VARCHAR(50) UNIQUE NOT NULL,
    company_name NVARCHAR(200) NOT NULL,
    email VARCHAR(255) NOT NULL,
    phone VARCHAR(50),
    billing_address NVARCHAR(500),
    shipping_address NVARCHAR(500),
    tax_id VARCHAR(50),
    currency_code VARCHAR(3) DEFAULT 'USD',
    customer_status VARCHAR(20) DEFAULT 'Active' CHECK (customer_status IN ('Active', 'Inactive', 'Suspended')),
    credit_limit DECIMAL(18,2),
    payment_terms INT DEFAULT 30, -- Days
    created_date DATETIME DEFAULT GETDATE(),
    modified_date DATETIME DEFAULT GETDATE(),
    created_by VARCHAR(100),
    modified_by VARCHAR(100)
);
GO

-- Customer Contacts
CREATE TABLE customer_contacts (
    contact_id INT IDENTITY(1,1) PRIMARY KEY,
    customer_id INT NOT NULL,
    contact_name NVARCHAR(200) NOT NULL,
    contact_email VARCHAR(255) NOT NULL,
    contact_phone VARCHAR(50),
    contact_type VARCHAR(50) CHECK (contact_type IN ('Primary', 'Billing', 'Technical', 'Other')),
    is_primary BIT DEFAULT 0,
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);
GO

-- Customer Payment Methods
CREATE TABLE customer_payment_methods (
    payment_method_id INT IDENTITY(1,1) PRIMARY KEY,
    customer_id INT NOT NULL,
    payment_type VARCHAR(50) CHECK (payment_type IN ('CreditCard', 'BankAccount', 'PayPal', 'Wire', 'Check')),
    is_default BIT DEFAULT 0,
    card_last_four VARCHAR(4),
    card_type VARCHAR(20),
    expiry_month INT,
    expiry_year INT,
    bank_account_last_four VARCHAR(4),
    payment_gateway VARCHAR(50),
    gateway_token VARCHAR(255), -- Encrypted token
    is_active BIT DEFAULT 1,
    created_date DATETIME DEFAULT GETDATE(),
    modified_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);
GO

-- =============================================
-- SECTION 2: SUBSCRIPTION PLAN TABLES
-- =============================================

-- Subscription Plans
CREATE TABLE subscription_plans (
    plan_id INT IDENTITY(1,1) PRIMARY KEY,
    plan_code VARCHAR(50) UNIQUE NOT NULL,
    plan_name NVARCHAR(200) NOT NULL,
    plan_description NVARCHAR(1000),
    billing_frequency VARCHAR(20) CHECK (billing_frequency IN ('Monthly', 'Quarterly', 'SemiAnnual', 'Annual', 'OneTime')),
    billing_period_months INT NOT NULL,
    base_price DECIMAL(18,2) NOT NULL,
    setup_fee DECIMAL(18,2) DEFAULT 0,
    currency_code VARCHAR(3) DEFAULT 'USD',
    trial_period_days INT DEFAULT 0,
    is_active BIT DEFAULT 1,
    allow_proration BIT DEFAULT 1,
    revenue_recognition_rule VARCHAR(50) DEFAULT 'RatableRecognition',
    created_date DATETIME DEFAULT GETDATE(),
    modified_date DATETIME DEFAULT GETDATE()
);
GO

-- Plan Features (for tiered pricing)
CREATE TABLE plan_features (
    feature_id INT IDENTITY(1,1) PRIMARY KEY,
    plan_id INT NOT NULL,
    feature_name NVARCHAR(200) NOT NULL,
    feature_value NVARCHAR(500),
    feature_type VARCHAR(50) CHECK (feature_type IN ('Boolean', 'Numeric', 'Text')),
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (plan_id) REFERENCES subscription_plans(plan_id)
);
GO

-- =============================================
-- SECTION 3: SUBSCRIPTION TABLES
-- =============================================

-- Subscriptions
CREATE TABLE subscriptions (
    subscription_id INT IDENTITY(1,1) PRIMARY KEY,
    subscription_code VARCHAR(50) UNIQUE NOT NULL,
    customer_id INT NOT NULL,
    plan_id INT NOT NULL,
    subscription_status VARCHAR(20) DEFAULT 'Pending' CHECK (subscription_status IN ('Pending', 'Active', 'Suspended', 'Cancelled', 'Expired', 'PastDue')),
    start_date DATE NOT NULL,
    end_date DATE,
    trial_end_date DATE,
    next_billing_date DATE,
    billing_frequency VARCHAR(20),
    billing_period_months INT,
    quantity INT DEFAULT 1,
    unit_price DECIMAL(18,2) NOT NULL,
    discount_percentage DECIMAL(5,2) DEFAULT 0,
    discount_amount DECIMAL(18,2) DEFAULT 0,
    total_amount DECIMAL(18,2) NOT NULL,
    currency_code VARCHAR(3) DEFAULT 'USD',
    auto_renew BIT DEFAULT 1,
    cancellation_date DATE,
    cancellation_reason NVARCHAR(500),
    cancelled_by VARCHAR(100),
    created_date DATETIME DEFAULT GETDATE(),
    modified_date DATETIME DEFAULT GETDATE(),
    created_by VARCHAR(100),
    modified_by VARCHAR(100),
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    FOREIGN KEY (plan_id) REFERENCES subscription_plans(plan_id)
);
GO

-- Subscription Items (for add-ons and usage-based billing)
CREATE TABLE subscription_items (
    item_id INT IDENTITY(1,1) PRIMARY KEY,
    subscription_id INT NOT NULL,
    item_type VARCHAR(50) CHECK (item_type IN ('Base', 'Addon', 'Usage', 'OneTime')),
    item_name NVARCHAR(200) NOT NULL,
    item_description NVARCHAR(500),
    quantity DECIMAL(18,4) DEFAULT 1,
    unit_price DECIMAL(18,2) NOT NULL,
    total_price DECIMAL(18,2) NOT NULL,
    billing_frequency VARCHAR(20),
    is_active BIT DEFAULT 1,
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (subscription_id) REFERENCES subscriptions(subscription_id)
);
GO

-- Subscription History (Audit Trail)
CREATE TABLE subscription_history (
    history_id INT IDENTITY(1,1) PRIMARY KEY,
    subscription_id INT NOT NULL,
    action_type VARCHAR(50) CHECK (action_type IN ('Created', 'Activated', 'Renewed', 'Modified', 'Suspended', 'Cancelled', 'Expired', 'Reactivated')),
    action_date DATETIME DEFAULT GETDATE(),
    old_status VARCHAR(20),
    new_status VARCHAR(20),
    old_value NVARCHAR(MAX), -- JSON format
    new_value NVARCHAR(MAX), -- JSON format
    notes NVARCHAR(1000),
    performed_by VARCHAR(100),
    FOREIGN KEY (subscription_id) REFERENCES subscriptions(subscription_id)
);
GO

-- =============================================
-- SECTION 4: BILLING & INVOICING TABLES
-- =============================================

-- Billing Cycles
CREATE TABLE billing_cycles (
    cycle_id INT IDENTITY(1,1) PRIMARY KEY,
    cycle_code VARCHAR(50) UNIQUE NOT NULL,
    cycle_name NVARCHAR(100) NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    billing_date DATE NOT NULL,
    due_date DATE NOT NULL,
    cycle_status VARCHAR(20) DEFAULT 'Open' CHECK (cycle_status IN ('Open', 'Processing', 'Completed', 'Closed')),
    total_invoices INT DEFAULT 0,
    total_amount DECIMAL(18,2) DEFAULT 0,
    created_date DATETIME DEFAULT GETDATE()
);
GO

-- Invoices
CREATE TABLE invoices (
    invoice_id INT IDENTITY(1,1) PRIMARY KEY,
    invoice_number VARCHAR(50) UNIQUE NOT NULL,
    customer_id INT NOT NULL,
    subscription_id INT,
    cycle_id INT,
    invoice_date DATE NOT NULL,
    due_date DATE NOT NULL,
    invoice_status VARCHAR(20) DEFAULT 'Draft' CHECK (invoice_status IN ('Draft', 'Pending', 'Sent', 'Paid', 'PartiallyPaid', 'Overdue', 'Cancelled', 'Void')),
    subtotal DECIMAL(18,2) NOT NULL,
    tax_amount DECIMAL(18,2) DEFAULT 0,
    discount_amount DECIMAL(18,2) DEFAULT 0,
    total_amount DECIMAL(18,2) NOT NULL,
    amount_paid DECIMAL(18,2) DEFAULT 0,
    amount_due DECIMAL(18,2) NOT NULL,
    currency_code VARCHAR(3) DEFAULT 'USD',
    payment_terms INT DEFAULT 30,
    notes NVARCHAR(1000),
    sent_date DATETIME,
    paid_date DATETIME,
    created_date DATETIME DEFAULT GETDATE(),
    modified_date DATETIME DEFAULT GETDATE(),
    created_by VARCHAR(100),
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    FOREIGN KEY (subscription_id) REFERENCES subscriptions(subscription_id),
    FOREIGN KEY (cycle_id) REFERENCES billing_cycles(cycle_id)
);
GO

-- Invoice Line Items
CREATE TABLE invoice_line_items (
    line_item_id INT IDENTITY(1,1) PRIMARY KEY,
    invoice_id INT NOT NULL,
    subscription_item_id INT,
    line_number INT NOT NULL,
    item_description NVARCHAR(500) NOT NULL,
    item_type VARCHAR(50) CHECK (item_type IN ('Subscription', 'Setup', 'Usage', 'Addon', 'Credit', 'Adjustment')),
    quantity DECIMAL(18,4) DEFAULT 1,
    unit_price DECIMAL(18,2) NOT NULL,
    discount_percentage DECIMAL(5,2) DEFAULT 0,
    discount_amount DECIMAL(18,2) DEFAULT 0,
    tax_amount DECIMAL(18,2) DEFAULT 0,
    line_total DECIMAL(18,2) NOT NULL,
    service_period_start DATE,
    service_period_end DATE,
    revenue_schedule_id INT,
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (invoice_id) REFERENCES invoices(invoice_id),
    FOREIGN KEY (subscription_item_id) REFERENCES subscription_items(item_id)
);
GO

-- =============================================
-- SECTION 5: PAYMENT TABLES
-- =============================================

-- Payments
CREATE TABLE payments (
    payment_id INT IDENTITY(1,1) PRIMARY KEY,
    payment_number VARCHAR(50) UNIQUE NOT NULL,
    customer_id INT NOT NULL,
    payment_date DATE NOT NULL,
    payment_amount DECIMAL(18,2) NOT NULL,
    payment_method VARCHAR(50) CHECK (payment_method IN ('CreditCard', 'BankAccount', 'PayPal', 'Wire', 'Check', 'Cash')),
    payment_status VARCHAR(20) DEFAULT 'Pending' CHECK (payment_status IN ('Pending', 'Completed', 'Failed', 'Refunded', 'Cancelled')),
    transaction_id VARCHAR(255), -- Gateway transaction ID
    payment_gateway VARCHAR(50),
    currency_code VARCHAR(3) DEFAULT 'USD',
    reference_number VARCHAR(100),
    notes NVARCHAR(1000),
    failure_reason NVARCHAR(500),
    processed_date DATETIME,
    created_date DATETIME DEFAULT GETDATE(),
    created_by VARCHAR(100),
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);
GO

-- Payment Allocations (Payment to Invoice mapping)
CREATE TABLE payment_allocations (
    allocation_id INT IDENTITY(1,1) PRIMARY KEY,
    payment_id INT NOT NULL,
    invoice_id INT NOT NULL,
    allocation_amount DECIMAL(18,2) NOT NULL,
    allocation_date DATETIME DEFAULT GETDATE(),
    notes NVARCHAR(500),
    FOREIGN KEY (payment_id) REFERENCES payments(payment_id),
    FOREIGN KEY (invoice_id) REFERENCES invoices(invoice_id)
);
GO

-- =============================================
-- SECTION 6: REVENUE RECOGNITION TABLES
-- =============================================

-- Revenue Schedules
CREATE TABLE revenue_schedules (
    schedule_id INT IDENTITY(1,1) PRIMARY KEY,
    invoice_line_item_id INT NOT NULL,
    subscription_id INT,
    total_revenue DECIMAL(18,2) NOT NULL,
    recognized_revenue DECIMAL(18,2) DEFAULT 0,
    deferred_revenue DECIMAL(18,2) NOT NULL,
    recognition_start_date DATE NOT NULL,
    recognition_end_date DATE NOT NULL,
    recognition_rule VARCHAR(50) DEFAULT 'RatableRecognition',
    schedule_status VARCHAR(20) DEFAULT 'Active' CHECK (schedule_status IN ('Active', 'Completed', 'Cancelled')),
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (invoice_line_item_id) REFERENCES invoice_line_items(line_item_id),
    FOREIGN KEY (subscription_id) REFERENCES subscriptions(subscription_id)
);
GO

-- Revenue Recognition Entries
CREATE TABLE revenue_recognition_entries (
    entry_id INT IDENTITY(1,1) PRIMARY KEY,
    schedule_id INT NOT NULL,
    recognition_date DATE NOT NULL,
    recognition_amount DECIMAL(18,2) NOT NULL,
    period_start_date DATE NOT NULL,
    period_end_date DATE NOT NULL,
    is_recognized BIT DEFAULT 0,
    recognized_date DATETIME,
    gl_posted BIT DEFAULT 0,
    gl_posted_date DATETIME,
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (schedule_id) REFERENCES revenue_schedules(schedule_id)
);
GO

-- =============================================
-- SECTION 7: DUNNING MANAGEMENT TABLES
-- =============================================

-- Dunning Rules
CREATE TABLE dunning_rules (
    rule_id INT IDENTITY(1,1) PRIMARY KEY,
    rule_name NVARCHAR(100) NOT NULL,
    days_overdue INT NOT NULL,
    action_type VARCHAR(50) CHECK (action_type IN ('Email', 'Suspend', 'Cancel', 'Retry')),
    email_template NVARCHAR(MAX),
    is_active BIT DEFAULT 1,
    retry_count INT DEFAULT 0,
    created_date DATETIME DEFAULT GETDATE()
);
GO

-- Dunning History
CREATE TABLE dunning_history (
    dunning_id INT IDENTITY(1,1) PRIMARY KEY,
    invoice_id INT NOT NULL,
    customer_id INT NOT NULL,
    rule_id INT NOT NULL,
    action_date DATETIME DEFAULT GETDATE(),
    action_type VARCHAR(50),
    days_overdue INT,
    email_sent BIT DEFAULT 0,
    email_sent_date DATETIME,
    retry_attempted BIT DEFAULT 0,
    retry_result VARCHAR(50),
    notes NVARCHAR(1000),
    FOREIGN KEY (invoice_id) REFERENCES invoices(invoice_id),
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    FOREIGN KEY (rule_id) REFERENCES dunning_rules(rule_id)
);
GO

-- =============================================
-- SECTION 8: PRORATION & ADJUSTMENTS
-- =============================================

-- Proration Rules
CREATE TABLE proration_rules (
    rule_id INT IDENTITY(1,1) PRIMARY KEY,
    rule_name NVARCHAR(100) NOT NULL,
    proration_type VARCHAR(50) CHECK (proration_type IN ('Daily', 'Monthly', 'None')),
    calculation_method VARCHAR(50) CHECK (calculation_method IN ('Actual365', 'Actual360', '30360')),
    credit_unused BIT DEFAULT 1,
    charge_immediately BIT DEFAULT 1,
    is_default BIT DEFAULT 0,
    created_date DATETIME DEFAULT GETDATE()
);
GO

-- Subscription Adjustments
CREATE TABLE subscription_adjustments (
    adjustment_id INT IDENTITY(1,1) PRIMARY KEY,
    subscription_id INT NOT NULL,
    adjustment_type VARCHAR(50) CHECK (adjustment_type IN ('Upgrade', 'Downgrade', 'Proration', 'Credit', 'Charge')),
    adjustment_date DATE NOT NULL,
    old_plan_id INT,
    new_plan_id INT,
    old_amount DECIMAL(18,2),
    new_amount DECIMAL(18,2),
    adjustment_amount DECIMAL(18,2) NOT NULL,
    proration_days INT,
    reason NVARCHAR(500),
    invoice_id INT,
    created_date DATETIME DEFAULT GETDATE(),
    created_by VARCHAR(100),
    FOREIGN KEY (subscription_id) REFERENCES subscriptions(subscription_id),
    FOREIGN KEY (old_plan_id) REFERENCES subscription_plans(plan_id),
    FOREIGN KEY (new_plan_id) REFERENCES subscription_plans(plan_id),
    FOREIGN KEY (invoice_id) REFERENCES invoices(invoice_id)
);
GO

-- =============================================
-- SECTION 9: AUDIT & SYSTEM TABLES
-- =============================================

-- Audit Logs
CREATE TABLE audit_logs (
    log_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    table_name VARCHAR(100) NOT NULL,
    record_id INT NOT NULL,
    action_type VARCHAR(20) CHECK (action_type IN ('INSERT', 'UPDATE', 'DELETE')),
    old_values NVARCHAR(MAX), -- JSON
    new_values NVARCHAR(MAX), -- JSON
    changed_by VARCHAR(100),
    changed_date DATETIME DEFAULT GETDATE(),
    ip_address VARCHAR(50),
    user_agent NVARCHAR(500)
);
GO

-- System Configuration
CREATE TABLE system_config (
    config_id INT IDENTITY(1,1) PRIMARY KEY,
    config_key VARCHAR(100) UNIQUE NOT NULL,
    config_value NVARCHAR(MAX),
    config_type VARCHAR(50),
    description NVARCHAR(500),
    is_encrypted BIT DEFAULT 0,
    modified_date DATETIME DEFAULT GETDATE(),
    modified_by VARCHAR(100)
);
GO

-- Scheduled Jobs Log
CREATE TABLE scheduled_jobs_log (
    log_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    job_name VARCHAR(200) NOT NULL,
    job_type VARCHAR(50) CHECK (job_type IN ('RecurringBilling', 'DunningProcess', 'RevenueRecognition', 'DataExport', 'DataImport')),
    start_time DATETIME NOT NULL,
    end_time DATETIME,
    job_status VARCHAR(20) CHECK (job_status IN ('Running', 'Completed', 'Failed', 'Cancelled')),
    records_processed INT DEFAULT 0,
    records_failed INT DEFAULT 0,
    error_message NVARCHAR(MAX),
    execution_details NVARCHAR(MAX) -- JSON
);
GO

PRINT 'Database schema created successfully!';
GO
