#Requires -Version 7
$ErrorActionPreference='Stop'
. (Join-Path (Split-Path $PSScriptRoot) 'gk.ps1')
. (Join-Path (Split-Path $PSScriptRoot) 'modules/github.ps1')
$checks=0
function Check($Name,$Ok){if(!$Ok){throw "FAIL $Name"};$script:checks++;Write-Host "PASS $Name"}
function Get-Command {param($Name,$ErrorAction) if($Name -eq 'gh'){return @{Name='fixture-gh'}};Microsoft.PowerShell.Core\Get-Command $Name -ErrorAction SilentlyContinue}
$script:requests=@();$script:deny=$false
function Invoke-GkGh([string[]]$Arguments){
 $script:requests+=,@($Arguments)
 $endpoint=@($Arguments|Where-Object {$_ -match '^(user/repos|repos/)'})[0]
 if($endpoint -like 'user/repos*'){return ,@(@(@{full_name='sample/one';archived=$false;html_url='https://github.com/sample/one'}),@(@{full_name='sample/two';archived=$false;html_url='https://github.com/sample/two'}))}
 if($script:deny -and $endpoint -like 'repos/sample/two/*'){throw 'Synthetic permission denied'}
 if($endpoint -match '/pulls\?'){return ,@(@(@{number=1;created_at='2025-01-01T00:00:00Z';updated_at='2025-01-02T00:00:00Z';draft=$true;head=@{sha=('a'*40)};html_url='https://github.com/sample/one/pull/1'}))}
 if($endpoint -like '*/pulls/1'){return @{mergeable=$false;mergeable_state='blocked';draft=$true}}
 if($endpoint -like '*/check-runs*'){return ,@(@{check_runs=@(@{name='fixture';status='completed';conclusion='failure';html_url='https://github.com/sample/one/actions/runs/1'})})}
 if($endpoint -like '*/branches?*'){return ,@(@(@{name='old';protected=$true;commit=@{sha=('a'*40)}}),@(@{name='recent';protected=$false;commit=@{sha=('b'*40)}}))}
 if($endpoint -match '/commits/[ab]{40}$'){return @{commit=@{committer=@{date='2025-01-01T00:00:00Z'}};html_url='https://github.com/sample/one/commit/fixture'}}
 throw 'Unexpected fixture request'
}
$r=Get-GkGithubReport portfolio '' 1
Check 'portfolio pagination and cap coverage' ($r.repositories.Count -eq 2 -and $r.coverage.omitted -eq 1 -and $r.status -eq 'UNKNOWN')
Check 'verified merge observations preserve unknown requirements' ($r.pullRequests[0].blockers -match 'conflicts' -and $r.pullRequests[0].blockers -match 'requiredness UNKNOWN')
Check 'stale PR and CI evidence retained' ($r.pullRequests[0].stale -and $r.checks[0].url -match '^https://')
$script:deny=$true;$r=Get-GkGithubReport portfolio '' 2
Check 'partial permission is not full success' ($r.coverage.failed -eq 1 -and $r.coverage.completed -eq 1 -and $r.status -eq 'UNKNOWN')
$r=Get-GkGithubReport branches sample/one 1
Check 'branch cap and inactivity evidence' ($r.branches.Count -eq 1 -and $r.branches[0].inactive90Days -and $r.coverage.omitted -eq 1 -and $r.status -eq 'UNKNOWN')
Check 'all API reads specify GET and pagination where relevant' (@($script:requests|Where-Object {$_ -contains 'api' -and $_ -notcontains 'GET'}).Count -eq 0 -and @($script:requests|Where-Object {($_ -join ' ') -match 'per_page' -and $_ -notcontains '--paginate'}).Count -eq 0)
$before=$script:requests.Count;$r=Get-GkGithubReport pr 'sample/repo;bad'
Check 'repository injection rejected before API' ($r.status -eq 'UNKNOWN' -and $script:requests.Count -eq $before)
Write-Host "$checks GitHub MLP checks passed"
exit 0
