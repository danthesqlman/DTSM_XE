/*
Error_Reported event

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

*/


CREATE EVENT SESSION [Error_reported] ON SERVER 
ADD EVENT sqlserver.error_reported
    (
    ACTION (sqlserver.client_app_name,
            sqlserver.database_name,
            sqlserver.nt_username,
            sqlserver.sql_text,
            sqlserver.username)
    WHERE ([package0].[greater_than_equal_int64] ([severity], (16))
           AND [error_number] <> (22803)-- CDC read messages can be very chatty
           AND [error_number] <> (9104)--auto statistics internal 
           OR ([package0].[equal_int64] ([error_number], (229))--Permission was denied database and schema
               OR [package0].[equal_int64] ([error_number], (230))--Permission was denied on column
               OR [package0].[equal_int64] ([error_number], (300))--Permission was denied on object
               OR [package0].[equal_int64] ([error_number], (855))-- 'Hardware memory corruption'
               OR [package0].[equal_int64] ([error_number], (856))-- 'Hardware memory corruption'
               OR [package0].[equal_int64] ([error_number], (2104))-- invalid permissions
               OR [package0].[equal_int64] ([error_number], (3452))-- 'Metadata inconsistency in DB. Run DBCC CHECKIDENT'
               OR [package0].[equal_int64] ([error_number], (3619))-- 'Chkpoint failed. No Log space available'
               OR [package0].[equal_int64] ([error_number], (3701))--Existance or permission
               OR [package0].[equal_int64] ([error_number], (6004))--User does not have permission to perform this action.
               OR [package0].[equal_int64] ([error_number], (15388))--No user table matching in input name, or permissions
               OR [package0].[equal_int64] ([error_number], (15457))-- Sp_configure changes
               OR [package0].[equal_int64] ([error_number], (15469))--No constraints are defined or you do not have permissions. 
               OR [package0].[equal_int64] ([error_number], (15470))--No FK or you do not have permission
               OR [package0].[equal_int64] ([error_number], (15472))--Object has no indexes or you do not have permissions. 
               OR [package0].[equal_int64] ([error_number], (15562))--Module being executed is not trusted
               OR [package0].[equal_int64] ([error_number], (15622))-- Master key corruption
               OR [package0].[equal_int64] ([error_number], (17179))-- 'No AWE - LPIM related'
               OR [package0].[equal_int64] ([error_number], (17883))-- 'Non-yielding scheduler: http://technet.microsoft.com/en-us/library/cc917684.aspx'
               OR [package0].[equal_int64] ([error_number], (17884))--Queries have not been picked up by worker thread
               OR [package0].[equal_int64] ([error_number], (17887))-- 'IO completion error: http://technet.microsoft.com/en-us/library/cc917684.aspx'
               OR [package0].[equal_int64] ([error_number], (17888))--All Schedulers appear deadlock on Node
               OR [package0].[equal_int64] ([error_number], (17890))--A significant part of sql server process memory has been paged out.
               OR [package0].[equal_int64] ([error_number], (28036))--Connection handshake failed. 
               OR [package0].[equal_int64] ([error_number], (33094))--Error occured during Service Master Key
               ))
    ) 
ADD TARGET package0.event_file
    (
    SET filename = N'Error_Reported.xel',
        max_file_size = (20),
        max_rollover_files = (5)
    )
WITH  (
        MAX_MEMORY = 8192 KB,
        EVENT_RETENTION_MODE = ALLOW_SINGLE_EVENT_LOSS,
        MAX_DISPATCH_LATENCY = 90 SECONDS,
        MAX_EVENT_SIZE = 8192 KB,
        MEMORY_PARTITION_MODE = NONE,
        TRACK_CAUSALITY = OFF,
        STARTUP_STATE = ON
      );

ALTER EVENT SESSION [Error_Reported] ON SERVER STATE = START;
GO

DECLARE @FileName NVARCHAR(4000)
SELECT @FileName = target_data.value('(EventFileTarget/File/@name)[1]','nvarchar(4000)')
FROM (
	SELECT CAST(target_data AS XML) target_data
	FROM sys.dm_xe_sessions s
		JOIN sys.dm_xe_session_targets t
			ON s.address = t.event_session_address
	WHERE s.name = N'Error_reported'
	) ft
;
WITH CTE AS
(
SELECT  StartTime = d.value(N'(/event/@timestamp)[1]', N'datetime'),
		Error_Reported = d.value(N'(/event/data[@name="message"]/value)[1]', N'varchar(max)'),
		UserNAme = d.value(N'(/event/action[@name="username"]/value)[1]', N'varchar(128)'),
		NTUserNAme = d.value(N'(/event/action[@name="nt_username"]/value)[1]', N'varchar(128)'),
		SQL_Text = ISNULL(d.value(N'(/event/action[@name="sql_text"]/value)[1]', N'varchar(max)'),'No SQL Text for this error'),
		ClientApplication = d.value(N'(/event/action[@name="client_app_name"]/value)[1]',N'varchar(128)'),
		[ERROR_NUMBER] = d.value(N'(/event/data[@name="error_number"]/value)[1]',N'int'),
		[Severity] = d.value(N'(/event/data[@name="severity"]/value)[1]',N'int'),
		[State] = d.value(N'(/event/data[@name="state"]/value)[1]',N'int'),
		[Database_name] = d.value(N'(/event/action[@name="database_name"]/value)[1]', N'varchar(128)')
FROM
(
    SELECT CONVERT(XML, event_data) 
    FROM sys.fn_xe_file_target_read_file(@FileName,NULL,NULL,NULL)
) AS x(d)
)
SELECT * FROM CTE;
