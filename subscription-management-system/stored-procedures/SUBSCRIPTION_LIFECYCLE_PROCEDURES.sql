-- =============================================
-- STORED PROCEDURES FOR SUBSCRIPTION LIFECYCLE
-- =============================================

-- =============================================
-- SP: Activate Subscription
-- =============================================
CREATE PROCEDURE sp_ActivateSubscription
    @subscription_id INT,
    @activation_date DATE = NULL,
    @performed_by VARCHAR(100) = 'SYSTEM'
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        
        DECLARE @current_status VARCHAR(20);
        DECLARE @plan_id INT;
        DECLARE @billing_period_months INT;
        DECLARE @trial_period_days INT;
        
        -- Get subscription details
        SELECT 
            @current_status = subscription_status,
            @plan_id = plan_id
        FROM subscriptions
        WHERE subscription_id = @subscription_id;
        
        -- Validate status
        IF @current_status NOT IN ('Pending', 'Suspended')
        BEGIN
            RAISERROR('Subscription cannot be activated from current status', 16, 1);
            RETURN;
        END
        
        -- Get plan details
        SELECT 
            @billing_period_months = billing_period_months,
            @trial_period_days = trial_period_days
        FROM subscription_plans
        WHERE plan_id = @plan_id;
        
        -- Set activation date
        IF @activation_date IS NULL
            SET @activation_date = CAST(GETDATE() AS DATE);
        
        -- Calculate dates
        DECLARE @trial_end_date DATE = NULL;
        DECLARE @next_billing_date DATE;
        
        IF @trial_period_days > 0
        BEGIN
            SET @trial_end_date = DATEADD(DAY, @trial_period_days, @activation_date);
            SET @next_billing_date = @trial_end_date;
        END
        ELSE
        BEGIN
            SET @next_billing_date = DATEADD(MONTH, @billing_period_months, @activation_date);
        END
        
        -- Update subscription
        UPDATE subscriptions
        SET 
            subscription_status = 'Active',
            start_date = @activation_date,
            trial_end_date = @trial_end_date,
            next_billing_date = @next_billing_date,
            modified_date = GETDATE(),
            modified_by = @performed_by
        WHERE subscription_id = @subscription_id;
        
        -- Log history
        INSERT INTO subscription_history (subscription_id, action_type, action_date, old_status, new_status, performed_by)
        VALUES (@subscription_id, 'Activated', GETDATE(), @current_status, 'Active', @performed_by);
        
        COMMIT TRANSACTION;
        
        SELECT 'SUCCESS' AS Result, 'Subscription activated successfully' AS Message;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        
        DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@ErrorMessage, 16, 1);
    END CATCH
END
GO

-- =============================================
-- SP: Renew Subscription
-- =============================================
CREATE PROCEDURE sp_RenewSubscription
    @subscription_id INT,
    @renewal_date DATE = NULL,
    @performed_by VARCHAR(100) = 'SYSTEM'
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        
        DECLARE @current_status VARCHAR(20);
        DECLARE @billing_period_months INT;
        DECLARE @next_billing_date DATE;
        DECLARE @auto_renew BIT;
        
        -- Get subscription details
        SELECT 
            @current_status = subscription_status,
            @billing_period_months = billing_period_months,
            @next_billing_date = next_billing_date,
            @auto_renew = auto_renew
        FROM subscriptions
        WHERE subscription_id = @subscription_id;
        
        -- Validate
        IF @current_status NOT IN ('Active', 'Expired')
        BEGIN
            RAISERROR('Subscription cannot be renewed from current status', 16, 1);
            RETURN;
        END
        
        IF @renewal_date IS NULL
            SET @renewal_date = ISNULL(@next_billing_date, CAST(GETDATE() AS DATE));
        
        -- Calculate new billing date
        DECLARE @new_next_billing_date DATE = DATEADD(MONTH, @billing_period_months, @renewal_date);
        
        -- Update subscription
        UPDATE subscriptions
        SET 
            subscription_status = 'Active',
            next_billing_date = @new_next_billing_date,
            modified_date = GETDATE(),
            modified_by = @performed_by
        WHERE subscription_id = @subscription_id;
        
        -- Log history
        INSERT INTO subscription_history (subscription_id, action_type, action_date, old_status, new_status, performed_by)
        VALUES (@subscription_id, 'Renewed', GETDATE(), @current_status, 'Active', @performed_by);
        
        COMMIT TRANSACTION;
        
        SELECT 'SUCCESS' AS Result, 'Subscription renewed successfully' AS Message, @new_next_billing_date AS NextBillingDate;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        
        DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@ErrorMessage, 16, 1);
    END CATCH
