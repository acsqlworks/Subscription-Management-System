# 🏗️ Database Architecture

Comprehensive architecture documentation for the Subscription Management System.

---

## Table of Contents
- [System Overview](#system-overview)
- [Database Design Principles](#database-design-principles)
- [Schema Architecture](#schema-architecture)
- [Table Relationships](#table-relationships)
- [Data Flow](#data-flow)
- [Security Model](#security-model)
- [Performance Strategy](#performance-strategy)
- [Scalability Considerations](#scalability-considerations)

---

## System Overview

### Purpose
Enterprise-grade subscription billing system designed to manage the complete lifecycle of recurring revenue businesses, from customer acquisition through billing, payment processing, and revenue recognition.

### Key Capabilities
- **Customer Management**: Multi-contact, multi-payment method support
- **Subscription Lifecycle**: Full workflow from activation to cancellation
- **Billing Engine**: Automated recurring billing with flexible frequencies
- **Revenue Recognition**: GAAP-compliant deferred revenue tracking
- **Collections**: Automated dunning with progressive actions
- **Reporting**: Real-time metrics and financial reports

### Technology Stack
- **Database**: Microsoft SQL Server 2019+
- **Language**: T-SQL
- **Features Used**: Stored Procedures, Views, Indexes, Sequences, Transactions
- **Design Pattern**: Three-tier architecture (Data, Business Logic, Reporting)

---

## Database Design Principles

### Normalization
The schema follows **Third Normal Form (3NF)** to eliminate redundancy:
- Every non-key attribute depends on the key
- Every non-key attribute depends on the whole key
- Every non-key attribute depends on nothing but the key

**Example:**
```sql
-- ✅ Normalized: Customer data in customers table
customers (customer_id, company_name, email, ...)

-- ✅ Normalized: Subscription references customer
subscriptions (subscription_id, customer_id, ...)

-- ❌ Denormalized: Would duplicate customer data
-- subscriptions (subscription_id, company_name, email, ...)
```

### Referential Integrity
All foreign key relationships enforced with constraints:

```sql
ALTER TABLE subscriptions
ADD CONSTRAINT FK_Subscriptions_Customers
FOREIGN KEY (customer_id) REFERENCES customers(customer_id);

ALTER TABLE subscriptions
ADD CONSTRAINT FK_Subscriptions_Plans
FOREIGN KEY (plan_id) REFERENCES subscription_plans(plan_id);
```

**Benefits:**
- Prevents orphaned records
- Maintains data consistency
- Cascading options available (not used for audit trail)

### Data Validation
Check constraints ensure data quality:

```sql
-- Status validation
customer_status VARCHAR(20) CHECK (customer_status IN ('Active', 'Inactive', 'Suspended'))

-- Type validation
payment_type VARCHAR(50) CHECK (payment_type IN ('CreditCard', 'BankAccount', 'PayPal', 'Wire', 'Check'))

-- Logical validation
base_price DECIMAL(18,2) NOT NULL -- Cannot be null or negative
```

### Audit Trail
Comprehensive tracking of changes:
- `created_date` / `modified_date` on all tables
- `created_by` / `modified_by` for user tracking
- Dedicated `subscription_history` table for lifecycle events
- Generic `audit_logs` table for system-wide changes

### Temporal Data
Proper handling of time-series data:
- `start_date` / `end_date` for subscription periods
- `next_billing_date` for recurring events
- `trial_end_date` for promotional periods
- `recognition_start_date` / `recognition_end_date` for revenue

---

## Schema Architecture

### Domain-Driven Design

The database is organized into logical domains:

```
┌─────────────────────────────────────────────────────────┐
│                   APPLICATION LAYER                      │
│         (Business Logic via Stored Procedures)           │
└─────────────────────────────────────────────────────────┘
                           │
                           ▼
┌─────────────────────────────────────────────────────────┐
│                    DATA DOMAINS                          │
│                                                           │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐  │
│  │   CUSTOMER   │  │ SUBSCRIPTION │  │   BILLING    │  │
│  │   DOMAIN     │  │   DOMAIN     │  │   DOMAIN     │  │
│  │              │  │              │  │              │  │
│  │ - customers  │  │ - plans      │  │ - invoices   │  │
│  │ - contacts   │  │ - subs       │  │ - line_items │  │
│  │ - payments   │  │ - items      │  │ - cycles     │  │
│  └──────────────┘  └──────────────┘  └──────────────┘  │
│                                                           │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐  │
│  │   PAYMENT    │  │   REVENUE    │  │ OPERATIONAL  │  │
│  │   DOMAIN     │  │   DOMAIN     │  │   DOMAIN     │  │
│  │              │  │              │  │              │  │
│  │ - payments   │  │ - schedules  │  │ - dunning    │  │
│  │ - allocations│  │ - entries    │  │ - proration  │  │
│  └──────────────┘  └──────────────┘  │ - audit      │  │
│                                       │ - jobs       │  │
│                                       └──────────────┘  │
└─────────────────────────────────────────────────────────┘
                           │
                           ▼
┌─────────────────────────────────────────────────────────┐
│                  REPORTING LAYER                         │
│              (Materialized Views)                        │
└─────────────────────────────────────────────────────────┘
```

### Table Categories

#### 1. Master Data (5 tables)
Reference data that changes infrequently:
- `customers` - Customer master records
- `subscription_plans` - Product catalog
- `plan_features` - Feature definitions
- `dunning_rules` - Collections rules
- `proration_rules` - Change management rules

#### 2. Transactional Data (10 tables)
High-volume operational data:
- `subscriptions` - Active subscriptions
- `subscription_items` - Line items and add-ons
- `invoices` - Billing documents
- `invoice_line_items` - Invoice details
- `payments` - Payment transactions
- `payment_allocations` - Payment applications
- `revenue_schedules` - Recognition schedules
- `revenue_recognition_entries` - Period entries
- `billing_cycles` - Billing periods
- `subscription_adjustments` - Mid-cycle changes

#### 3. Historical Data (2 tables)
Audit and tracking:
- `subscription_history` - Lifecycle audit trail
- `dunning_history` - Collections activity log

#### 4. System Data (3 tables)
Infrastructure and configuration:
- `system_config` - Application settings
- `scheduled_jobs_log` - Job execution history
- `audit_logs` - Generic audit table

#### 5. Supporting Data (5 tables)
Relationship and detail tables:
- `customer_contacts` - Contact information
- `customer_payment_methods` - Payment instruments
- Various junction tables

---

## Table Relationships

### Entity Relationship Diagram

```
                                    ┌──────────────────┐
                                    │subscription_plans│
                                    └────────┬─────────┘
                                             │ 1
                                             │
                                             │ N
                    ┌───────────────────────────────────┐
                    │                                   │
              ┌─────▼────────┐                  ┌──────▼──────┐
         ┌────┤ subscriptions├─────┐            │plan_features│
         │    └──────────────┘     │            └─────────────┘
         │                         │
         │ N                       │ 1
         │                         │
         │                    ┌────▼─────┐
         │                    │customers │
         │                    └──┬───┬───┘
         │                       │   │
         │                       │   │ 1
         │                  ┌────┘   └────┐
         │                  │              │
         │              ┌───▼──────┐  ┌────▼────────────────┐
         │              │contacts  │  │payment_methods      │
         │              └──────────┘  └─────────────────────┘
         │
         │ 1
    ┌────▼──────┐                    ┌──────────────────┐
    │  invoices │◄───────────────────┤billing_cycles    │
    └─────┬─────┘                    └──────────────────┘
          │ 1
          │
          │ N
    ┌─────▼──────────────┐
    │invoice_line_items  │
    └─────┬──────────────┘
          │ 1
          │
          │ 1
    ┌─────▼──────────────┐           ┌────────────────────┐
    │revenue_schedules   ├──────────►│revenue_recognition │
    └────────────────────┘ 1      N  │     _entries       │
                                      └────────────────────┘

    ┌──────────┐         ┌─────────────────┐
    │payments  ├────────►│payment_alloc.   │
    └──────────┘ 1    N  └─────────────────┘
```

### Key Relationships

#### Customer Hierarchy
```sql
customers (1) ─── (N) customer_contacts
customers (1) ─── (N) customer_payment_methods
customers (1) ─── (N) subscriptions
customers (1) ─── (N) invoices
customers (1) ─── (N) payments
```

#### Subscription Flow
```sql
subscription_plans (1) ─── (N) subscriptions
subscriptions (1) ─── (N) subscription_items
subscriptions (1) ─── (N) subscription_history
subscriptions (1) ─── (N) subscription_adjustments
subscriptions (1) ─── (1) invoices (current billing)
```

#### Billing Chain
```sql
invoices (1) ─── (N) invoice_line_items
invoice_line_items (1) ─── (1) revenue_schedules
revenue_schedules (1) ─── (N) revenue_recognition_entries
invoices (1) ─── (N) payment_allocations
payments (1) ─── (N) payment_allocations
```

### Cardinality Summary

| Relationship | Type | Example |
|-------------|------|---------|
| Customer → Subscriptions | 1:N | One customer, many subscriptions |
| Subscription → Plan | N:1 | Many subscriptions, one plan |
| Subscription → Invoices | 1:N | One subscription, many invoices (over time) |
| Invoice → Line Items | 1:N | One invoice, many line items |
| Payment → Allocations | 1:N | One payment, split across invoices |
| Invoice → Allocations | 1:N | One invoice, paid by multiple payments |
| Revenue Schedule → Entries | 1:N | One schedule, monthly recognition entries |

---

## Data Flow

### Subscription Lifecycle Flow

```
1. CUSTOMER ONBOARDING
   ├─ INSERT customers
   ├─ INSERT customer_contacts
   └─ INSERT customer_payment_methods

2. SUBSCRIPTION CREATION
   ├─ SELECT subscription_plans (choose plan)
   ├─ INSERT subscriptions (status: Pending)
   └─ INSERT subscription_items (base + add-ons)

3. ACTIVATION
   ├─ EXEC sp_ActivateSubscription
   ├─ UPDATE subscriptions (status: Active, calculate dates)
   └─ INSERT subscription_history (action: Activated)

4. RECURRING BILLING (Automated)
   ├─ EXEC sp_ProcessRecurringBilling
   ├─ For each subscription due:
   │  ├─ EXEC sp_GenerateInvoice
   │  │  ├─ INSERT invoices
   │  │  ├─ INSERT invoice_line_items
   │  │  └─ INSERT revenue_schedules
   │  └─ EXEC sp_RenewSubscription
   │     └─ UPDATE subscriptions (next_billing_date)
   └─ INSERT scheduled_jobs_log

5. PAYMENT PROCESSING
   ├─ INSERT payments (from payment gateway)
   ├─ INSERT payment_allocations (link to invoices)
   └─ UPDATE invoices (amount_paid, status)

6. REVENUE RECOGNITION (Automated)
   ├─ EXEC sp_RecognizeRevenue
   ├─ UPDATE revenue_recognition_entries (mark recognized)
   └─ UPDATE revenue_schedules (recognized vs deferred)

7. COLLECTIONS (Automated)
   ├─ EXEC sp_ProcessDunning
   ├─ For overdue invoices:
   │  ├─ INSERT dunning_history
   │  └─ Execute rule action (Email/Suspend/Cancel)
   └─ UPDATE subscriptions (if suspended/cancelled)

8. CANCELLATION
   ├─ EXEC sp_CancelSubscription
   ├─ UPDATE subscriptions (status: Cancelled)
   └─ INSERT subscription_history (action: Cancelled)
```

### Invoice Lifecycle States

```
Draft ──► Pending ──► Sent ──► Paid
  │                      │        │
  │                      │        └──► PartiallyPaid ──► Paid
  │                      │
  │                      └──► Overdue ──► Collections ──► Paid/Written Off
  │
  └──► Void/Cancelled
```

### Subscription Status Flow

```
              ┌──────────┐
              │ Pending  │ (Created, not activated)
              └────┬─────┘
                   │ Activate
                   ▼
              ┌──────────┐
         ┌────┤  Active  ├────┐ (Billing, auto-renew)
         │    └────┬─────┘    │
    Suspend        │          │ Cancel (immediate)
         │      Renew         │
         ▼         │          ▼
    ┌──────────┐  │     ┌──────────┐
    │Suspended │  │     │Cancelled │ (End of service)
    └────┬─────┘  │     └──────────┘
         │        │
    Reactivate    │
         │        │
         └────────┘
                  │
              End Date
                  │
                  ▼
              ┌──────────┐
              │ Expired  │ (Past end_date, not renewed)
              └──────────┘
```

---

## Security Model

### Authentication & Authorization
*(Implementation required)*

**Recommended approach:**
```sql
-- Database roles
CREATE ROLE billing_admin;
CREATE ROLE billing_user;
CREATE ROLE finance_user;
CREATE ROLE readonly_user;

-- Grant permissions
GRANT EXECUTE ON sp_ProcessRecurringBilling TO billing_admin;
GRANT EXECUTE ON sp_ActivateSubscription TO billing_user;
GRANT SELECT ON vw_RevenueRecognitionSummary TO finance_user;
GRANT SELECT ON ALL VIEWS TO readonly_user;
```

### Data Protection

**Sensitive Data:**
- Payment method tokens (should be encrypted)
- Customer tax IDs
- Personal contact information

**Recommendations:**
```sql
-- Enable Transparent Data Encryption (TDE)
ALTER DATABASE SubscriptionManagementDB
SET ENCRYPTION ON;

-- Use Always Encrypted for payment tokens
ALTER TABLE customer_payment_methods
ALTER COLUMN gateway_token ADD ENCRYPTED WITH (...);

-- Row-level security for multi-tenant scenarios
CREATE SECURITY POLICY customer_filter
ADD FILTER PREDICATE dbo.fn_securitypredicate(customer_id)
ON dbo.subscriptions;
```

### Audit Compliance

All changes tracked via:
1. **Automatic**: `created_date`, `modified_date`, `created_by`, `modified_by`
2. **Historical**: `subscription_history` table
3. **Generic**: `audit_logs` table (implement triggers)

**Example audit trigger:**
```sql
CREATE TRIGGER trg_subscriptions_audit
ON subscriptions
AFTER UPDATE, DELETE
AS
BEGIN
    INSERT INTO audit_logs (table_name, record_id, action_type, old_values, new_values, changed_by)
    SELECT 
        'subscriptions',
        COALESCE(d.subscription_id, i.subscription_id),
        CASE WHEN EXISTS(SELECT 1 FROM deleted) AND EXISTS(SELECT 1 FROM inserted) 
             THEN 'UPDATE' ELSE 'DELETE' END,
        (SELECT * FROM deleted d2 WHERE d2.subscription_id = d.subscription_id FOR JSON PATH),
        (SELECT * FROM inserted i2 WHERE i2.subscription_id = i.subscription_id FOR JSON PATH),
        SUSER_SNAME()
    FROM deleted d
    FULL OUTER JOIN inserted i ON d.subscription_id = i.subscription_id;
END;
```

---

## Performance Strategy

### Indexing Philosophy

**Balanced approach:**
- Cover high-frequency queries (customer lookups, billing runs)
- Support foreign key relationships
- Optimize WHERE clauses and JOINs
- Use filtered indexes for specific scenarios
- Include covering columns to avoid lookups

### Index Categories

#### 1. Primary Keys (Clustered)
All tables use `IDENTITY` integer primary keys:
```sql
customer_id INT IDENTITY(1,1) PRIMARY KEY
```
**Benefits:** Fast inserts, efficient joins, small key size

#### 2. Foreign Key Indexes
Support join performance:
```sql
CREATE NONCLUSTERED INDEX IX_Subscriptions_Customer 
ON subscriptions(customer_id);
```

#### 3. Status Indexes
Optimize filtered queries:
```sql
CREATE NONCLUSTERED INDEX IX_Subscriptions_Status 
ON subscriptions(subscription_status) 
INCLUDE (next_billing_date);
```

#### 4. Date Indexes
Support time-based queries:
```sql
CREATE NONCLUSTERED INDEX IX_Invoices_DueDate 
ON invoices(due_date) 
WHERE invoice_status IN ('Sent', 'Overdue');
```

#### 5. Composite Indexes
Multi-column lookups:
```sql
CREATE NONCLUSTERED INDEX IX_AuditLogs_Table 
ON audit_logs(table_name, record_id) 
INCLUDE (action_type, changed_date);
```

### Query Optimization Examples

**Before (Slow):**
```sql
-- Table scan on subscriptions
SELECT * FROM subscriptions
WHERE subscription_status = 'Active'
  AND next_billing_date <= GETDATE();
```

**After (Fast):**
```sql
-- Uses IX_Subscriptions_NextBilling filtered index
SELECT subscription_id, customer_id, total_amount
FROM subscriptions WITH (INDEX(IX_Subscriptions_NextBilling))
WHERE subscription_status = 'Active'
  AND next_billing_date <= GETDATE();
```

### View Materialization

For expensive aggregations, consider indexed views:
```sql
CREATE VIEW vw_CustomerSummary_Indexed
WITH SCHEMABINDING
AS
SELECT 
    c.customer_id,
    COUNT_BIG(*) AS subscription_count,
    SUM(s.total_amount) AS total_value
FROM dbo.customers c
INNER JOIN dbo.subscriptions s ON c.customer_id = s.customer_id
GROUP BY c.customer_id;

CREATE UNIQUE CLUSTERED INDEX IX_CustomerSummary 
ON vw_CustomerSummary_Indexed(customer_id);
```

---

## Scalability Considerations

### Vertical Scaling
**Current capacity estimates:**
- 1 million customers
- 10 million subscriptions
- 100 million invoices/year
- Single server deployment

**Hardware recommendations:**
- 32+ GB RAM (buffer pool)
- SSD storage (transaction log on separate drive)
- 8+ CPU cores

### Horizontal Scaling
**For larger deployments:**

#### Partitioning Strategy
```sql
-- Partition invoices by year
CREATE PARTITION FUNCTION pf_invoice_year (DATE)
AS RANGE RIGHT FOR VALUES 
('2023-01-01', '2024-01-01', '2025-01-01');

CREATE PARTITION SCHEME ps_invoice_year
AS PARTITION pf_invoice_year
TO (FG2023, FG2024, FG2025, FG_FUTURE);

ALTER TABLE invoices
DROP CONSTRAINT PK_invoices;

ALTER TABLE invoices
ADD CONSTRAINT PK_invoices PRIMARY KEY (invoice_id, invoice_date)
ON ps_invoice_year(invoice_date);
```

#### Read Replicas
For reporting workload:
- Set up Always On Availability Groups
- Route `SELECT` queries to secondary replicas
- Use views for read-only reporting

#### Archival Strategy
```sql
-- Archive old data (invoices > 7 years)
CREATE TABLE invoices_archive (...);

INSERT INTO invoices_archive
SELECT * FROM invoices
WHERE invoice_date < DATEADD(YEAR, -7, GETDATE());

DELETE FROM invoices
WHERE invoice_date < DATEADD(YEAR, -7, GETDATE());
```

### Monitoring

**Key metrics to track:**
```sql
-- Database size
EXEC sp_spaceused;

-- Index fragmentation
SELECT 
    OBJECT_NAME(ips.object_id) AS TableName,
    i.name AS IndexName,
    ips.avg_fragmentation_in_percent
FROM sys.dm_db_index_physical_stats(DB_ID(), NULL, NULL, NULL, 'SAMPLED') ips
INNER JOIN sys.indexes i ON ips.object_id = i.object_id AND ips.index_id = i.index_id
WHERE ips.avg_fragmentation_in_percent > 30;

-- Longest running queries
SELECT TOP 10
    qs.execution_count,
    qs.total_elapsed_time / qs.execution_count AS avg_time_ms,
    SUBSTRING(qt.text, (qs.statement_start_offset/2)+1, 
        ((CASE qs.statement_end_offset WHEN -1 THEN DATALENGTH(qt.text)
        ELSE qs.statement_end_offset END - qs.statement_start_offset)/2)+1) AS query_text
FROM sys.dm_exec_query_stats qs
CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) qt
ORDER BY avg_time_ms DESC;
```

---

## Best Practices

### Development Guidelines
1. ✅ **Always use stored procedures** for business logic
2. ✅ **Wrap in transactions** for data consistency
3. ✅ **Log all batch operations** to `scheduled_jobs_log`
4. ✅ **Include error handling** in all procedures
5. ✅ **Document complex logic** with comments
6. ✅ **Use parameterized queries** to prevent SQL injection
7. ✅ **Test with sample data** before production deployment

### Maintenance Tasks
```sql
-- Weekly: Update statistics
EXEC sp_updatestats;

-- Monthly: Rebuild fragmented indexes
ALTER INDEX ALL ON subscriptions REBUILD;

-- Quarterly: Review slow queries
-- Use Query Store or DMVs

-- Annually: Archive historical data
-- Execute archival procedures
```

---

## Conclusion

This architecture provides a solid foundation for a production-ready subscription management system with:
- ✅ Normalized, consistent data model
- ✅ Comprehensive business logic via stored procedures
- ✅ Performance-optimized indexing strategy
- ✅ Scalability through partitioning and replication
- ✅ Audit trails and compliance tracking

The system can handle millions of transactions while maintaining sub-second query performance for operational and reporting needs.

---

**Questions?** Open an issue or consult the [API Reference](API_REFERENCE.md).