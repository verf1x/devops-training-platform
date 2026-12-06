param(
    [Parameter(Mandatory, Position = 0)]
    [ValidateSet('start', 'reset', 'stop')]
    [string]$Action
)

$ErrorActionPreference = 'Stop'
$timeout = if ($Action -ne 'stop' -and $env:SAINT_JOHN_START_TIMEOUT_SECONDS) { $env:SAINT_JOHN_START_TIMEOUT_SECONDS } else { '120' }
if ($timeout -notmatch '^[1-9][0-9]{0,2}$' -or [int]$timeout -gt 900) {
    [Console]::Error.WriteLine('SAINT_JOHN_START_TIMEOUT_SECONDS must be an integer from 1 to 900.')
    exit 2
}
$clock = [System.Diagnostics.Stopwatch]::StartNew()
$deadline = [int]$timeout * 1000
$project = if ($env:COMPOSE_PROJECT_NAME) { $env:COMPOSE_PROJECT_NAME } else { 'saint-john' }
if ($project -cnotmatch '^[a-z0-9][a-z0-9_-]*$') {
    [Console]::Error.WriteLine('COMPOSE_PROJECT_NAME must start with a lowercase letter or digit and use lowercase letters, digits, hyphens or underscores.')
    exit 2
}

$dockerCommand = Get-Command docker -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $dockerCommand) {
    [Console]::Error.WriteLine('Docker Compose is unavailable. Install Compose v2 using the setup in README.md.')
    exit 1
}
$compose = @('compose', '--project-name', $project, '-f', 'compose.yaml')
$attempt = [Guid]::NewGuid().ToString('N')
$attemptLabel = "org.devops-training.saint-john.attempt=$attempt"
$lockLabel = "org.devops-training.saint-john.lock-owner=$attempt"
$journal = "${project}_journal"
$lock = "${project}_saint_john_lock"
$claimStarted = $false
$attemptStarted = $false
$keepLock = $false

function Invoke-Docker([string[]]$Arguments, [string]$Failure) {
    $remaining = $deadline - $clock.ElapsedMilliseconds
    if ($remaining -le 0) { throw [TimeoutException]::new($Failure) }

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $dockerCommand.Source
    $startInfo.WorkingDirectory = $PSScriptRoot
    $startInfo.Arguments = $Arguments -join ' '
    $startInfo.EnvironmentVariables['SAINT_JOHN_ATTEMPT'] = $attempt
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $process = [System.Diagnostics.Process]::Start($startInfo)
    try {
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $timedOut = -not $process.WaitForExit([int]$remaining)
        if ($timedOut) {
            $processId = $process.Id
            if (-not $process.HasExited) {
                try { taskkill.exe /PID $processId /T /F 2>$null | Out-Null } catch {}
            }
            if (-not $process.WaitForExit(3000)) {
                $script:keepLock = $true
                throw "Could not stop Docker process $processId. Verify that it has exited before retrying."
            }
        }
        if (-not $stdout.Wait(1000) -or -not $stderr.Wait(1000)) {
            $script:keepLock = $true
            throw 'Docker output did not close. Verify that all Docker processes from this command have exited.'
        }
        if ($stderr.Result) { [Console]::Error.Write($stderr.Result) }
        if ($timedOut) { throw [TimeoutException]::new($Failure) }
        if ($process.ExitCode -ne 0) { throw $Failure }
        $stdout.Result.Trim()
    } finally {
        $process.Dispose()
    }
}

function Undo-Start {
    try {
        $containers = (Invoke-Docker @('container', 'ls', '--all', '--quiet', '--no-trunc', '--filter', "label=$attemptLabel") 'Could not list containers.') -split '\r?\n'
        foreach ($container in $containers) {
            if (-not $container) { continue }
            try {
                $null = Invoke-Docker @('container', 'rm', '--force', $container) 'Could not remove container.'
            } catch {
                [Console]::Error.WriteLine("Remaining container for instance ${project}: $container")
            }
        }
    } catch {
        [Console]::Error.WriteLine("Could not verify container cleanup for instance $project. Inspect containers with label $attemptLabel.")
    }
    try {
        $volume = Invoke-Docker @('volume', 'ls', '--quiet', '--filter', "label=$attemptLabel") 'Could not list volumes.'
        if ($volume -eq $journal) {
            try {
                $null = Invoke-Docker @('volume', 'rm', $journal) 'Could not remove the journal volume.'
            } catch {
                [Console]::Error.WriteLine("Remaining volume for instance ${project}: $journal")
            }
        }
    } catch {
        [Console]::Error.WriteLine("Could not verify cleanup of volume $journal. Check Docker before retrying.")
    }
}