END
GO

-- =============================================
-- SP: Cancel Subscription
-- =============================================
CREATE PROCEDURE sp_CancelSubscription
    @subscription_id INT,
    @cancellation_date DATE = NULL,
    @cancellation_reason NVARCHAR(500) = NULL,
    @immediate BIT = 0,
    @performed_by VARCHAR(100) = 'SYSTEM'
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        
        DECLARE @current_status VARCHAR(20);
        DECLARE @end_date DATE;
        
        -- Get subscription details
        SELECT 
            @current_status = subscription_status,
            @end_date = end_date
        FROM subscriptions
        WHERE subscription_id = @subscription_id;
        
        -- Validate
        IF @current_status IN ('Cancelled', 'Expired')
        BEGIN
            RAISERROR('Subscription is already cancelled or expired', 16, 1);
            RETURN;
        END
        
        IF @cancellation_date IS NULL
            SET @cancellation_date = CAST(GETDATE() AS DATE);
        
        -- Determine end date
        IF @immediate = 1
            SET @end_date = @cancellation_date;
        ELSE
        BEGIN
            SELECT @end_date = next_billing_date
            FROM subscriptions
            WHERE subscription_id = @subscription_id;
        END
        
        -- Update subscription
        UPDATE subscriptions
        SET 
            subscription_status = 'Cancelled',
            cancellation_date = @cancellation_date,
            cancellation_reason = @cancellation_reason,
            cancelled_by = @performed_by,
            end_date = @end_date,
            auto_renew = 0,
            modified_date = GETDATE(),
            modified_by = @performed_by
        WHERE subscription_id = @subscription_id;
        
        -- Log history
        INSERT INTO subscription_history (subscription_id, action_type, action_date, old_status, new_status, notes, performed_by)
        VALUES (@subscription_id, 'Cancelled', GETDATE(), @current_status, 'Cancelled', @cancellation_reason, @performed_by);
        
        COMMIT TRANSACTION;
        
        SELECT 'SUCCESS' AS Result, 'Subscription cancelled successfully' AS Message, @end_date AS EndDate;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        
        DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@ErrorMessage, 16, 1);
    END CATCH
END
GO

-- =============================================
-- SP: Calculate Proration
-- =============================================
CREATE PROCEDURE sp_CalculateProration
    @subscription_id INT,
    @change_date DATE,
    @new_plan_id INT,
    @proration_amount DECIMAL(18,2) OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    
    DECLARE @current_plan_id INT;
    DECLARE @current_amount DECIMAL(18,2);
    DECLARE @new_amount DECIMAL(18,2);
    DECLARE @next_billing_date DATE;
    DECLARE @billing_period_months INT;
    DECLARE @days_remaining INT;
    DECLARE @total_days INT;
    
    -- Get current subscription details
    SELECT 
        @current_plan_id = plan_id,
        @current_amount = total_amount,
        @next_billing_date = next_billing_date,
        @billing_period_months = billing_period_months
    FROM subscriptions
    WHERE subscription_id = @subscription_id;
    
    -- Get new plan price
    SELECT @new_amount = base_price
    FROM subscription_plans
    WHERE plan_id = @new_plan_id;
    
    -- Calculate days
    SET @days_remaining = DATEDIFF(DAY, @change_date, @next_billing_date);
    SET @total_days = DATEDIFF(DAY, DATEADD(MONTH, -@billing_period_months, @next_billing_date), @next_billing_date);
    
    -- Calculate proration (credit for unused time + charge for new plan)
    DECLARE @credit_amount DECIMAL(18,2) = (@current_amount / @total_days) * @days_remaining;
    DECLARE @charge_amount DECIMAL(18,2) = (@new_amount / @total_days) * @days_remaining;
    
    SET @proration_amount = @charge_amount - @credit_amount;
    
    SELECT 
        @proration_amount AS ProrationAmount,
        @credit_amount AS CreditAmount,
        @charge_amount AS ChargeAmount,
        @days_remaining AS DaysRemaining,
        @total_days AS TotalDays;
