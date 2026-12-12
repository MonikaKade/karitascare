$ErrorActionPreference = "Stop"

$projectId = "karitascare-autoassign-test"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\")).Path
$runId = [guid]::NewGuid().ToString("N")
$tempRoot = Join-Path ([IO.Path]::GetTempPath()) "karitascare-autoassign-$runId"
$configPath = Join-Path $root ".firebase.autoassign.$runId.json"
$stdoutPath = Join-Path $tempRoot "emulator.stdout.log"
$stderrPath = Join-Path $tempRoot "emulator.stderr.log"
$emulator = $null

function Test-PortAvailable([int]$port) {
  $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Parse("127.0.0.1"), $port)
  try {
    $listener.Start()
    return $true
  } catch {
    return $false
  } finally {
    $listener.Stop()
  }
}

function Wait-ForPort([int]$port, [int]$timeoutSeconds = 30) {
  $deadline = (Get-Date).AddSeconds($timeoutSeconds)
  while ((Get-Date) -lt $deadline) {
    if (-not (Test-PortAvailable $port)) { return }
    Start-Sleep -Milliseconds 250
  }
  throw "Timed out waiting for port 127.0.0.1:$port."
}

function Wait-ForFunction([string]$url, [int]$timeoutSeconds = 60) {
  $deadline = (Get-Date).AddSeconds($timeoutSeconds)
  $lastError = "no response"
  Add-Type -AssemblyName System.Net.Http
  $client = [System.Net.Http.HttpClient]::new()
  while ((Get-Date) -lt $deadline) {
    try {
      $content = [System.Net.Http.StringContent]::new('{"data":{}}', [Text.Encoding]::UTF8, "application/json")
      $response = $client.PostAsync($url, $content).GetAwaiter().GetResult()
      $raw = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
      $body = $raw | ConvertFrom-Json
      if ($body.error.status) { return }
      $lastError = "HTTP $([int]$response.StatusCode): $raw"
    } catch {
      $lastError = $_.Exception.Message
    }
    Start-Sleep -Milliseconds 500
  }
  $client.Dispose()
  throw "Timed out waiting for autoAssignCourier readiness at $url. Last response: $lastError"
}

function Stop-ProcessTree([int]$rootPid, [DateTime]$rootStartTime) {
  $processes = @(Get-CimInstance Win32_Process)
  $root = $processes | Where-Object { [int]$_.ProcessId -eq $rootPid } | Select-Object -First 1
  if ($null -eq $root -or [string]::IsNullOrWhiteSpace($root.ExecutablePath) -or
      -not (Test-Path -LiteralPath $root.ExecutablePath) -or
      -not ($root.CommandLine -match "firebase")) {
    return
  }
  try {
    $rootCreationTime = [Management.ManagementDateTimeConverter]::ToDateTime($root.CreationDate)
  } catch {
    return
  }
  if ([Math]::Abs(($rootCreationTime - $rootStartTime).TotalSeconds) -gt 2) { return }

  $pending = [Collections.Generic.Queue[int]]::new()
  $pending.Enqueue($rootPid)
  $descendants = [Collections.Generic.List[int]]::new()
  while ($pending.Count -gt 0) {
    $parent = $pending.Dequeue()
    foreach ($child in $processes | Where-Object { $_.ParentProcessId -eq $parent }) {
      if ([string]::IsNullOrWhiteSpace($child.ExecutablePath) -or
          -not (Test-Path -LiteralPath $child.ExecutablePath)) { continue }
      try {
        $childCreationTime = [Management.ManagementDateTimeConverter]::ToDateTime($child.CreationDate)
      } catch {
        continue
      }
      if ($childCreationTime -lt $rootStartTime) { continue }
      $descendants.Add([int]$child.ProcessId)
      $pending.Enqueue([int]$child.ProcessId)
    }
  }
  foreach ($childPid in ($descendants | Sort-Object -Descending -Unique)) {
    Stop-Process -Id $childPid -Force -ErrorAction SilentlyContinue
  }
  Stop-Process -Id $rootPid -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 500
}

