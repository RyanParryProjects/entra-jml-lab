# Entra JML Lab: joiner, mover, leaver with group-based licensing and a Graph PowerShell script

A hands-on lab in a personal Microsoft 365 trial tenant. I took one test user through the whole **joiner, mover, leaver** lifecycle using **security groups** and **group-based licensing**, read the effect in the Entra **sign-in** and **audit** logs, and then scripted the joiner step with the **Microsoft Graph PowerShell SDK**.

The point of the lab: access should follow the person's role, come from group membership rather than hand-assigned licences, and be taken away cleanly when they leave, with logs to prove each step.

```mermaid
flowchart LR
    A[Joiner: create user, add to SG-LAB-JML-USERS] --> B[Licence arrives via the group]
    B --> C[Mover: Sales to Finance, new group first, old group second]
    C --> D[Leaver: disable, revoke sessions, remove from groups]
    D --> E[Blocked sign-in proves it]
    A --> F[Joiner scripted in PowerShell]
```

## Environment

| Item | Detail |
|---|---|
| Tenant | Personal Microsoft 365 Business Premium trial (lab only) |
| Groups | `SG-LAB-JML-USERS` (Sales) and `SG-LAB-JML-FINANCE`, both plain Security groups with Assigned membership |
| Licence | Microsoft 365 Business Premium (includes Entra ID P1, which group-based licensing needs), assigned **to the groups** in the Microsoft 365 admin center |
| Test user | Sam Carter, a fictional lab user |
| Tools | Entra admin center (Users, Groups, Authentication methods, Sign-in logs, Audit logs), Microsoft 365 admin center, Windows PowerShell 5.1, Microsoft Graph PowerShell SDK 2.42 (`Microsoft.Graph.Users`, `Microsoft.Graph.Groups`) |

## 1. Joiner: create the user and let the group do the rest

I created the two groups first. For both, **"Microsoft Entra roles can be assigned to the group" is set to No**, which cannot be changed after creation, so the groups can never become a route to admin roles.

Then I created Sam Carter with a job title, department, company name and an auto-generated password.

| Create user: basics | Create user: review (password masked) |
|---|---|
| ![Create user basics](screenshots/01-Create-User-Basics.png) | ![Create user review](screenshots/02-Create-User-Review.png) |

Sam is a direct member of `SG-LAB-JML-USERS`:

![Group members](screenshots/03-Group-Members-SG-LAB-JML-USERS.png)

**Usage location matters.** A user cannot be licensed without one. It lives under *Settings* on the Properties page and is separate from *Office location* (I filled in the wrong one first and caught it on the review page).

![Identity properties](screenshots/04-Sam-Properties-Identity.png)

![Job information and usage location](screenshots/05-Sam-Properties-Job-Info-Usage-Location.png)

Business Premium was assigned to `SG-LAB-JML-USERS` in the Microsoft 365 admin center (Entra only lets you *view* licence assignments; the banner on the Licenses page says so). I have not included that screenshot because it lists other users in the tenant. Sam's own pages show the result: the licence is **Inherited (SG-LAB-JML-USERS)**, not assigned directly.