END
GO

-- =============================================
-- SP: Generate Invoice
-- =============================================
CREATE PROCEDURE sp_GenerateInvoice
    @subscription_id INT,
    @invoice_date DATE = NULL,
    @performed_by VARCHAR(100) = 'SYSTEM',
    @invoice_id INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        BEGIN TRANSACTION;
        
        DECLARE @customer_id INT;
        DECLARE @plan_id INT;
        DECLARE @total_amount DECIMAL(18,2);
        DECLARE @invoice_number VARCHAR(50);
        DECLARE @due_date DATE;
        DECLARE @payment_terms INT;
        
        -- Get subscription details
        SELECT 
            @customer_id = s.customer_id,
            @plan_id = s.plan_id,
            @total_amount = s.total_amount
        FROM subscriptions s
        WHERE s.subscription_id = @subscription_id;
        
        -- Get customer payment terms
        SELECT @payment_terms = payment_terms
        FROM customers
        WHERE customer_id = @customer_id;
        
        -- Set dates
        IF @invoice_date IS NULL
            SET @invoice_date = CAST(GETDATE() AS DATE);
        
        SET @due_date = DATEADD(DAY, @payment_terms, @invoice_date);
        
        -- Generate invoice number
        SET @invoice_number = 'INV-' + FORMAT(GETDATE(), 'yyyyMMdd') + '-' + RIGHT('00000' + CAST(NEXT VALUE FOR seq_invoice_number AS VARCHAR(5)), 5);
        
        -- Create invoice
        INSERT INTO invoices (
            invoice_number, customer_id, subscription_id, invoice_date, due_date,
            invoice_status, subtotal, total_amount, amount_due, created_by
        )
        VALUES (
            @invoice_number, @customer_id, @subscription_id, @invoice_date, @due_date,
            'Draft', @total_amount, @total_amount, @total_amount, @performed_by
        );
        
        SET @invoice_id = SCOPE_IDENTITY();
        
        -- Add line items from subscription items
        INSERT INTO invoice_line_items (
            invoice_id, subscription_item_id, line_number, item_description,
            item_type, quantity, unit_price, line_total
        )
        SELECT 
            @invoice_id,
            item_id,
            ROW_NUMBER() OVER (ORDER BY item_id),
            item_name,
            item_type,
            quantity,
            unit_price,
            total_price
        FROM subscription_items
        WHERE subscription_id = @subscription_id AND is_active = 1;
        
        COMMIT TRANSACTION;
        
        SELECT 'SUCCESS' AS Result, 'Invoice generated successfully' AS Message, @invoice_id AS InvoiceID, @invoice_number AS InvoiceNumber;
        
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;
        
        DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@ErrorMessage, 16, 1);
    END CATCH
END
GO

-- Create sequence for invoice numbers
CREATE SEQUENCE seq_invoice_number
    START WITH 1
    INCREMENT BY 1;
GO

