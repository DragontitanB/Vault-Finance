[CmdletBinding()]
param()

# READ ONLY. Run elevated only after explicit user consent. No ACL, directory, SQL or service changes.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$taskIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
$taskPrincipal = New-Object Security.Principal.WindowsPrincipal($taskIdentity)
if (-not $taskPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'An explicitly authorized elevated Windows session is required to READ these protected directory ACLs.'
}
if ($env:COMPUTERNAME -cne 'DRAGON') { throw 'Unexpected local machine; inspection refused.' }
$taskService = Get-CimInstance Win32_Service -Filter 'Name=''MSSQL$SQLEXPRESS'''
if ($null -eq $taskService -or $taskService.State -ne 'Running' -or $taskService.StartName -ine 'NT Service\MSSQL$SQLEXPRESS') {
    throw 'SQL service state/identity differs from the reviewed instance.'
}
$taskAccount = New-Object Security.Principal.NTAccount('NT SERVICE\MSSQL$SQLEXPRESS')
$taskSid = $taskAccount.Translate([Security.Principal.SecurityIdentifier]).Value
$taskPaths = @(
    'C:\Program Files\Microsoft SQL Server\MSSQL15.SQLEXPRESS\MSSQL',
    'C:\Program Files\Microsoft SQL Server\MSSQL15.SQLEXPRESS\MSSQL\Backup',
    'C:\Program Files\Microsoft SQL Server\MSSQL15.SQLEXPRESS\MSSQL\DATA'
)
$taskResults = foreach ($taskPath in $taskPaths) {
    if (-not (Test-Path -LiteralPath $taskPath -PathType Container)) {
        [pscustomobject]@{ Path=$taskPath; Exists=$false; ServiceSid=$taskSid; Rules=@() }
        continue
    }
    $taskAcl = Get-Acl -LiteralPath $taskPath
    $taskItem = Get-Item -LiteralPath $taskPath -Force
    $taskRules = @($taskAcl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier]) |
        ForEach-Object {
            [pscustomobject]@{
                Sid=$_.IdentityReference.Value
                Rights=$_.FileSystemRights.ToString()
                AccessType=$_.AccessControlType.ToString()
                Inheritance=$_.InheritanceFlags.ToString()
                Propagation=$_.PropagationFlags.ToString()
                Inherited=$_.IsInherited
            }
        })
    [pscustomobject]@{
        Path=$taskPath; Exists=$true; ServiceSid=$taskSid; Rules=$taskRules
        AclProtected=$taskAcl.AreAccessRulesProtected
        IsReparsePoint=[bool]($taskItem.Attributes -band [IO.FileAttributes]::ReparsePoint)
        CapturedAtUtc=[DateTime]::UtcNow.ToString('O')
    }
}
$taskResults | ConvertTo-Json -Depth 6