function Get-JournalVolume {
    Invoke-Docker @('volume', 'ls', '--quiet', '--filter', "label=com.docker.compose.project=$project",
        '--filter', 'label=com.docker.compose.volume=journal') "Could not verify volume $journal."
}

$status = 0
try {
    $null = Invoke-Docker @('compose', 'version') 'Docker Compose is unavailable. Install Compose v2 using the setup in README.md.'
    $composeHelp = Invoke-Docker @('compose', 'up', '--help') 'Could not read Compose options. Check Docker and retry.'
    if ($composeHelp -notmatch '(?m)^\s+--wait\s') { throw 'Compose does not support up --wait. Update Docker Compose v2.' }
    $engineMessage = 'Docker Engine for Linux containers is unavailable. Start it and check access from this terminal.'
    $engine = Invoke-Docker @('info', '--format', '{{.OSType}}') $engineMessage
    if ($engine -ne 'linux') { throw $engineMessage }

    $claimStarted = $true
    $null = Invoke-Docker @('volume', 'create', '--label', $lockLabel, $lock) "Could not create instance lock $lock."
    $owned = Invoke-Docker @('volume', 'ls', '--quiet', '--filter', "label=$lockLabel") "Could not verify instance lock $lock."
    if ($owned -ne $lock) { throw "Instance $project is locked by another lifecycle command. Check lock $lock before retrying." }

    if ($Action -in 'reset', 'stop') {
        $removed = Invoke-Docker ($compose + @('down')) "Could not remove resources for instance $project."
        if ($removed) { [Console]::Out.WriteLine($removed) }
        if ((Get-JournalVolume) -eq $journal) {
            $null = Invoke-Docker @('volume', 'rm', $journal) "Could not remove volume $journal."
        }
    }
    if ($Action -ne 'stop') {
        $attemptStarted = $true
        $null = Invoke-Docker @('volume', 'create', '--label', "com.docker.compose.project=$project",
            '--label', 'com.docker.compose.volume=journal', '--label', $attemptLabel, $journal) "Could not prepare volume $journal."
        if ((Get-JournalVolume) -ne $journal) { throw "Volume $journal is not assigned to this instance. Choose a different project name." }
        $started = Invoke-Docker ($compose + @('up', '--build', '--no-recreate', '--detach', '--wait')) "Start failed for instance $project. See the Docker error above."
        if ($started) { [Console]::Out.WriteLine($started) }
        $container = Invoke-Docker ($compose + @('ps', '--quiet', 'lab')) "Could not identify the container for instance $project."
        $null = Invoke-Docker @('container', 'update', '--cpus', '0.5', '--memory', '128m', '--memory-swap', '256m',
            '--pids-limit', '64', $container) "Could not apply resource limits for instance $project."
        Write-Output 'From the package directory, connect with:'
        Write-Output "  docker compose --project-name $project -f compose.yaml exec --user learner lab sh"
    }
} catch [TimeoutException] {
    [Console]::Error.WriteLine("Start timed out after $timeout seconds for instance $project. $($_.Exception.Message)")
    $status = 124
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    $status = 1
} finally {
    if (-not $keepLock -and $status -ne 0 -and $attemptStarted) {
        $deadline = $clock.ElapsedMilliseconds + 20000
        Undo-Start
    }
    if ($claimStarted -and $keepLock) {
        [Console]::Error.WriteLine("Instance lock retained: $lock. Check the Docker process and resources before removing it.")
    } elseif ($claimStarted) {
        $deadline = $clock.ElapsedMilliseconds + 5000
        try {
            $owned = Invoke-Docker @('volume', 'ls', '--quiet', '--filter', "label=$lockLabel") "Could not verify instance lock $lock."
            if ($owned -eq $lock) {
                $null = Invoke-Docker @('volume', 'rm', $lock) "Could not remove instance lock $lock."
            }
        } catch {
            [Console]::Error.WriteLine("$($_.Exception.Message) Check Docker before retrying.")
        }
    }
}
exit $status
