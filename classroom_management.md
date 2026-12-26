# Powershell scripts for managing classroom50 classrooms

## Download all assignment submissions

Replace CLASSROOM, ORG and LAB-# with the correct values and run:

```powershell
gh teacher download <ORG> <CLASSROOM> <LAB-#>
```

## Copy assignments into new classroom

Run this to copy assignments from one classroom to another. If the original has locked assignments, uncomment the last line to unlock them. If the loop already ran, just run the unlock line again, don't recopy the assignments.

```powershell
$src_clsrm = "<SOURCE_CLASSROOM>"
$trg_clsrm = "<TARGET_CLASSROOM>"
$org = "<ORG>"
$asmts = gh teacher assignment list $org $clsrm
foreach ($asmt in $asmts) {
    gh teacher assignment reuse $org $asmt --from $src_clsrm --to $trg_clsrm
    # optionally unlock the assignments (only if they were locked originally)
    # gh teacher assignment lock $org $trg_clsrm $asmt --unlock
}
```

## Lock all classroom assignments

Replace CLASSROOM and ORG with the correct values and run:

```powershell
$clsrm = "<CLASSROOM>"
$org = "<ORG>"
$asmts = gh teacher assignment list $org $clsrm
foreach ($asmt in $asmts) {
    gh teacher assignment lock $org $clsrm $asmt
}
```

## Archive a classroom
```powershell
$clsrm = "<CLASSROOM>"
$org = "<ORG>"
gh teacher classroom archive $org $clsrm
```

## Convert classroom users to outside collaborators

Get all archived classrooms
```powershell
$org = "<ORG>"
gh teacher classroom list $org --all | 
    Where-Object { $_ -match '.*(archived\)$)' } | 
    Set-Content classrooms.txt
```

List all classroom members (use just for review)
```powershell
$clsrm = "<CLASSROOM>"
gh teacher roster list $org $clsrm > members.txt
```

The following converts organization members, not just classroom students.
It skips organization owners. The list of members to convert is pulled from a given classroom's roster, but the conversion doesn't double check roles. Students will retain access to any repo they had originally. Archiving these repos will mitigate this access. See [archive org repos](./powershell_archive_org_repos.md).

Recommend viewing and cancelling failed invitations as well.

1.  List all student usernames - pulls student usernames from a classroom roster. Excludes teacher, TA, other roles. Writes to members.txt

```powershell
$roster = gh teacher roster list $org $clsrm --json
$students = ($roster | ConvertFrom-Json) | 
    Where-Object {($_.role -eq "student")}
$students.username > members.txt
```

2. Review the file and remove usernames that should not be converted.
   Keep the organization header and one username per line. Org owners are also
   skipped automatically.

3. Run the conversion after reviewing the file. The script asks for the
   organization name before making changes and stops on the first error.

    ```powershell
    $reviewFile = ".\members.txt"

    $members = @(Get-Content -LiteralPath $reviewFile)

    foreach ($member in $members) {
        $role = gh api "orgs/$org/memberships/$member" --jq '.role'
        if ($LASTEXITCODE -ne 0) { 
            Write-Host "Previous error caused by: could not check membership for $member. Skipping."
            continue
        }
        if ($role -eq "admin") {
            Write-Host "Skipped owner: $member"
            continue
        }
        if ($role -ne "member") { 
            Write-Host "Unexpected role for ${member}: $role. Skipping."
            continue
        }

        $response = @(gh api --include --method PUT "orgs/$org/outside_collaborators/$member")
        if ($LASTEXITCODE -ne 0) { 
            throw "Conversion failed for $member. Stopping." 
        }
        if (-not ($response | Where-Object { $_ -match '^HTTP/\S+\s+204(?:\s|$)' })) {
            throw "Conversion of $member did not return HTTP 204. Check its status before continuing: $($response -join ' ')"
        }
        Write-Host "Converted: $member (HTTP 204)"
    }
    ```

4. Review all remaining org members (use this in place of step 1 to list usernames if no classroom roster is available.)

`gh api --paginate orgs/$org/members --jq '.[].login'`

5. List failed invitations

`gh api /orgs/$org/failed_invitations`

6. Cancel all failed invitations 

This whole thing is pretty unnecessary. It's not hard to do this using the web browser view. This is just to prove it can be done. It's very slow.

```powershell
# pull and delete failed invitations (excludes failed outside collaborator invitations)
$finvites = gh api /orgs/$org/failed_invitations
$accounts = $finvites | ConvertFrom-Json
$ids = $accounts.id

foreach($id in $ids) {
    $response = @(gh api --include --method DELETE /orgs/$org/invitations/$id)
    if ($LASTEXITCODE -ne 0) { throw "Cancellation failed for $id. Stopping." }
    if (-not ($response | Where-Object { $_ -match '^HTTP/\S+\s+204(?:\s|$)' })) {
        throw "Cancellation of $id did not return HTTP 204. Check its status before continuing: $($response -join ' ')"
    }
    Write-Host "Cancelled: $id (HTTP 204)"
}

# pull all archived repos in the org
$repos = gh api --paginate "/orgs/$org/repos?per_page=1000"
$archived_repos = ($repos | ConvertFrom-Json) |
    Where-Object {($_.archived -eq "True")}
$repo_names = $archived_repos.name
# use this to go through all the repos, not just archived ones
# $all_repos = $repos | ConvertFrom-JSON
# $repo_names = $all_repos.name

foreach($repo in $repo_names) {
    # pull and delete failed inviations to a specific repo
    $invites = gh api "repos/$org/$repo/invitations"
    $finvites = ($invites | ConvertFrom-Json) | Where-Object {($_.expired  -eq "True")}
    $ids = $finvites.id

    foreach($id in $ids) {
        $response = @(gh api --include --method DELETE repos/$org/$repo/invitations/$id)
        if ($LASTEXITCODE -ne 0) { 
            Write-Host "Cancellation failed for $id. Skipping." 
            continue
        }
        if (-not ($response | Where-Object { $_ -match '^HTTP/\S+\s+204(?:\s|$)' })) {
            Write-Host "Cancellation of $id did not return HTTP 204. Check its status: $($response -join ' ')"
            continue
        }
        Write-Host "Cancelled: $id (HTTP 204)"
    }
}
```



## Documentation/References
- https://github.com/foundation50/classroom50/wiki/CLI-Teacher-Guide
https://github.com/foundation50/classroom50/wiki/gh-teacher
- https://docs.github.com/en/rest/orgs/outside-collaborators?apiVersion=2026-03-10#convert-an-organization-member-to-outside-collaborator 