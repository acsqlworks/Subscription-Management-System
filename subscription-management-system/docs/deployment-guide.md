# 🚀 Deployment Guide

Complete guide for deploying the Subscription Management System to development, staging, and production environments.

---

## Table of Contents
- [Prerequisites](#prerequisites)
- [Environment Setup](#environment-setup)
- [Database Deployment](#database-deployment)
- [Post-Deployment Configuration](#post-deployment-configuration)
- [SQL Agent Jobs Setup](#sql-agent-jobs-setup)
- [Security Configuration](#security-configuration)
- [Backup Strategy](#backup-strategy)
- [Monitoring Setup](#monitoring-setup)
- [Rollback Procedures](#rollback-procedures)
- [Troubleshooting](#troubleshooting)

---

## Prerequisites

### Software Requirements

| Component | Minimum Version | Recommended Version |
|-----------|----------------|---------------------|
| SQL Server | 2019 | 2022 |
| SQL Server Management Studio | 18.0 | 19.0+ |
| .NET Framework | 4.7.2 | 4.8+ |
| Windows Server | 2019 | 2022 |

### Hardware Requirements

#### Development Environment
- **CPU**: 4 cores
- **RAM**: 8 GB
- **Storage**: 50 GB SSD
- **Expected Load**: < 1,000 subscriptions

#### Production Environment
- **CPU**: 8+ cores
- **RAM**: 32+ GB
- **Storage**: 500 GB SSD (separate drives for data/logs)
- **Expected Load**: 10,000+ subscriptions

### Access Requirements
- SQL Server `sysadmin` role (for initial setup)
- `db_owner` role (minimum for deployment)
- Windows Administrator (for SQL Agent configuration)
- Network access to SQL Server (port 1433)

### Pre-Deployment Checklist
```
☐ SQL Server instance configured and accessible
☐ Sufficient disk space available (data + logs)
☐ Backup location configured
☐ Service account created for SQL Agent jobs
☐ Firewall rules configured
☐ SSL/TLS certificates installed (for production)
☐ Monitoring tools configured
☐ Change control approval obtained (production only)
```

---

## Environment Setup

### 1. Create Service Account

**For SQL Agent Jobs:**
```powershell
# Windows PowerShell (Run as Administrator)
New-LocalUser -Name "SQLServiceAccount" `
              -Password (ConvertTo-SecureString "SecureP@ssw0rd!" -AsPlainText -Force) `
              -FullName "SQL Service Account" `
              -Description "Service account for Subscription Management jobs"

# Add to SQL Server
```

```sql
-- SQL Server
CREATE LOGIN [DOMAIN\SQLServiceAccount] FROM WINDOWS;
USE SubscriptionManagementDB;
CREATE USER [DOMAIN\SQLServiceAccount] FOR LOGIN [DOMAIN\SQLServiceAccount];
EXEC sp_addrolemember 'db_datareader', 'DOMAIN\SQLServiceAccount';
EXEC sp_addrolemember 'db_datawriter', 'DOMAIN\SQLServiceAccount';
```

### 2. Configure SQL Server

```sql
-- Enable advanced options
EXEC sp_configure 'show advanced options', 1;
RECONFIGURE;

-- Set max server memory (leave 4GB for OS)
EXEC sp_configure 'max server memory (MB)', 28672; -- 28GB for 32GB server
RECONFIGURE;

-- Enable SQL Agent
-- (Check SQL Server Configuration Manager)

-- Set recovery model (FULL for production)
ALTER DATABASE SubscriptionManagementDB SET RECOVERY FULL;
```

### 3. Configure Disk Layout

**Recommended disk structure:**
```
C:\                          (OS - 100GB)
D:\                          (SQL Data - 500GB SSD)
  └─ Data\
     └─ SubscriptionManagementDB.mdf
E:\                          (SQL Logs - 200GB SSD)
  └─ Logs\
     └─ SubscriptionManagementDB_log.ldf
F:\                          (Backups - 1TB)
  └─ Backups\
     └─ SubscriptionManagementDB\
```

---

## Database Deployment

### Step 1: Deploy Database Schema

**Option A: Using SSMS**
```sql
-- 1. Open SQL Server Management Studio
-- 2. Connect to target server
-- 3. Open "SUBSCRIPTION MANAGEMENT SYSTEM DATABASE.sql"
-- 4. Verify connection to correct server (CHECK TWICE!)
-- 5. Execute script (F5)

-- Verify deployment
USE SubscriptionManagementDB;
SELECT COUNT(*) AS TableCount 
FROM INFORMATION_SCHEMA.TABLES 
WHERE TABLE_TYPE = 'BASE TABLE';
-- Expected: 25 tables
```

**Option B: Using SQLCMD**
```bash
# Command Line Deployment
sqlcmd -S ServerName -d master -i "SUBSCRIPTION MANAGEMENT SYSTEM DATABASE.sql" -o deployment_log.txt

# Check for errors
type deployment_log.txt | findstr /I "error"
```

**Option C: Using PowerShell**
```powershell
# PowerShell Deployment Script
$ServerInstance = "PROD-SQL-01"
$ScriptPath = ".\SUBSCRIPTION MANAGEMENT SYSTEM DATABASE.sql"
$LogPath = ".\deployment_log.txt"

Invoke-Sqlcmd -ServerInstance $ServerInstance `
              -InputFile $ScriptPath `
              -Verbose `
              -ErrorAction Stop `
              | Out-File $LogPath

Write-Host "Deployment completed. Check log: $LogPath"
```

### Step 2: Deploy Stored Procedures

```sql
-- Execute in order
:r "SUBSCRIPTION LIFECYCLE PROCEDURES.sql"

-- Verify
SELECT 
    ROUTINE_NAME,
    CREATED,
    LAST_ALTERED
FROM INFORMATION_SCHEMA.ROUTINES
WHERE ROUTINE_TYPE = 'PROCEDURE'
ORDER BY ROUTINE_NAME;
-- Expected: 7 procedures
```

### Step 3: Deploy Indexes

```sql
:r "INDEXES.sql"

-- Verify indexes
SELECT 
    OBJECT_NAME(object_id) AS TableName,
    name AS IndexName,
    type_desc
FROM sys.indexes
WHERE OBJECT_NAME(object_id) NOT LIKE 'sys%'
  AND name IS NOT NULL
ORDER BY OBJECT_NAME(object_id), name;
-- Expected: 15+ indexes
```

### Step 4: Deploy Views

```sql
:r "REPORTING VIEWS.sql"

-- Verify views
SELECT 
    TABLE_NAME,
    TABLE_SCHEMA
FROM INFORMATION_SCHEMA.VIEWS
ORDER BY TABLE_NAME;
-- Expected: 7 views

-- Test views
SELECT TOP 1 * FROM vw_CustomerSummary;
SELECT TOP 1 * FROM vw_MRR;
```

### Step 5: Load Sample Data (Optional - Dev/Test Only)

```sql
-- ⚠️ WARNING: Only for non-production environments!
:r "SAMPLE DATA.sql"

-- Verify data
SELECT 'customers' AS TableName, COUNT(*) AS RecordCount FROM customers
UNION ALL
SELECT 'subscription_plans', COUNT(*) FROM subscription_plans
UNION ALL
SELECT 'subscriptions', COUNT(*) FROM subscriptions;
```

---

## Post-Deployment Configuration

### 1. System Configuration

```sql
USE SubscriptionManagementDB;

-- Update system configuration
UPDATE system_config SET config_value = 'USD' WHERE config_key = 'DefaultCurrency';
UPDATE system_config SET config_value = '30' WHERE config_key = 'DefaultPaymentTerms';
UPDATE system_config SET config_value = '0.08' WHERE config_key = 'TaxRate';
UPDATE system_config SET config_value = 'Your Company Name' WHERE config_key = 'CompanyName';
UPDATE system_config SET config_value = 'support@yourcompany.com' WHERE config_key = 'SupportEmail';

-- Verify configuration
SELECT * FROM system_config ORDER BY config_key;
```

### 2. Dunning Rules Configuration

```sql
-- Review and adjust dunning rules
SELECT * FROM dunning_rules ORDER BY days_overdue;

-- Modify if needed
UPDATE dunning_rules 
SET days_overdue = 10 
WHERE rule_name = 'First Reminder';

-- Add custom rule
INSERT INTO dunning_rules (rule_name, days_overdue, action_type, is_active)
VALUES ('Executive Escalation', 45, 'Email', 1);
```

### 3. Subscription Plans Setup

```sql
-- Add your company's subscription plans
INSERT INTO subscription_plans (
    plan_code, plan_name, plan_description, 
    billing_frequency, billing_period_months, 
    base_price, setup_fee, trial_period_days
)
VALUES 
    ('STARTER-M', 'Starter Monthly', 'Entry-level plan', 'Monthly', 1, 19.99, 0, 7),
    ('BUSINESS-M', 'Business Monthly', 'Small business plan', 'Monthly', 1, 49.99, 0, 14),
    ('ENTERPRISE-M', 'Enterprise Monthly', 'Enterprise solution', 'Monthly', 1, 299.99, 199.99, 0);

-- Verify plans
SELECT * FROM subscription_plans WHERE is_active = 1;
```

### 4. Proration Rules

```sql
-- Verify proration rules
SELECT * FROM proration_rules;

-- Set default proration rule
UPDATE proration_rules 
SET is_default = 1 
WHERE rule_name = 'Daily Proration';

UPDATE proration_rules 
SET is_default = 0 
WHERE rule_name != 'Daily Proration';
```

---

## SQL Agent Jobs Setup

### Job 1: Recurring Billing Process

```sql
USE msdb;
GO

-- Create job
EXEC sp_add_job 
    @job_name = N'RecurringBilling_Daily',
    @enabled = 1,
    @description = N'Process recurring billing for active subscriptions',
    @owner_login_name = N'sa';

-- Add job step
EXEC sp_add_jobstep
    @job_name = N'RecurringBilling_Daily',
    @step_name = N'Execute Billing',
    @subsystem = N'TSQL',
    @database_name = N'SubscriptionManagementDB',
    @command = N'EXEC sp_ProcessRecurringBilling @performed_by = ''SQL_AGENT'';',
    @retry_attempts = 3,
    @retry_interval = 5;

-- Create schedule (Daily at 2:00 AM)
EXEC sp_add_schedule
    @schedule_name = N'Daily_2AM',
    @freq_type = 4,  -- Daily
    @freq_interval = 1,
    @active_start_time = 020000;

-- Attach schedule to job
EXEC sp_attach_schedule
    @job_name = N'RecurringBilling_Daily',
    @schedule_name = N'Daily_2AM';

-- Set job server
EXEC sp_add_jobserver
    @job_name = N'RecurringBilling_Daily',
    @server_name = N'(local)';

-- Enable notifications (optional)
EXEC sp_update_job
    @job_name = N'RecurringBilling_Daily',
    @notify_level_email = 2, -- On failure
    @notify_email_operator_name = N'DBA_Team';
GO
```

### Job 2: Dunning Process

```sql
-- Create dunning job
EXEC sp_add_job 
    @job_name = N'DunningProcess_Daily',
    @enabled = 1,
    @description = N'Process overdue invoices and execute dunning rules';

EXEC sp_add_jobstep
    @job_name = N'DunningProcess_Daily',
    @step_name = N'Execute Dunning',
    @subsystem = N'TSQL',
    @database_name = N'SubscriptionManagementDB',
    @command = N'EXEC sp_ProcessDunning @performed_by = ''SQL_AGENT'';',
    @retry_attempts = 2,
    @retry_interval = 5;

-- Schedule: Daily at 8:00 AM
EXEC sp_add_schedule
    @schedule_name = N'Daily_8AM',
    @freq_type = 4,
    @freq_interval = 1,
    @active_start_time = 080000;

EXEC sp_attach_schedule
    @job_name = N'DunningProcess_Daily',
    @schedule_name = N'Daily_8AM';

EXEC sp_add_jobserver
    @job_name = N'DunningProcess_Daily';
GO
```

### Job 3: Revenue Recognition

```sql
-- Create revenue recognition job
EXEC sp_add_job 
    @job_name = N'RevenueRecognition_Monthly',
    @enabled = 1,
    @description = N'Recognize deferred revenue on last day of month';

EXEC sp_add_jobstep
    @job_name = N'RevenueRecognition_Monthly',
    @step_name = N'Recognize Revenue',
    @subsystem = N'TSQL',
    @database_name = N'SubscriptionManagementDB',
    @command = N'EXEC sp_RecognizeRevenue @recognition_date = CAST(GETDATE() AS DATE), @performed_by = ''SQL_AGENT'';',
    @retry_attempts = 3,
    @retry_interval = 10;

-- Schedule: Monthly on last day at 11:00 PM
EXEC sp_add_schedule
    @schedule_name = N'Monthly_LastDay_11PM',
    @freq_type = 16, -- Monthly relative
    @freq_relative_interval = 16, -- Last day
    @freq_recurrence_factor = 1,
    @active_start_time = 230000;

EXEC sp_attach_schedule
    @job_name = N'RevenueRecognition_Monthly',
    @schedule_name = N'Monthly_LastDay_11PM';

EXEC sp_add_jobserver
    @job_name = N'RevenueRecognition_Monthly';
GO
```

### Job 4: Index Maintenance

```sql
-- Create index maintenance job
EXEC sp_add_job 
    @job_name = N'IndexMaintenance_Weekly',
    @enabled = 1,
    @description = N'Rebuild fragmented indexes';

EXEC sp_add_jobstep
    @job_name = N'IndexMaintenance_Weekly',
    @step_name = N'Rebuild Indexes',
    @subsystem = N'TSQL',
    @database_name = N'SubscriptionManagementDB',
    @command = N'
        DECLARE @TableName NVARCHAR(255);
        DECLARE @IndexName NVARCHAR(255);
        DECLARE @SQL NVARCHAR(MAX);

        DECLARE index_cursor CURSOR FOR
        SELECT 
            OBJECT_NAME(ips.object_id) AS TableName,
            i.name AS IndexName
        FROM sys.dm_db_index_physical_stats(DB_ID(), NULL, NULL, NULL, ''SAMPLED'') ips
        INNER JOIN sys.indexes i ON ips.object_id = i.object_id AND ips.index_id = i.index_id
        WHERE ips.avg_fragmentation_in_percent > 30
          AND i.name IS NOT NULL;

        OPEN index_cursor;
        FETCH NEXT FROM index_cursor INTO @TableName, @IndexName;

        WHILE @@FETCH_STATUS = 0
        BEGIN
            SET @SQL = ''ALTER INDEX '' + QUOTENAME(@IndexName) + '' ON '' + QUOTENAME(@TableName) + '' REBUILD;'';
            EXEC sp_executesql @SQL;
            FETCH NEXT FROM index_cursor INTO @TableName, @IndexName;
        END

        CLOSE index_cursor;
        DEALLOCATE index_cursor;
    ';

-- Schedule: Weekly on Sunday at 3:00 AM
EXEC sp_add_schedule
    @schedule_name = N'Weekly_Sunday_3AM',
    @freq_type = 8, -- Weekly
    @freq_interval = 1, -- Sunday
    @freq_recurrence_factor = 1,
    @active_start_time = 030000;

EXEC sp_attach_schedule
    @job_name = N'IndexMaintenance_Weekly',
    @schedule_name = N'Weekly_Sunday_3AM';

EXEC sp_add_jobserver
    @job_name = N'IndexMaintenance_Weekly';
GO
```

### Verify Jobs

```sql
-- List all jobs
SELECT 
    j.name AS JobName,
    j.enabled AS IsEnabled,
    s.name AS ScheduleName,
    CASE s.freq_type
        WHEN 4 THEN 'Daily'
        WHEN 8 THEN 'Weekly'
        WHEN 16 THEN 'Monthly'
        ELSE 'Other'
    END AS Frequency
FROM msdb.dbo.sysjobs j
LEFT JOIN msdb.dbo.sysjobschedules js ON j.job_id = js.job_id
LEFT JOIN msdb.dbo.sysschedules s ON js.schedule_id = s.schedule_id
WHERE j.name LIKE '%Recurring%' OR j.name LIKE '%Dunning%' OR j.name LIKE '%Revenue%'
ORDER BY j.name;

-- Test job execution
EXEC msdb.dbo.sp_start_job @job_name = N'RecurringBilling_Daily';

-- Check job history
SELECT TOP 10
    j.name AS JobName,
    h.run_date,
    h.run_time,
    h.run_status,
    h.message
FROM msdb.dbo.sysjobhistory h
INNER JOIN msdb.dbo.sysjobs j ON h.job_id = j.job_id
WHERE j.name LIKE '%Recurring%' OR j.name LIKE '%Dunning%' OR j.name LIKE '%Revenue%'
ORDER BY h.run_date DESC, h.run_time DESC;
```

---

## Security Configuration

### 1. Create Database Roles

```sql
USE SubscriptionManagementDB;
GO

-- Billing Admin (Full access)
CREATE ROLE billing_admin;
GRANT EXECUTE ON SCHEMA::dbo TO billing_admin;
GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::dbo TO billing_admin;

-- Billing User (Limited write access)
CREATE ROLE billing_user;
GRANT EXECUTE ON sp_ActivateSubscription TO billing_user;
GRANT EXECUTE ON sp_CancelSubscription TO billing_user;
GRANT EXECUTE ON sp_GenerateInvoice TO billing_user;
GRANT SELECT ON SCHEMA::dbo TO billing_user;
GRANT INSERT, UPDATE ON customers TO billing_user;
GRANT INSERT, UPDATE ON subscriptions TO billing_user;

-- Finance User (Read + revenue recognition)
CREATE ROLE finance_user;
GRANT EXECUTE ON sp_RecognizeRevenue TO finance_user;
GRANT SELECT ON SCHEMA::dbo TO finance_user;

-- Reporting User (Read-only)
CREATE ROLE readonly_user;
GRANT SELECT ON SCHEMA::dbo TO readonly_user;
```

### 2. Create Users and Assign Roles

```sql
-- Create logins (Windows Authentication recommended)
CREATE LOGIN [DOMAIN\BillingAdmin] FROM WINDOWS;
CREATE LOGIN [DOMAIN\BillingUser1] FROM WINDOWS;
CREATE LOGIN [DOMAIN\FinanceUser1] FROM WINDOWS;
CREATE LOGIN [DOMAIN\ReportingUser1] FROM WINDOWS;

-- Create database users
CREATE USER [DOMAIN\BillingAdmin] FOR LOGIN [DOMAIN\BillingAdmin];
CREATE USER [DOMAIN\BillingUser1] FOR LOGIN [DOMAIN\BillingUser1];
CREATE USER [DOMAIN\FinanceUser1] FOR LOGIN [DOMAIN\FinanceUser1];
CREATE USER [DOMAIN\ReportingUser1] FOR LOGIN [DOMAIN\ReportingUser1];

-- Assign roles
EXEC sp_addrolemember 'billing_admin', 'DOMAIN\BillingAdmin';
EXEC sp_addrolemember 'billing_user', 'DOMAIN\BillingUser1';
EXEC sp_addrolemember 'finance_user', 'DOMAIN\FinanceUser1';
EXEC sp_addrolemember 'readonly_user', 'DOMAIN\ReportingUser1';
```

### 3. Encrypt Sensitive Data (Optional)

```sql
-- Create master key
CREATE MASTER KEY ENCRYPTION BY PASSWORD = 'StrongP@ssw0rd123!';

-- Create certificate
CREATE CERTIFICATE SubsMgmtCert
WITH SUBJECT = 'Subscription Management Encryption';

-- Create symmetric key
CREATE SYMMETRIC KEY SubsMgmtKey
WITH ALGORITHM = AES_256
ENCRYPTION BY CERTIFICATE SubsMgmtCert;

-- Example: Encrypt payment tokens
ALTER TABLE customer_payment_methods
ADD gateway_token_encrypted VARBINARY(256);

-- Encryption/Decryption examples in application code
```

---

## Backup Strategy

### 1. Configure Full Backup

```sql
-- Full backup (nightly)
BACKUP DATABASE SubscriptionManagementDB
TO DISK = 'F:\Backups\SubscriptionManagementDB\Full_SubscriptionDB_Full.bak'
WITH 
    INIT,
    COMPRESSION,
    STATS = 10,
    CHECKSUM;
```

### 2. Configure Differential Backup

```sql
-- Differential backup (every 6 hours)
BACKUP DATABASE SubscriptionManagementDB
TO DISK = 'F:\Backups\SubscriptionManagementDB\Diff_SubscriptionDB.bak'
WITH 
    DIFFERENTIAL,
    COMPRESSION,
    STATS = 10;
```

### 3. Configure Transaction Log Backup

```sql
-- Transaction log backup (every hour)
BACKUP LOG SubscriptionManagementDB
TO DISK = 'F:\Backups\SubscriptionManagementDB\Log_SubscriptionDB.trn'
WITH 
    COMPRESSION,
    STATS = 10;
```

### 4. Create Backup Jobs

```sql
-- Full backup job (Daily at 1:00 AM)
EXEC sp_add_job @job_name = N'Backup_Full_Daily';
EXEC sp_add_jobstep
    @job_name = N'Backup_Full_Daily',
    @step_name = N'Full Backup',
    @subsystem = N'TSQL',
    @command = N'
        DECLARE @BackupFile NVARCHAR(500);
        SET @BackupFile = N''F:\Backups\SubscriptionManagementDB\Full_'' + FORMAT(GETDATE(), ''yyyyMMdd'') + ''.bak'';
        BACKUP DATABASE SubscriptionManagementDB TO DISK = @BackupFile WITH COMPRESSION, CHECKSUM;
    ';

-- Transaction log backup job (Hourly)
EXEC sp_add_job @job_name = N'Backup_Log_Hourly';
EXEC sp_add_jobstep
    @job_name = N'Backup_Log_Hourly',
    @step_name = N'Log Backup',
    @subsystem = N'TSQL',
    @command = N'
        DECLARE @BackupFile NVARCHAR(500);
        SET @BackupFile = N''F:\Backups\SubscriptionManagementDB\Log_'' + FORMAT(GETDATE(), ''yyyyMMdd_HHmm'') + ''.trn'';
        BACKUP LOG SubscriptionManagementDB TO DISK = @BackupFile WITH COMPRESSION;
    ';
```

### 5. Test Restore Process

```sql
-- Verify backup
RESTORE VERIFYONLY 
FROM DISK = 'F:\Backups\SubscriptionManagementDB\Full_SubscriptionDB_Full.bak';

-- Test restore to different database
RESTORE DATABASE SubscriptionManagementDB_Test
FROM DISK = 'F:\Backups\SubscriptionManagementDB\Full_SubscriptionDB_Full.bak'
WITH MOVE 'SubscriptionManagementDB' TO 'D:\Data\SubscriptionManagementDB_Test.mdf',
     MOVE 'SubscriptionManagementDB_log' TO 'E:\Logs\SubscriptionManagementDB_Test_log.ldf',
     RECOVERY;
```

---

## Monitoring Setup

### 1. Key Metrics to Monitor

```sql
-- Database size growth
SELECT 
    DB_NAME() AS DatabaseName,
    SUM(size * 8.0 / 1024) AS SizeMB
FROM sys.database_files
GROUP BY type_desc;

-- Active subscriptions count
SELECT COUNT(*) AS ActiveSubscriptions
FROM subscriptions
WHERE subscription_status = 'Active';

-- Overdue invoices
SELECT 
    COUNT(*) AS OverdueCount,
    SUM(amount_due) AS TotalOverdue
FROM invoices
WHERE invoice_status = 'Overdue';

-- Job execution status
SELECT TOP 10 *
FROM scheduled_jobs_log
WHERE job_status = 'Failed'
ORDER BY start_time DESC;
```

### 2. Create Monitoring Views

```sql
-- System health view
CREATE VIEW vw_SystemHealth
AS
SELECT 
    (SELECT COUNT(*) FROM subscriptions WHERE subscription_status = 'Active') AS ActiveSubscriptions,
    (SELECT COUNT(*) FROM invoices WHERE invoice_status = 'Overdue') AS OverdueInvoices,
    (SELECT SUM(amount_due) FROM invoices WHERE invoice_status IN ('Sent', 'Overdue')) AS OutstandingAR,
    (SELECT COUNT(*) FROM scheduled_jobs_log WHERE job_status = 'Failed' AND start_time > DATEADD(DAY, -1, GETDATE())) AS FailedJobs24h,
    (SELECT SUM(size * 8.0 / 1024) FROM sys.database_files) AS DatabaseSizeMB;
GO

-- Query system health
SELECT * FROM vw_SystemHealth;
```

### 3. Set Up Alerts

```sql
-- Alert for failed jobs
EXEC sp_add_alert
    @name = N'Job Failure Alert',
    @message_id = 0,
    @severity = 0,
    @enabled = 1,
    @delay_between_responses = 900,
    @include_event_description_in = 1,
    @job_name = N'RecurringBilling_Daily';

-- Alert for database size
-- (Configure via SQL Server Agent Alerts in SSMS)
```

---

## Rollback Procedures

### Scenario 1: Schema Deployment Failure

```sql
-- Restore from backup
USE master;
GO

-- Take database offline
ALTER DATABASE SubscriptionManagementDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;

-- Restore from backup
RESTORE DATABASE SubscriptionManagementDB
FROM DISK = 'F:\Backups\SubscriptionManagementDB\Pre_Deployment_Backup.bak'
WITH REPLACE, RECOVERY;

-- Bring database online
ALTER DATABASE SubscriptionManagementDB SET MULTI_USER;
```

### Scenario 2: Stored Procedure Issues

```sql
-- Drop problematic procedure
DROP PROCEDURE IF EXISTS sp_ProcedureName;

-- Restore from version control or backup script
:r "SUBSCRIPTION LIFECYCLE PROCEDURES_BACKUP.sql"
```

### Scenario 3: Data Corruption

```sql
-- Point-in-time restore
RESTORE DATABASE SubscriptionManagementDB
FROM DISK = 'F:\Backups\SubscriptionManagementDB\Full_20241120.bak'
WITH NORECOVERY;

RESTORE LOG SubscriptionManagementDB
FROM DISK = 'F:\Backups\SubscriptionManagementDB\Log_20241120_1400.trn'
WITH RECOVERY, STOPAT = '2024-11-20 14:30:00';
```

---

## Troubleshooting

### Issue: Database Won't Create

**Symptoms**: Error creating database  
**Possible Causes**: 
- Insufficient permissions
- Disk space full
- Database already exists

**Resolution**:
```sql
-- Check disk space
EXEC xp_fixeddrives;

-- Check if database exists
SELECT name FROM sys.databases WHERE name = 'SubscriptionManagementDB';

-- Drop if exists (⚠️ USE WITH CAUTION)
DROP DATABASE IF EXISTS SubscriptionManagementDB;

-- Check permissions
SELECT IS_SRVROLEMEMBER('sysadmin');
```

### Issue: Stored Procedure Execution Fails

**Symptoms**: Procedure returns errors or doesn't execute  
**Possible Causes**:
- Missing dependencies
- Sequence not created
- Transaction rollback

**Resolution**:
```sql
-- Check if sequence exists
SELECT * FROM sys.sequences WHERE name = 'seq_invoice_number';

-- Create if missing
CREATE SEQUENCE seq_invoice_number START WITH 1 INCREMENT BY 1;

-- Test procedure with sample data
EXEC sp_ActivateSubscription @subscription_id = 1, @performed_by = 'TEST';
```

### Issue: SQL Agent Jobs Not Running

**Symptoms**: Jobs don't execute on schedule  
**Possible Causes**:
- SQL Agent not started
- Job disabled
- Schedule not attached

**Resolution**:
```sql
-- Check SQL Agent status
EXEC xp_servicecontrol 'querystate', 'SQLSERVERAGENT';

-- Enable job
EXEC sp_update_job @job_name = 'RecurringBilling_Daily', @enabled = 1;

-- Check job schedule
SELECT 
    j.name,
    j.enabled,
    s.name AS schedule_name
FROM msdb.dbo.sysjobs j
LEFT JOIN msdb.dbo.sysjobschedules js ON j.job_id = js.job_id
LEFT JOIN msdb.dbo.sysschedules s ON js.schedule_id = s.schedule_id
WHERE j.name LIKE '%Recurring%';
```

### Issue: Performance Degradation

**Symptoms**: Slow queries, timeouts  
**Possible Causes**:
- Missing indexes
- Statistics out of date
- Index fragmentation

**Resolution**:
```sql
-- Update statistics
EXEC sp_updatestats;

-- Check index fragmentation
SELECT 
    OBJECT_NAME(ips.object_id) AS TableName,
    i.name AS IndexName,
    ips.avg_fragmentation_in_percent
FROM sys.dm_db_index_physical_stats(DB_ID(), NULL, NULL, NULL, 'SAMPLED') ips
INNER JOIN sys.indexes i ON ips.object_id = i.object_id AND ips.index_id = i.index_id
WHERE ips.avg_fragmentation_in_percent > 30;

-- Rebuild indexes
ALTER INDEX ALL ON subscriptions REBUILD;
```

---

## Deployment Checklist

### Pre-Deployment
```
☐ Backup current database (if upgrading)
☐ Test scripts in development environment
☐ Review and approve changes
☐ Schedule maintenance window
☐ Notify stakeholders
☐ Prepare rollback plan
```

### During Deployment
```
☐ Put application in maintenance mode
☐ Execute deployment scripts in order
☐ Verify table count (25 tables)
☐ Verify stored procedures (7 procedures)
☐ Verify views (7 views)
☐ Verify indexes (15+ indexes)
☐ Test key stored procedures
☐ Configure SQL Agent jobs
☐ Verify job schedules
```

### Post-Deployment
```
☐ Run smoke tests
☐ Check system_health view
☐ Monitor error logs
☐ Verify scheduled jobs execute
☐ Review performance metrics
☐ Document any issues
☐ Notify stakeholders of completion
☐ Remove maintenance mode
```

---

## Support

### Internal Contacts
- **Database Administrator**: dba@company.com
- **Application Team**: dev-team@company.com
- **Operations**: ops@company.com

### External Resources
- SQL Server Documentation: https://docs.microsoft.com/sql/
- Project Repository: https://github.com/yourusername/subscription-management-system
- Issue Tracker: https://github.com/yourusername/subscription-management-system/issues

---

## Version History

| Version | Date | Deployment Notes |
|---------|------|------------------|
| 1.0 | 2024-11-20 | Initial production release |

---

**Document Version**: 1.0  
**Last Updated**: 2024-11-20  
**Next Review**: 2025-02-20