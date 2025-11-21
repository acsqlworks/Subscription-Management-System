# 📋 Best Practices & Usage Guidelines

Comprehensive guide for using the Subscription Management System effectively and securely.

---

## Table of Contents
- [Development Guidelines](#development-guidelines)
- [Data Management](#data-management)
- [Stored Procedure Usage](#stored-procedure-usage)
- [Performance Optimization](#performance-optimization)
- [Security Best Practices](#security-best-practices)
- [Error Handling](#error-handling)
- [Testing Strategies](#testing-strategies)
- [Maintenance Procedures](#maintenance-procedures)
- [Common Pitfalls](#common-pitfalls)

---

## Development Guidelines

### 1. Database Modification Standards

#### Schema Changes

**✅ DO:**
```sql
-- Always use transactions for schema changes
BEGIN TRANSACTION;

ALTER TABLE subscriptions ADD new_column VARCHAR(50) NULL;

-- Verify change
IF EXISTS (SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS 
           WHERE TABLE_NAME = 'subscriptions' AND COLUMN_NAME = 'new_column')
    COMMIT TRANSACTION;
ELSE
    ROLLBACK TRANSACTION;
```

**❌ DON'T:**
```sql
-- Don't make schema changes without transactions
ALTER TABLE subscriptions ADD new_column VARCHAR(50) NOT NULL; -- No default value!

-- Don't drop columns without backing up first
ALTER TABLE subscriptions DROP COLUMN important_data;
```

#### Naming Conventions

**Tables**: Plural, lowercase with underscores
```sql
✅ customers, subscription_plans, invoice_line_items
❌ Customer, SubscriptionPlan, InvoiceLineItem
```

**Columns**: Singular, descriptive, with table prefix for IDs
```sql
✅ customer_id, company_name, created_date
❌ id, name, date
```

**Stored Procedures**: Prefix with `sp_`, verb + noun format
```sql
✅ sp_ActivateSubscription, sp_ProcessRecurringBilling
❌ ActivateSub, Process, Billing_Recurring
```

**Views**: Prefix with `vw_`, descriptive name
```sql
✅ vw_CustomerSummary, vw_MRR
❌ CustomerView, v_MRR
```

### 2. Code Documentation

**Always document complex logic:**
```sql
CREATE PROCEDURE sp_CalculateProration
    @subscription_id INT,
    @change_date DATE,
    @new_plan_id INT,
    @proration_amount DECIMAL(18,2) OUTPUT
AS
BEGIN
    /*
    Purpose: Calculate proration for mid-cycle subscription changes
    
    Business Logic:
    - Credit customer for unused time on current plan
    - Charge for remaining time on new plan
    - Net amount is the proration charge/credit
    
    Formula: 
    Proration = (New Price - Old Price) × (Days Remaining / Total Days)
    
    Author: Your Name
    Date: 2024-11-20
    Modified: 2024-11-20 - Initial version
    */
    
    -- Implementation code...
END;
```

### 3. Version Control

**Track all changes:**
```sql
-- Add version tracking to procedures
/*
Version History:
v1.0 - 2024-11-20 - Initial release
v1.1 - 2024-11-25 - Added error handling for edge cases
v1.2 - 2024-12-01 - Performance optimization
*/
```

---

## Data Management

### 1. Customer Data Entry

**✅ Best Practice:**
```sql
-- Validate data before insert
BEGIN TRANSACTION;

DECLARE @email VARCHAR(255) = 'customer@example.com';
DECLARE @customer_id INT;

-- Check for duplicates
IF EXISTS (SELECT 1 FROM customers WHERE email = @email)
BEGIN
    RAISERROR('Customer with this email already exists', 16, 1);
    ROLLBACK TRANSACTION;
    RETURN;
END

-- Insert with validation
INSERT INTO customers (
    customer_code, company_name, email, phone, 
    customer_status, created_by
)
VALUES (
    'CUST' + FORMAT(NEXT VALUE FOR seq_customer_code, '00000'),
    'Company Name',
    @email,
    '555-1234',
    'Active',
    SUSER_SNAME()
);

SET @customer_id = SCOPE_IDENTITY();
COMMIT TRANSACTION;

SELECT @customer_id AS NewCustomerID;
```

**❌ Bad Practice:**
```sql
-- No validation, no transaction
INSERT INTO customers (company_name, email)
VALUES ('Company', 'invalid-email'); -- Missing required fields
```

### 2. Subscription Creation Workflow

**Recommended Process:**
```sql
-- Step 1: Create customer
DECLARE @customer_id INT = 1;

-- Step 2: Select plan
DECLARE @plan_id INT;
SELECT @plan_id = plan_id 
FROM subscription_plans 
WHERE plan_code = 'PRO-M' AND is_active = 1;

-- Step 3: Create subscription
DECLARE @subscription_code VARCHAR(50) = 'SUB-' + FORMAT(GETDATE(), 'yyyyMMdd') + '-' + CAST(NEWID() AS VARCHAR(10));

BEGIN TRANSACTION;

INSERT INTO subscriptions (
    subscription_code, customer_id, plan_id,
    subscription_status, start_date, billing_frequency,
    billing_period_months, quantity, unit_price, total_amount,
    created_by
)
SELECT 
    @subscription_code,
    @customer_id,
    plan_id,
    'Pending',
    CAST(GETDATE() AS DATE),
    billing_frequency,
    billing_period_months,
    1, -- quantity
    base_price,
    base_price,
    SUSER_SNAME()
FROM subscription_plans
WHERE plan_id = @plan_id;

DECLARE @subscription_id INT = SCOPE_IDENTITY();

-- Step 4: Add base subscription item
INSERT INTO subscription_items (
    subscription_id, item_type, item_name, 
    quantity, unit_price, total_price
)
SELECT 
    @subscription_id,
    'Base',
    plan_name,
    1,
    base_price,
    base_price
FROM subscription_plans
WHERE plan_id = @plan_id;

COMMIT TRANSACTION;

-- Step 5: Activate subscription
EXEC sp_ActivateSubscription 
    @subscription_id = @subscription_id,
    @performed_by = 'API';

SELECT @subscription_id AS NewSubscriptionID;
```

### 3. Data Integrity Rules

**Always maintain referential integrity:**

```sql
-- ✅ Check dependencies before deletion
CREATE PROCEDURE sp_DeleteCustomer
    @customer_id INT,
    @force BIT = 0
AS
BEGIN
    -- Check for active subscriptions
    IF EXISTS (SELECT 1 FROM subscriptions 
               WHERE customer_id = @customer_id 
               AND subscription_status = 'Active')
    BEGIN
        IF @force = 0
        BEGIN
            RAISERROR('Cannot delete customer with active subscriptions', 16, 1);
            RETURN;
        END
        ELSE
        BEGIN
            -- Cancel all subscriptions first
            UPDATE subscriptions
            SET subscription_status = 'Cancelled',
                cancellation_date = GETDATE(),
                cancelled_by = SUSER_SNAME()
            WHERE customer_id = @customer_id
              AND subscription_status = 'Active';
        END
    END
    
    -- Safe to delete
    DELETE FROM customer_contacts WHERE customer_id = @customer_id;
    DELETE FROM customer_payment_methods WHERE customer_id = @customer_id;
    DELETE FROM customers WHERE customer_id = @customer_id;
END;
```

---

## Stored Procedure Usage

### 1. Transaction Management

**✅ Always wrap modifications in transactions:**
```sql
CREATE PROCEDURE sp_UpdateSubscription
    @subscription_id INT,
    @new_plan_id INT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Update subscription
        UPDATE subscriptions
        SET plan_id = @new_plan_id,
            modified_date = GETDATE(),
            modified_by = SUSER_SNAME()
        WHERE subscription_id = @subscription_id;
        
        -- Log change
        INSERT INTO subscription_history (subscription_id, action_type, action_date)
        VALUES (@subscription_id, 'Modified', GETDATE());
        
        COMMIT TRANSACTION;
        SELECT 'SUCCESS' AS Result;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        
        DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@ErrorMessage, 16, 1);
    END CATCH
END;
```

### 2. Parameter Validation

**✅ Validate all inputs:**
```sql
CREATE PROCEDURE sp_CreateInvoice
    @subscription_id INT,
    @invoice_date DATE = NULL
AS
BEGIN
    -- Validate subscription exists
    IF NOT EXISTS (SELECT 1 FROM subscriptions WHERE subscription_id = @subscription_id)
    BEGIN
        RAISERROR('Subscription ID %d does not exist', 16, 1, @subscription_id);
        RETURN;
    END
    
    -- Validate subscription status
    IF NOT EXISTS (SELECT 1 FROM subscriptions 
                   WHERE subscription_id = @subscription_id 
                   AND subscription_status = 'Active')
    BEGIN
        RAISERROR('Subscription must be Active to generate invoice', 16, 1);
        RETURN;
    END
    
    -- Set default date
    IF @invoice_date IS NULL
        SET @invoice_date = CAST(GETDATE() AS DATE);
    
    -- Validate date is not in future
    IF @invoice_date > CAST(GETDATE() AS DATE)
    BEGIN
        RAISERROR('Invoice date cannot be in the future', 16, 1);
        RETURN;
    END
    
    -- Proceed with invoice creation...
END;
```

### 3. Output Parameters

**✅ Use OUTPUT parameters for return values:**
```sql
-- Calling procedure with OUTPUT
DECLARE @invoice_id INT;
DECLARE @invoice_number VARCHAR(50);

EXEC sp_GenerateInvoice 
    @subscription_id = 1,
    @invoice_id = @invoice_id OUTPUT;

-- Use returned value
IF @invoice_id IS NOT NULL
BEGIN
    SELECT @invoice_number = invoice_number
    FROM invoices
    WHERE invoice_id = @invoice_id;
    
    PRINT 'Invoice created: ' + @invoice_number;
END
```

### 4. Idempotency

**Design procedures to be safely re-run:**
```sql
CREATE PROCEDURE sp_ActivateSubscription
    @subscription_id INT,
    @activation_date DATE = NULL,
    @performed_by VARCHAR(100) = 'SYSTEM'
AS
BEGIN
    -- Check if already activated
    IF EXISTS (SELECT 1 FROM subscriptions 
               WHERE subscription_id = @subscription_id 
               AND subscription_status = 'Active')
    BEGIN
        -- Already active, return success (idempotent)
        SELECT 'SUCCESS' AS Result, 'Subscription already active' AS Message;
        RETURN;
    END
    
    -- Proceed with activation...
END;
```

---

## Performance Optimization

### 1. Query Writing Best Practices

**✅ Use proper indexing:**
```sql
-- Good: Uses index on subscription_status
SELECT subscription_id, customer_id, total_amount
FROM subscriptions
WHERE subscription_status = 'Active'
  AND next_billing_date <= GETDATE();

-- Bad: Function on indexed column prevents index usage
SELECT subscription_id, customer_id, total_amount
FROM subscriptions
WHERE UPPER(subscription_status) = 'ACTIVE'; -- Don't do this!
```

**✅ Use EXISTS instead of COUNT(*):**
```sql
-- Good: Stops after finding first match
IF EXISTS (SELECT 1 FROM subscriptions WHERE customer_id = @customer_id)
BEGIN
    -- Customer has subscriptions
END

-- Bad: Counts all rows unnecessarily
IF (SELECT COUNT(*) FROM subscriptions WHERE customer_id = @customer_id) > 0
BEGIN
    -- Customer has subscriptions
END
```

**✅ Use appropriate JOIN types:**
```sql
-- Good: INNER JOIN (only returns matches)
SELECT c.company_name, s.subscription_code
FROM customers c
INNER JOIN subscriptions s ON c.customer_id = s.customer_id
WHERE s.subscription_status = 'Active';

-- Use LEFT JOIN only when you need all left table rows
SELECT c.company_name, COUNT(s.subscription_id) AS sub_count
FROM customers c
LEFT JOIN subscriptions s ON c.customer_id = s.customer_id
GROUP BY c.customer_id, c.company_name;
```

### 2. Avoid N+1 Queries

**❌ Bad: Multiple queries in loop**
```sql
DECLARE @customer_id INT;
DECLARE customer_cursor CURSOR FOR
SELECT customer_id FROM customers;

OPEN customer_cursor;
FETCH NEXT FROM customer_cursor INTO @customer_id;

WHILE @@FETCH_STATUS = 0
BEGIN
    -- N+1 problem: separate query for each customer
    SELECT COUNT(*) FROM subscriptions WHERE customer_id = @customer_id;
    FETCH NEXT FROM customer_cursor INTO @customer_id;
END

CLOSE customer_cursor;
DEALLOCATE customer_cursor;
```

**✅ Good: Single query with aggregation**
```sql
SELECT 
    c.customer_id,
    c.company_name,
    COUNT(s.subscription_id) AS subscription_count
FROM customers c
LEFT JOIN subscriptions s ON c.customer_id = s.customer_id
GROUP BY c.customer_id, c.company_name;
```

### 3. Use SET NOCOUNT ON

**✅ Reduce network traffic:**
```sql
CREATE PROCEDURE sp_ProcessBilling
AS
BEGIN
    SET NOCOUNT ON; -- Prevents row count messages
    
    -- Your procedure logic...
    
    -- Return only necessary result sets
    SELECT 'SUCCESS' AS Result, @@ROWCOUNT AS RecordsProcessed;
END;
```

### 4. Parameterize Dynamic SQL

**✅ Prevent SQL injection and aid plan reuse:**
```sql
CREATE PROCEDURE sp_SearchCustomers
    @search_term VARCHAR(100)
AS
BEGIN
    -- Good: Parameterized
    DECLARE @SQL NVARCHAR(MAX);
    SET @SQL = N'
        SELECT customer_id, company_name, email
        FROM customers
        WHERE company_name LIKE @term OR email LIKE @term';
    
    EXEC sp_executesql @SQL, 
        N'@term VARCHAR(102)', 
        @term = '%' + @search_term + '%';
END;

-- Bad: Concatenated (SQL injection risk!)
-- SET @SQL = 'SELECT * FROM customers WHERE company_name LIKE ''%' + @search_term + '%''';
```

---

## Security Best Practices

### 1. Principle of Least Privilege

**Grant minimum necessary permissions:**
```sql
-- Create specific roles
CREATE ROLE invoice_viewer;

-- Grant only SELECT on relevant tables
GRANT SELECT ON invoices TO invoice_viewer;
GRANT SELECT ON invoice_line_items TO invoice_viewer;
GRANT SELECT ON customers TO invoice_viewer;

-- Grant execute on specific views only
GRANT SELECT ON vw_InvoiceAging TO invoice_viewer;

-- Don't grant broad permissions
-- ❌ GRANT SELECT ON SCHEMA::dbo TO invoice_viewer;
```

### 2. Protect Sensitive Data

**Encrypt sensitive columns:**
```sql
-- Payment tokens should be encrypted
ALTER TABLE customer_payment_methods
ADD gateway_token_encrypted VARBINARY(256);

-- Application layer should handle encryption/decryption
-- Never store plain text credit card numbers or CVVs
```

**Mask data in non-production:**
```sql
-- Create view for non-production environments
CREATE VIEW vw_customers_masked AS
SELECT 
    customer_id,
    customer_code,
    company_name,
    LEFT(email, 3) + '***@' + RIGHT(email, CHARINDEX('@', REVERSE(email))) AS email_masked,
    '***-***-' + RIGHT(phone, 4) AS phone_masked,
    customer_status
FROM customers;
```

### 3. SQL Injection Prevention

**✅ Always use parameterized queries:**
```sql
-- Good
CREATE PROCEDURE sp_GetCustomerByEmail
    @email VARCHAR(255)
AS
BEGIN
    SELECT customer_id, company_name, email
    FROM customers
    WHERE email = @email; -- Parameterized
END;

-- Bad (vulnerable to SQL injection)
CREATE PROCEDURE sp_GetCustomerByEmail_BAD
    @email VARCHAR(255)
AS
BEGIN
    DECLARE @SQL VARCHAR(MAX);
    SET @SQL = 'SELECT * FROM customers WHERE email = ''' + @email + '''';
    EXEC(@SQL); -- Don't do this!
END;
```

### 4. Audit Logging

**Track all sensitive operations:**
```sql
CREATE PROCEDURE sp_CancelSubscription
    @subscription_id INT,
    @reason NVARCHAR(500)
AS
BEGIN
    BEGIN TRANSACTION;
    
    -- Perform cancellation
    UPDATE subscriptions
    SET subscription_status = 'Cancelled',
        cancellation_date = GETDATE(),
        cancelled_by = SUSER_SNAME()
    WHERE subscription_id = @subscription_id;
    
    -- Log to audit trail
    INSERT INTO audit_logs (
        table_name, record_id, action_type, 
        changed_by, changed_date, ip_address
    )
    VALUES (
        'subscriptions',
        @subscription_id,
        'CANCEL',
        SUSER_SNAME(),
        GETDATE(),
        CONVERT(VARCHAR(50), CONNECTIONPROPERTY('client_net_address'))
    );
    
    COMMIT TRANSACTION;
END;
```

---

## Error Handling

### 1. Structured Error Handling

**✅ Use TRY-CATCH blocks:**
```sql
CREATE PROCEDURE sp_ProcessPayment
    @payment_id INT
AS
BEGIN
    SET NOCOUNT ON;
    
    BEGIN TRY
        BEGIN TRANSACTION;
        
        -- Business logic here
        
        COMMIT TRANSACTION;
        
        SELECT 'SUCCESS' AS Result, 'Payment processed' AS Message;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        
        -- Log error
        INSERT INTO error_log (
            error_message,
            error_procedure,
            error_line,
            error_date
        )
        VALUES (
            ERROR_MESSAGE(),
            ERROR_PROCEDURE(),
            ERROR_LINE(),
            GETDATE()
        );
        
        -- Re-throw with context
        DECLARE @ErrorMessage NVARCHAR(4000);
        SET @ErrorMessage = 'Payment processing failed: ' + ERROR_MESSAGE();
        RAISERROR(@ErrorMessage, 16, 1);
    END CATCH
END;
```

### 2. Meaningful Error Messages

**✅ Provide context:**
```sql
-- Good: Specific error message
IF @quantity < 1
BEGIN
    RAISERROR('Quantity must be at least 1. Provided value: %d', 16, 1, @quantity);
    RETURN;
END

-- Bad: Generic error
IF @quantity < 1
BEGIN
    RAISERROR('Invalid quantity', 16, 1);
    RETURN;
END
```

### 3. Error Codes

**Use consistent error severity levels:**
```
Severity 0-10:  Informational
Severity 11-16: User errors (can be handled by application)
Severity 17-19: Resource/system errors
Severity 20-25: Fatal errors
```

```sql
-- User error (fixable by user)
RAISERROR('Invalid email format', 16, 1);

-- System error (requires intervention)
RAISERROR('Database connection lost', 17, 1);
```

---

## Testing Strategies

### 1. Unit Testing Stored Procedures

**Create test procedures:**
```sql
CREATE PROCEDURE test_sp_ActivateSubscription
AS
BEGIN
    -- Setup: Create test subscription
    DECLARE @test_subscription_id INT;
    INSERT INTO subscriptions (subscription_code, customer_id, plan_id, subscription_status, start_date, unit_price, total_amount)
    VALUES ('TEST-001', 1, 1, 'Pending', GETDATE(), 100, 100);
    SET @test_subscription_id = SCOPE_IDENTITY();
    
    -- Execute: Activate subscription
    EXEC sp_ActivateSubscription @subscription_id = @test_subscription_id;
    
    -- Assert: Check status changed
    DECLARE @status VARCHAR(20);
    SELECT @status = subscription_status FROM subscriptions WHERE subscription_id = @test_subscription_id;
    
    IF @status = 'Active'
        PRINT 'TEST PASSED: Subscription activated';
    ELSE
        PRINT 'TEST FAILED: Expected Active, got ' + @status;
    
    -- Cleanup: Delete test data
    DELETE FROM subscription_history WHERE subscription_id = @test_subscription_id;
    DELETE FROM subscriptions WHERE subscription_id = @test_subscription_id;
END;
```

### 2. Data Validation Testing

**Test edge cases:**
```sql
-- Test null handling
EXEC sp_ActivateSubscription @subscription_id = NULL; -- Should fail gracefully

-- Test invalid IDs
EXEC sp_ActivateSubscription @subscription_id = 99999; -- Should return error

-- Test duplicate operations
EXEC sp_ActivateSubscription @subscription_id = 1;
EXEC sp_ActivateSubscription @subscription_id = 1; -- Should be idempotent

-- Test boundary conditions
EXEC sp_CalculateProration @subscription_id = 1, @change_date = '1900-01-01'; -- Very old date
```

### 3. Performance Testing

**Measure query performance:**
```sql
-- Enable statistics
SET STATISTICS TIME ON;
SET STATISTICS IO ON;

-- Execute query
SELECT * FROM vw_CustomerSummary;

-- Review results
-- Check execution time and logical reads

SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;
```

---

## Maintenance Procedures

### 1. Regular Maintenance Schedule

| Task | Frequency | Command |
|------|-----------|---------|
| Update Statistics | Weekly | `EXEC sp_updatestats;` |
| Index Rebuild | Monthly | `ALTER INDEX ALL ON table_name REBUILD;` |
| Check DB Integrity | Weekly | `DBCC CHECKDB;` |
| Backup Verification | Daily | `RESTORE VERIFYONLY FROM DISK = '...';` |
| Clear Old Logs | Monthly | `DELETE FROM audit_logs WHERE changed_date < DATEADD(MONTH, -12, GETDATE());` |

### 2. Index Maintenance

**Check fragmentation:**
```sql
SELECT 
    OBJECT_NAME(ips.object_id) AS TableName,
    i.name AS IndexName,
    ips.avg_fragmentation_in_percent,
    ips.page_count,
    CASE 
        WHEN ips.avg_fragmentation_in_percent > 30 THEN 'REBUILD'
        WHEN ips.avg_fragmentation_in_percent > 10 THEN 'REORGANIZE'
        ELSE 'OK'
    END AS Recommendation
FROM sys.dm_db_index_physical_stats(DB_ID(), NULL, NULL, NULL, 'SAMPLED') ips
INNER JOIN sys.indexes i ON ips.object_id = i.object_id AND ips.index_id = i.index_id
WHERE ips.page_count > 1000 -- Only check indexes with sufficient pages
ORDER BY ips.avg_fragmentation_in_percent DESC;
```

**Execute maintenance:**
```sql
-- Reorganize (< 30% fragmentation)
ALTER INDEX IX_IndexName ON table_name REORGANIZE;

-- Rebuild (> 30% fragmentation)
ALTER INDEX IX_IndexName ON table_name REBUILD WITH (ONLINE = ON);
```

### 3. Data Archival

**Archive old data:**
```sql
CREATE PROCEDURE sp_ArchiveOldInvoices
    @archive_before_date DATE
AS
BEGIN
    BEGIN TRANSACTION;
    
    -- Copy to archive table
    INSERT INTO invoices_archive
    SELECT * FROM invoices
    WHERE invoice_date < @archive_before_date
      AND invoice_status = 'Paid';
    
    -- Copy related line items
    INSERT INTO invoice_line_items_archive
    SELECT ili.* 
    FROM invoice_line_items ili
    INNER JOIN invoices i ON ili.invoice_id = i.invoice_id
    WHERE i.invoice_date < @archive_before_date
      AND i.invoice_status = 'Paid';
    
    -- Delete from main tables
    DELETE ili
    FROM invoice_line_items ili
    INNER JOIN invoices i ON ili.invoice_id = i.invoice_id
    WHERE i.invoice_date < @archive_before_date
      AND i.invoice_status = 'Paid';
    
    DELETE FROM invoices
    WHERE invoice_date < @archive_before_date
      AND invoice_status = 'Paid';
    
    COMMIT TRANSACTION;
    
    SELECT @@ROWCOUNT AS ArchivedInvoices;
END;
```

---

## Common Pitfalls

### 1. Date/Time Handling

**❌ Common Mistake:**
```sql
-- Includes time component (may miss records)
SELECT * FROM invoices WHERE invoice_date = GETDATE();
```

**✅ Correct Approach:**
```sql
-- Use CAST to remove time
SELECT * FROM invoices WHERE invoice_date = CAST(GETDATE() AS DATE);

-- Or use range
SELECT * FROM invoices 
WHERE invoice_date >= CAST(GETDATE() AS DATE)
  AND invoice_date < DATEADD(DAY, 1, CAST(GETDATE() AS DATE));
```

### 2. NULL Handling

**❌ Common Mistake:**
```sql
-- NULL comparison doesn't work as expected
SELECT * FROM customers WHERE phone = NULL; -- Returns 0 rows!
```

**✅ Correct Approach:**
```sql
SELECT * FROM customers WHERE phone IS NULL;

-- Use ISNULL/COALESCE for defaults
SELECT 
    customer_id,
    ISNULL(phone, 'No phone provided') AS phone
FROM customers;
```

### 3. Transaction Scope

**❌ Common Mistake:**
```sql
BEGIN TRANSACTION;
-- Long-running operation
WAITFOR DELAY '00:10:00'; -- Holds locks for 10 minutes!
COMMIT TRANSACTION;
```

**✅ Correct Approach:**
```sql
-- Keep transactions short
BEGIN TRANSACTION;
    UPDATE subscriptions SET subscription_status = 'Active' WHERE subscription_id = 1;
COMMIT TRANSACTION;

-- Batch large operations
WHILE 1 = 1
BEGIN
    BEGIN TRANSACTION;
        UPDATE TOP (1000) subscriptions 
        SET processed = 1 
        WHERE processed = 0;
    COMMIT TRANSACTION;
    
    IF @@ROWCOUNT = 0 BREAK;
END;
```

### 4. String Concatenation with NULL

**❌ Common Mistake:**
```sql
-- NULL + anything = NULL
SELECT 'Customer: ' + company_name + ' (' + phone + ')'
FROM customers;
-- If phone is NULL, entire result is NULL!
```

**✅ Correct Approach:**
```sql
SELECT 'Customer: ' + company_name + ' (' + ISNULL(phone, 'N/A') + ')'
FROM customers;

-- Or use CONCAT (handles NULLs automatically)
SELECT CONCAT('Customer: ', company_name, ' (', phone, ')')
FROM customers;
```

### 5. Cursor Overuse

**❌ Common Mistake:**
```sql
-- Using cursor when set-based operation would work
DECLARE @sub_id INT;
DECLARE sub_cursor CURSOR FOR SELECT subscription_id FROM subscriptions;
OPEN sub_cursor;
FETCH NEXT FROM sub_cursor INTO @sub_id;
WHILE @@FETCH_STATUS = 0
BEGIN
    UPDATE subscriptions SET processed = 1 WHERE subscription_id = @sub_id;
    FETCH NEXT FROM sub_cursor INTO @sub_id;
END;
CLOSE sub_cursor;
DEALLOCATE sub_cursor;
```

**✅ Correct Approach:**
```sql
-- Use set-based operation
UPDATE subscriptions SET processed = 1;
```

---

## Performance Benchmarks

### Expected Performance Metrics

| Operation | Records | Expected Time | Notes |
|-----------|---------|---------------|-------|
| Customer Lookup | 1 | < 10ms | Uses IX_Customers_Email |
| Subscription Activation | 1 | < 50ms | Includes history logging |
| Invoice Generation | 1 | < 100ms | With line items |
| Recurring Billing Batch | 10,000 | < 120s | 2 minutes for 10K subs |
| Revenue Recognition | 50,000 | < 180s | 3 minutes for 50K entries |
| Customer Summary View | 1,000 | < 500ms | Aggregated metrics |

**If performance degrades:**
1. Check index fragmentation
2. Update statistics
3. Review execution plans
4. Consider adding/modifying indexes

---

## Conclusion

Following these best practices will ensure:
- ✅ **Data Integrity**: Transactions and validation prevent corruption
- ✅ **Performance**: Optimized queries and indexing maintain speed
- ✅ **Security**: Proper permissions and encryption protect sensitive data
- ✅ **Maintainability**: Clear code and documentation ease future changes
- ✅ **Reliability**: Error handling and testing catch issues early

**Remember**: 
- Test in development first
- Use transactions for modifications
- Validate all inputs
- Log important operations
- Monitor performance regularly

---

**Questions or suggestions?** Open an issue on GitHub!

**Document Version**: 1.0  
**Last Updated**: 2024-11-20