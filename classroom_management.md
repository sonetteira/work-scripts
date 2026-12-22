# Powershell scripts for managing classroom50 classrooms

## Download all assignment submissions

Replace CLASSROOM, ORG and LAB-# with the correct values and run:

```powershell
gh teacher download <ORG> <CLASSROOM> <LAB-#>
```

## Lock all classroom assignments

Replace CLASSROOM and ORG with the correct values and run:

```powershell
$clsmr = "<CLASSROOM>"
$org = "<ORG>"
$asmts = gh teacher assignment list $org $clsmr
foreach ($asmt in $asmts) {
    gh teacher assignment lock $org $clsmr $asmt
}
```

## Copy labs into new classroom
To do

## Convert classroom users to outside collaborators

Get all archived classrooms
```powershell
gh teacher classroom list $org --all | 
    Where-Object { $_ -match '.*(archived\)$)' } | 
    Set-Content classrooms.txt
```

List all classroom members (use just for review)
```powershell
$clsmr = "<CLASSROOM>"
$org = "<ORG>"
gh teacher roster list $org $clsrm > members.txt
```

The following converts organization members, not just classroom students.
It skips organization owners. Authenticate `gh` as an organization owner
with permission to manage organization members (for a classic token,
`admin:org`). The first step exports all current organization members; pending
invitations are not included.

Conversion removes organization and team membership. Repository access can
change: review [GitHub's conversion documentation](https://docs.github.com/en/rest/orgs/outside-collaborators#convert-an-organization-member-to-outside-collaborator)
before proceeding. Existing repository-level permissions can still grant
significant access; conversion does not necessarily reduce those permissions.

1.  List all student usernames

```powershell
$clsmr = "<CLASSROOM>"
$org = "<ORG>"
$roster = gh teacher roster list $org $clsrm --json
$students = ($roster | ConvertFrom-Json) | 
    Where-Object {($_.role -eq "student")}
$students.username > members.txt
```

2. Review the file and remove every account that should remain a member.
   Keep the organization header and one username per line. Owners are also
   skipped automatically.

3. Run the conversion after reviewing the file. The script asks for the
   organization name before making changes and stops on the first error.

    ```powershell
    $reviewFile = ".\members.txt"

    $me = gh api user --jq '.login'
    if ($LASTEXITCODE -ne 0) { throw "Could not identify the authenticated user." }
    $myRole = gh api "orgs/$org/memberships/$me" --jq '.role'
    if ($LASTEXITCODE -ne 0 -or $myRole -ne "admin") {
        throw "Authenticate as an organization owner before converting."
    }

    $lines = @(Get-Content -LiteralPath $reviewFile)
    $members = @($lines | Select-Object 
        ForEach-Object { $_.Trim() } | Where-Object { $_ })

    foreach ($member in $members) {
        $role = gh api "orgs/$org/memberships/$member" --jq '.role'
        if ($LASTEXITCODE -ne 0) { throw "Could not check membership for $member. Stopping." }
        if ($role -eq "admin") {
            Write-Host "Skipped owner: $member"
            continue
        }
        if ($role -ne "member") { throw "Unexpected role for ${member}: $role. Stopping." }

        $response = @(gh api --include --method PUT "orgs/$org/outside_collaborators/$member")
        if ($LASTEXITCODE -ne 0) { throw "Conversion failed for $member. Stopping." }
        if (-not ($response | Where-Object { $_ -match '^HTTP/\S+\s+204(?:\s|$)' })) {
            throw "Conversion of $member did not return HTTP 204. Check its status before continuing: $($response -join ' ')"
        }
        Write-Host "Converted: $member (HTTP 204)"
    }
    ```

4. Review all remaining org members

```powershell
gh api --paginate orgs/$org/members --jq '.[].login'
```