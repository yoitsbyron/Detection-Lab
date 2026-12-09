# windows-logging.ps1
# Run in an elevated PowerShell on the Windows victim VM.
# Turns on the audit settings the detections in this repo depend on.

# Process creation (Event 4688) with full command line
auditpol /set /subcategory:"Process Creation" /success:enable
reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Audit" /v ProcessCreationIncludeCmdLine_Enabled /t REG_DWORD /d 1 /f

# Logons (Events 4624 and 4625), needed for brute force detection
auditpol /set /subcategory:"Logon" /success:enable /failure:enable

# PowerShell script block logging (Event 4104)
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging" /v EnableScriptBlockLogging /t REG_DWORD /d 1 /f

# Let the VM answer pings (lab network only)
netsh advfirewall firewall add rule name="Lab ICMPv4 in" protocol=icmpv4:8,any dir=in action=allow

# Quick check
auditpol /get /subcategory:"Process Creation","Logon"
