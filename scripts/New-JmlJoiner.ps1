<#
.SYNOPSIS
    Joiner step of the JML lab: creates a cloud user in Entra ID and adds them to a security group.

.DESCRIPTION
    Uses the Microsoft Graph PowerShell SDK (Microsoft.Graph.Users and Microsoft.Graph.Groups).
    - Checks you are connected to Microsoft Graph with the permissions it needs
    - Looks up the target security group (must exist and be unique)
    - Refuses to create the user if the UPN already exists
    - Creates the user with a random temporary password and "change at next sign-in"
    - Sets job title, department, company name and usage location (usage location is
      required before a licence can be assigned)
    - Adds the user to the group, so group-based licensing assigns the licence

    The temporary password is copied to the clipboard and is never printed to the console,
    so it cannot end up in a screenshot or a transcript. Hand it over through a secure
    channel and clear the clipboard afterwards.

.EXAMPLE
    Connect-MgGraph -Scopes "User.ReadWrite.All","Group.ReadWrite.All"
    .\New-JmlJoiner.ps1 -GivenName "Test" -Surname "Joiner" -JobTitle "Sales Coordinator" -Department "Sales" -WhatIf

.EXAMPLE
    .\New-JmlJoiner.ps1 -GivenName "Test" -Surname "Joiner" -JobTitle "Sales Coordinator" -Department "Sales"
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$GivenName,
    [Parameter(Mandatory)][string]$Surname,
    [Parameter(Mandatory)][string]$JobTitle,
    [Parameter(Mandatory)][string]$Department,
    [string]$Domain        = 'sinkstate.co.uk',
    [string]$CompanyName   = 'Sink State',
    [string]$UsageLocation = 'GB',
    [string]$GroupName     = 'SG-LAB-JML-USERS'
)

$ErrorActionPreference = 'Stop'

function New-TempPassword {
    # 16 random characters (no look-alikes) plus a symbol and digit to meet complexity rules
    $chars = (65..72) + (74..78) + (80..90) + (97..107) + (109..122) + (50..57) | ForEach-Object { [char]$_ }
    $bytes = New-Object byte[] 16
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($bytes)
    $rng.Dispose()
    (-join ($bytes | ForEach-Object { $chars[$_ % $chars.Count] })) + '#7'
}

# 1. Must be connected, with the scopes this script needs
$ctx = Get-MgContext
if (-not $ctx) {
    throw 'Not connected. Run: Connect-MgGraph -Scopes "User.ReadWrite.All","Group.ReadWrite.All"'
}
foreach ($scope in 'User.ReadWrite.All', 'Group.ReadWrite.All') {
    if ($ctx.Scopes -notcontains $scope) { throw "Missing Graph permission: $scope. Reconnect with it." }
}

# 2. Target group must exist exactly once
$group = @(Get-MgGroup -Filter "displayName eq '$GroupName'")
if ($group.Count -ne 1) { throw "Expected exactly one group named '$GroupName', found $($group.Count)." }

# 3. Build the identity and make sure it is not already taken
$nickname    = ('{0}.{1}' -f $GivenName, $Surname).ToLower() -replace '[^a-z0-9.]', ''
$upn         = "$nickname@$Domain"
$displayName = "$GivenName $Surname"

if (Get-MgUser -Filter "userPrincipalName eq '$upn'" -ErrorAction SilentlyContinue) {
    throw "User $upn already exists. Nothing was changed."
}

# 4. Create the user and add to the group
if ($PSCmdlet.ShouldProcess($upn, "Create user '$displayName' and add to '$GroupName'")) {
    $password = New-TempPassword

    $user = New-MgUser `
        -DisplayName       $displayName `
        -GivenName         $GivenName `
        -Surname           $Surname `
        -UserPrincipalName $upn `
        -MailNickname      $nickname `
        -AccountEnabled `
        -JobTitle          $JobTitle `
        -Department        $Department `
        -CompanyName       $CompanyName `
        -UsageLocation     $UsageLocation `
        -PasswordProfile   @{ Password = $password; ForceChangePasswordNextSignIn = $true }

    New-MgGroupMember -GroupId $group[0].Id -DirectoryObjectId $user.Id

    Set-Clipboard -Value $password
    $password = $null

    Write-Host ''
    Write-Host "Joiner created: $displayName <$upn>" -ForegroundColor Green
    Write-Host "  Job title  : $JobTitle"
    Write-Host "  Department : $Department"
    Write-Host "  Group      : $GroupName"
    Write-Host '  Password   : copied to clipboard (not shown). Deliver securely, then clear the clipboard.'
    Write-Host '  Licence    : arrives through group-based licensing; allow a minute or two.'
}