-- =============================================
-- SP: Process Recurring Billing
-- =============================================
CREATE PROCEDURE sp_ProcessRecurringBilling
    @billing_date DATE = NULL,
    @performed_by VARCHAR(100) = 'SYSTEM'
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        DECLARE @job_log_id BIGINT;
        DECLARE @records_processed INT = 0;
        DECLARE @records_failed INT = 0;
        
        -- Log job start
        INSERT INTO scheduled_jobs_log (job_name, job_type, start_time, job_status)
        VALUES ('Recurring Billing Process', 'RecurringBilling', GETDATE(), 'Running');
        SET @job_log_id = SCOPE_IDENTITY();
        
        IF @billing_date IS NULL
            SET @billing_date = CAST(GETDATE() AS DATE);
        
        -- Cursor for subscriptions due for billing
        DECLARE @subscription_id INT;
        DECLARE @invoice_id INT;
        
        DECLARE subscription_cursor CURSOR FOR
        SELECT subscription_id
        FROM subscriptions
        WHERE subscription_status = 'Active'
          AND next_billing_date <= @billing_date
          AND auto_renew = 1;
        
        OPEN subscription_cursor;
        FETCH NEXT FROM subscription_cursor INTO @subscription_id;
        
        WHILE @@FETCH_STATUS = 0
        BEGIN
            BEGIN TRY
                -- Generate invoice
                EXEC sp_GenerateInvoice 
                    @subscription_id = @subscription_id,
                    @invoice_date = @billing_date,
                    @performed_by = @performed_by,
                    @invoice_id = @invoice_id OUTPUT;
                
                -- Renew subscription
                EXEC sp_RenewSubscription 
                    @subscription_id = @subscription_id,
                    @renewal_date = @billing_date,
                    @performed_by = @performed_by;
                
                SET @records_processed = @records_processed + 1;
            END TRY
            BEGIN CATCH
                SET @records_failed = @records_failed + 1;
            END CATCH
            
            FETCH NEXT FROM subscription_cursor INTO @subscription_id;
        END
        
        CLOSE subscription_cursor;
        DEALLOCATE subscription_cursor;
        
        -- Update job log
        UPDATE scheduled_jobs_log
        SET 
            end_time = GETDATE(),
            job_status = 'Completed',
            records_processed = @records_processed,
            records_failed = @records_failed
        WHERE log_id = @job_log_id;
        
        SELECT 'SUCCESS' AS Result, @records_processed AS ProcessedCount, @records_failed AS FailedCount;
        
    END TRY
    BEGIN CATCH
        -- Update job log with error
        UPDATE scheduled_jobs_log
        SET 
            end_time = GETDATE(),
            job_status = 'Failed',
            error_message = ERROR_MESSAGE()
        WHERE log_id = @job_log_id;
        
        DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@ErrorMessage, 16, 1);
    END CATCH
END
GO

-- =============================================
-- SP: Process Dunning
-- =============================================
CREATE PROCEDURE sp_ProcessDunning
    @performed_by VARCHAR(100) = 'SYSTEM'
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        DECLARE @job_log_id BIGINT;
        DECLARE @records_processed INT = 0;
        
        -- Log job start
        INSERT INTO scheduled_jobs_log (job_name, job_type, start_time, job_status)
        VALUES ('Dunning Process', 'DunningProcess', GETDATE(), 'Running');
        SET @job_log_id = SCOPE_IDENTITY();
        
        -- Get overdue invoices
        DECLARE @invoice_id INT;
        DECLARE @customer_id INT;
        DECLARE @days_overdue INT;
        DECLARE @rule_id INT;
        DECLARE @action_type VARCHAR(50);
        
        DECLARE dunning_cursor CURSOR FOR
        SELECT 
            i.invoice_id,
            i.customer_id,
            DATEDIFF(DAY, i.due_date, GETDATE()) AS days_overdue
        FROM invoices i
        WHERE i.invoice_status IN ('Sent', 'Overdue')
          AND i.amount_due > 0
          AND i.due_date < CAST(GETDATE() AS DATE);
        
        OPEN dunning_cursor;
        FETCH NEXT FROM dunning_cursor INTO @invoice_id, @customer_id, @days_overdue;
        
        WHILE @@FETCH_STATUS = 0
        BEGIN
            -- Find applicable dunning rule
            SELECT TOP 1 
                @rule_id = rule_id,
                @action_type = action_type
            FROM dunning_rules
            WHERE days_overdue <= @days_overdue
              AND is_active = 1
            ORDER BY days_overdue DESC;
            
            IF @rule_id IS NOT NULL
            BEGIN
                -- Log dunning action
                INSERT INTO dunning_history (invoice_id, customer_id, rule_id, action_type, days_overdue)
                VALUES (@invoice_id, @customer_id, @rule_id, @action_type, @days_overdue);
                
                -- Perform action based on rule
                IF @action_type = 'Suspend'
                BEGIN
                    UPDATE subscriptions
                    SET subscription_status = 'Suspended'
                    WHERE subscription_id IN (
                        SELECT subscription_id FROM invoices WHERE invoice_id = @invoice_id
                    );
                END
                ELSE IF @action_type = 'Cancel'
                BEGIN
                    DECLARE @subscription_id INT;
                    SELECT @subscription_id = subscription_id FROM invoices WHERE invoice_id = @invoice_id;
                    
                    IF @subscription_id IS NOT NULL
                    BEGIN
                        EXEC sp_CancelSubscription 
                            @subscription_id = @subscription_id,
                            @cancellation_reason = 'Cancelled due to non-payment',
                            @immediate = 1,
                            @performed_by = @performed_by;
                    END
                END
                
                -- Update invoice status
                UPDATE invoices
                SET invoice_status = 'Overdue'
                WHERE invoice_id = @invoice_id;
                
                SET @records_processed = @records_processed + 1;
            END
            
            FETCH NEXT FROM dunning_cursor INTO @invoice_id, @customer_id, @days_overdue;
        END
        
        CLOSE dunning_cursor;
        DEALLOCATE dunning_cursor;
        
        -- Update job log
        UPDATE scheduled_jobs_log
        SET 
            end_time = GETDATE(),
            job_status = 'Completed',
            records_processed = @records_processed
        WHERE log_id = @job_log_id;
        
        SELECT 'SUCCESS' AS Result, @records_processed AS ProcessedCount;
        
    END TRY
    BEGIN CATCH
        UPDATE scheduled_jobs_log
        SET 
            end_time = GETDATE(),
            job_status = 'Failed',
            error_message = ERROR_MESSAGE()
        WHERE log_id = @job_log_id;
        
        DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@ErrorMessage, 16, 1);
    END CATCH