try {
  New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null

  $portSets = @(
    @{ auth = 19099; firestore = 18080; functions = 15001; hub = 14400; logging = 14500 },
    @{ auth = 19109; firestore = 18090; functions = 15011; hub = 14410; logging = 14510 },
    @{ auth = 19119; firestore = 18100; functions = 15021; hub = 14420; logging = 14520 }
  )
  $ports = $null
  foreach ($candidate in $portSets) {
    if (($candidate.Values | ForEach-Object { Test-PortAvailable $_ }) -notcontains $false) {
      $ports = $candidate
      break
    }
  }
  if ($null -eq $ports) { throw "No isolated port set is available." }

  $config = [ordered]@{
    functions = @(@{ source = "functions"; codebase = "default"; ignore = @("node_modules", ".git") })
    emulators = [ordered]@{
      auth = @{ port = $ports.auth }
      firestore = @{ port = $ports.firestore }
      functions = @{ port = $ports.functions }
      hub = @{ port = $ports.hub }
      logging = @{ port = $ports.logging }
      ui = @{ enabled = $false }
    }
  }
  $config | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $configPath -Encoding UTF8

  $functionsUrl = "http://127.0.0.1:$($ports.functions)/$projectId/asia-southeast2/autoAssignCourier"
  $oldFirestore = $env:FIRESTORE_EMULATOR_HOST
  $oldAuth = $env:FIREBASE_AUTH_EMULATOR_HOST
  $oldProject = $env:GCLOUD_PROJECT
  $oldFunctionsUrl = $env:FUNCTIONS_EMULATOR_URL
  $env:FIRESTORE_EMULATOR_HOST = "127.0.0.1:$($ports.firestore)"
  $env:FIREBASE_AUTH_EMULATOR_HOST = "127.0.0.1:$($ports.auth)"
  $env:GCLOUD_PROJECT = $projectId
  $env:FUNCTIONS_EMULATOR_URL = $functionsUrl

  $firebase = (Get-Command firebase.cmd -ErrorAction Stop).Source
  $emulator = Start-Process -FilePath $firebase -ArgumentList @(
    "emulators:start", "--only", "auth,firestore,functions", "--project", $projectId,
    "--config", $configPath
  ) -WorkingDirectory $root -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath -PassThru -WindowStyle Hidden
  $emulatorStartTime = $emulator.StartTime

  Wait-ForPort $ports.auth
  Wait-ForPort $ports.firestore
  Wait-ForPort $ports.functions
  Wait-ForFunction $functionsUrl

  $log = Get-Content $stdoutPath -Raw
  if ($log -notmatch "Loaded functions definitions from source:.*autoAssignCourier") {
    throw "autoAssignCourier was not found in Functions Emulator startup log."
  }

  npm run build
  if ($LASTEXITCODE -ne 0) { throw "Functions build failed with exit code $LASTEXITCODE." }
  node (Join-Path $PSScriptRoot "lib\autoAssignCourierTest.js")
  if ($LASTEXITCODE -ne 0) { throw "autoAssignCourier test failed with exit code $LASTEXITCODE." }
} finally {
  if ($null -ne $emulator) {
    Stop-ProcessTree $emulator.Id $emulatorStartTime
  }
  if ($null -ne $oldFirestore) { $env:FIRESTORE_EMULATOR_HOST = $oldFirestore } else { Remove-Item Env:FIRESTORE_EMULATOR_HOST -ErrorAction SilentlyContinue }
  if ($null -ne $oldAuth) { $env:FIREBASE_AUTH_EMULATOR_HOST = $oldAuth } else { Remove-Item Env:FIREBASE_AUTH_EMULATOR_HOST -ErrorAction SilentlyContinue }
  if ($null -ne $oldProject) { $env:GCLOUD_PROJECT = $oldProject } else { Remove-Item Env:GCLOUD_PROJECT -ErrorAction SilentlyContinue }
  if ($null -ne $oldFunctionsUrl) { $env:FUNCTIONS_EMULATOR_URL = $oldFunctionsUrl } else { Remove-Item Env:FUNCTIONS_EMULATOR_URL -ErrorAction SilentlyContinue }
  if (Test-Path -LiteralPath $tempRoot) {
    Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
  }
  if (Test-Path -LiteralPath $configPath) {
    Remove-Item -LiteralPath $configPath -Force -ErrorAction SilentlyContinue
  }
}