| Groups | Licences |
|---|---|
| ![Sam's groups](screenshots/06-Sam-Groups-SG-LAB-JML-USERS.png) | ![Licence inherited from the group](screenshots/07-Sam-Licence-Inherited-From-Group.png) |

Before the licence was in place, Outlook on the web gave an error for Sam because the account had no mailbox licence (I did not keep a screenshot of that error).

### Sign-in and MFA

I signed in as Sam to Outlook on the web. MFA was required (the tenant has Microsoft's managed "MFA for all users" policy enforced), so I registered **Microsoft Authenticator** for him at first sign-in.

![Authentication methods](screenshots/08-Sam-Authentication-Methods.png)

The sign-in log shows the earlier failed attempts and then successful sign-ins to Outlook on the web. The failures carry error **50126** (wrong password; I had to reset it), the successes show **Multifactor authentication** as the requirement.

![Failures then success](screenshots/09-Sam-Signin-Logs-Failures-Then-Success.png)

![MFA and Conditional Access columns](screenshots/10-Sam-Signin-Logs-MFA-And-CA-Columns.png)

Details of one successful sign-in:

| Basic info (MFA completed) | Authentication details |
|---|---|
| ![Success basic info](screenshots/11-Signin-Success-Basic-Info.png) | ![Success authentication details](screenshots/12-Signin-Success-Authentication-Details.png) |

| Conditional Access tab (enforced) | Report-only tab |
|---|---|
| ![Conditional Access tab](screenshots/13-Signin-Success-Conditional-Access.png) | ![Report-only tab](screenshots/14-Signin-Success-Report-only.png) |

And one of the failures, for comparison (wrong password, so no Conditional Access policy was evaluated):

![Failed sign-in 50126](screenshots/15-Signin-Failure-50126-Basic-Info.png)

## 2. Mover: Sales to Finance without a gap

Sam moves from Sales to Finance. The order matters, because the licence comes from the group:

1. Update his department (Sales to Finance).
2. Give `SG-LAB-JML-FINANCE` the same Business Premium licence **before** removing anyone from the old group.
3. Add Sam to `SG-LAB-JML-FINANCE`. At this point he is licensed through both groups.
4. Remove Sam from `SG-LAB-JML-USERS`. The licence stays, now inherited from Finance only.

If I had removed him from the Sales group first, the licence would have dropped until the new group caught up.

| Department now Finance | In the Finance group only |
|---|---|
| ![Department Finance](screenshots/16-Mover-Properties-Department-Finance.png) | ![Groups after the move](screenshots/17-Mover-Groups-Finance-Only.png) |

![Licence now inherited from the Finance group](screenshots/18-Mover-Licence-Inherited-From-Finance.png)

The audit log records the sequence and the licence changes made by Microsoft's group-based licensing service (the "Initiated by" column is blacked out because it shows my admin account):

![Audit log for the move](screenshots/19-Mover-Audit-Log-Sequence.png)

## 3. Leaver: disable, revoke, remove, prove

For the leaver I did these in order on Sam's account:

1. **Disabled the account** (Account enabled = No).
2. **Revoked sessions**, because disabling an account does not necessarily end a session that is already signed in. Revoking invalidates his refresh tokens.
3. **Removed him from `SG-LAB-JML-FINANCE`**, which removed the group-based licence.

| Overview: account disabled, 0 licences | Properties: Account enabled = No |
|---|---|
| ![Leaver overview](screenshots/20-Leaver-Overview-Account-Disabled.png) | ![Account enabled No](screenshots/21-Leaver-Properties-Account-Enabled-No.png) |

| Groups: Finance membership gone | Licences: none |
|---|---|
| ![Groups after leaving](screenshots/22-Leaver-Groups-Finance-Removed.png) | ![No licences](screenshots/23-Leaver-Licences-None-Assigned.png) |

The audit log shows the whole leaver sequence: disable account, the session revoke, removal from the group, and the licence changes that followed.

![Leaver audit log](screenshots/24-Leaver-Audit-Log-Disable-Revoke-Removal.png)

### Proof: the blocked sign-in

I then tried to sign in as Sam in a private window. Microsoft refused it at the password screen. The message says "locked", but this is the standard wording for a **disabled** account; a real lockout from bad passwords is a different thing.

![Blocked sign-in screen](screenshots/25-Leaver-Blocked-Signin-Screen.png)

The sign-in log records it as a failure with error **50057** and the reason **"The user account is disabled."**

| Tenant sign-in log | Failure details |
|---|---|
| ![Sign-in log with 50057](screenshots/26-Leaver-Signin-Logs-Error-50057.png) | ![50057 details](screenshots/27-Leaver-Signin-Failure-Details-Account-Disabled.png) |

## 4. The joiner as a script

`scripts/New-JmlJoiner.ps1` repeats the joiner step with the Microsoft Graph PowerShell SDK. It:

- checks you are connected to Graph with `User.ReadWrite.All` and `Group.ReadWrite.All`, and stops if not;
- looks up the target group and requires exactly one match;
- **refuses to create the user if the address already exists**;
- creates the user with job title, department, company name, **usage location**, and a random temporary password with change-at-next-sign-in;
- adds the user to the group, so group-based licensing assigns the licence;
- supports **`-WhatIf`** for a dry run;
- copies the temporary password to the clipboard and **never prints it**, so it cannot end up in a screenshot or a transcript.

Setup on a fresh Windows laptop (Windows PowerShell 5.1):

```powershell
Set-ExecutionPolicy RemoteSigned -Scope CurrentUser
Install-Module Microsoft.Graph.Users, Microsoft.Graph.Groups -Scope CurrentUser
Connect-MgGraph -Scopes "User.ReadWrite.All","Group.ReadWrite.All"
```

Dry run first, then the real run:

```powershell
.\New-JmlJoiner.ps1 -GivenName "Test" -Surname "Joiner" -JobTitle "Sales Coordinator" -Department "Sales" -WhatIf
.\New-JmlJoiner.ps1 -GivenName "Test" -Surname "Joiner" -JobTitle "Sales Coordinator" -Department "Sales"
```

| Dry run | Real run |
|---|---|
| ![Dry run](screenshots/28-Script-DryRun-WhatIf.png) | ![Real run](screenshots/29-Script-Real-Run-Output.png) |

I checked the result in Entra: the user exists and is enabled, the job title, department and usage location are set, the user is in `SG-LAB-JML-USERS`, and Business Premium arrived on its own, inherited from the group.

| Overview | Properties |
|---|---|
| ![Script-created user overview](screenshots/30-Script-User-Overview.png) | ![Script-created user properties](screenshots/31-Script-User-Properties.png) |

| Groups | Licences |
|---|---|
| ![Script-created user groups](screenshots/32-Script-User-Groups.png) | ![Script-created user licence](screenshots/33-Script-User-Licence-Inherited.png) |

## Limitations

- **Only the joiner is scripted.** The mover and the leaver were done by hand in the portal.
- **The mover changed the department but not the job title**, so Sam's title still says Sales Coordinator in the mover screenshots. A real mover would update both.
- **Group-based licensing here ran on trial licences.** The trial seats end shortly after this lab, and one paid licence cannot cover a whole group, so the working state is captured in the screenshots rather than left running.
- **The leaver is not a full offboarding.** I did not convert or delete the mailbox, hand over data, or remove the account; the account is disabled, de-licensed and out of its groups.
- **No HR source, dynamic groups, access reviews or lifecycle workflows.** Those need other licences or a source system, so group membership is changed by an administrator.
- **Test sign-ins came from a personal, unmanaged browser,** and Sam's password was reset by an admin during the lab. The temporary password in the script run was never used.
- The script is a lab script: it has a duplicate-user check and a dry-run mode, but no logging to file, no bulk input and no error handling beyond stopping on the first failure.

## What I learned

- Licences belong to **groups**; people get them by membership. That is what makes a mover or leaver a one-line change instead of a hunt through assignments.
- For a mover, **add the new group (and its licence) before removing the old one**, or the licence can drop in between.
- **Usage location** is required before a licence can be assigned, and it is a different field from Office location.
- **Disabling is not the end.** Revoke sessions as well, then remove group membership so the licence is released.
- Error **50057** is how a disabled account looks in the sign-in log, and the **audit log** is where group and licence changes are recorded (it can lag the portal by a few minutes).
- A script that creates accounts should check for duplicates, offer a dry run, and **never print a password**.
- On a new Windows laptop, PowerShell's default policy blocks scripts and signed modules; setting `RemoteSigned` for my user only fixed it without changing the machine.

---

*All screenshots are redacted with black boxes (admin account name, IP addresses, tenant IDs and other users' names). This is a lab tenant with fictional users; no production data is involved.*