END
GO

-- =============================================
-- SP: Recognize Revenue
-- =============================================
CREATE PROCEDURE sp_RecognizeRevenue
    @recognition_date DATE = NULL,
    @performed_by VARCHAR(100) = 'SYSTEM'
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        DECLARE @job_log_id BIGINT;
        DECLARE @records_processed INT = 0;
        
        -- Log job start
        INSERT INTO scheduled_jobs_log (job_name, job_type, start_time, job_status)
        VALUES ('Revenue Recognition Process', 'RevenueRecognition', GETDATE(), 'Running');
        SET @job_log_id = SCOPE_IDENTITY();
        
        IF @recognition_date IS NULL
            SET @recognition_date = CAST(GETDATE() AS DATE);
        
        -- Mark entries as recognized
        UPDATE revenue_recognition_entries
        SET 
            is_recognized = 1,
            recognized_date = GETDATE()
        WHERE recognition_date <= @recognition_date
          AND is_recognized = 0;
        
        SET @records_processed = @@ROWCOUNT;
        
        -- Update revenue schedules
        UPDATE rs
        SET 
            recognized_revenue = (
                SELECT ISNULL(SUM(recognition_amount), 0)
                FROM revenue_recognition_entries
                WHERE schedule_id = rs.schedule_id AND is_recognized = 1
            ),
            deferred_revenue = rs.total_revenue - (
                SELECT ISNULL(SUM(recognition_amount), 0)
                FROM revenue_recognition_entries
                WHERE schedule_id = rs.schedule_id AND is_recognized = 1
            )
        FROM revenue_schedules rs
        WHERE EXISTS (
            SELECT 1 FROM revenue_recognition_entries rre
            WHERE rre.schedule_id = rs.schedule_id 
              AND rre.recognition_date <= @recognition_date
              AND rre.is_recognized = 1
        );
        
        -- Mark completed schedules
        UPDATE revenue_schedules
        SET schedule_status = 'Completed'
        WHERE deferred_revenue = 0 AND schedule_status = 'Active';
        
        -- Update job log
        UPDATE scheduled_jobs_log
        SET 
            end_time = GETDATE(),
            job_status = 'Completed',
            records_processed = @records_processed
        WHERE log_id = @job_log_id;
        
        SELECT 'SUCCESS' AS Result, @records_processed AS ProcessedCount;
        
    END TRY
    BEGIN CATCH
        UPDATE scheduled_jobs_log
        SET 
            end_time = GETDATE(),
            job_status = 'Failed',
            error_message = ERROR_MESSAGE()
        WHERE log_id = @job_log_id;
        
        DECLARE @ErrorMessage NVARCHAR(4000) = ERROR_MESSAGE();
        RAISERROR(@ErrorMessage, 16, 1);
    END CATCH
END
GO

PRINT 'Stored procedures created successfully!';
GO
