# Installe ce qui manque (Python 3.12, Git, Flutter), puis lance l'app Toré
# dans Chrome avec le backend Render. Relançable : ce qui est présent est sauté.
# Avec -Demo : backend local et base fictive, sans aucun lien avec Render.
param([switch]$Demo)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$repo = Split-Path -Parent $PSScriptRoot
$app = Join-Path $repo 'tore\app'
$devDir = Join-Path $env:USERPROFILE 'develop'
$flutterDir = Join-Path $devDir 'flutter'
$api = 'https://tore-api.onrender.com'
$port = if ($Demo) { 7358 } else { 7357 }
$demoPort = 8010
$demoDir = Join-Path $env:LOCALAPPDATA 'ToreDemo'
$backend = Join-Path $repo 'tore-backend'
$server = $null

function Step($text) { Write-Host "`n==> $text" -ForegroundColor Yellow }
function Update-SessionPath {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
                [Environment]::GetEnvironmentVariable('Path', 'User')
}

function Test-PortBusy([int]$Number) {
    [bool](Get-NetTCPConnection -LocalPort $Number -State Listen -ErrorAction SilentlyContinue)
}
function Find-Python312 {
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312\python.exe'),
        (Join-Path $env:ProgramFiles 'Python312\python.exe')
    )
    foreach ($path in $candidates) { if (Test-Path $path) { return $path } }
    if (Get-Command py -ErrorAction SilentlyContinue) {
        $path = & py -3.12 -c 'import sys; print(sys.executable)'
        if ($LASTEXITCODE -eq 0) { return $path }
    }
    throw 'Python 3.12 est introuvable.'
}

try {
    if (Test-PortBusy $port) { throw "Toré tourne déjà sur le port $port. Ferme l'autre fenêtre avec q, puis relance." }
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        throw "winget est introuvable. Installe 'Programme d'installation d'application' depuis le Microsoft Store, puis relance."
    }

    Step 'Git'
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        winget install --id Git.Git -e --source winget
        Update-SessionPath
        if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw "Git n'a pas pu être installé." }
    }
    git --version

    Step 'Python 3.12'
    winget list --id Python.Python.3.12 -e --source winget | Out-Null
    if ($LASTEXITCODE -ne 0) {
        winget install --id Python.Python.3.12 -e --source winget
        if ($LASTEXITCODE -ne 0) { Write-Warning "Python n'a pas été installé. L'app peut quand même se lancer." }
        Update-SessionPath
    } else { Write-Host 'Déjà installé.' }

    Step 'Flutter'
    if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
        $marker = Join-Path $flutterDir '.tore-install-ok'
        if (-not (Test-Path $marker)) {
            if (Test-Path $flutterDir) {
                throw "Le dossier $flutterDir existe déjà mais semble incomplet. Renomme-le ou supprime-le, puis relance."
            }
            New-Item -ItemType Directory -Force -Path $devDir | Out-Null
            $index = Invoke-RestMethod 'https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json'
            $release = $index.releases |
                Where-Object { $_.hash -eq $index.current_release.stable -and $_.channel -eq 'stable' -and $_.archive -notmatch 'arm64' } |
                Select-Object -First 1
            if (-not $release) { throw 'Version stable de Flutter introuvable.' }
            $zip = Join-Path $env:TEMP (Split-Path -Leaf $release.archive)
            Write-Host "Téléchargement de Flutter $($release.version), plus d'1 Go. Laisse la fenêtre ouverte..."
            Invoke-WebRequest "$($index.base_url)/$($release.archive)" -OutFile $zip -UseBasicParsing
            if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne $release.sha256) { throw 'Téléchargement de Flutter corrompu. Relance le script.' }
            Write-Host 'Extraction...'
            & "$env:SystemRoot\System32\tar.exe" -xf $zip -C $devDir
            if ($LASTEXITCODE -ne 0) { throw "L'extraction de Flutter a échoué." }
            New-Item -ItemType File -Path $marker | Out-Null
            Remove-Item $zip
            # Cible Chrome uniquement : évite d'exiger le mode développeur Windows.
            & "$flutterDir\bin\flutter.bat" config --no-enable-windows-desktop
        }
        $env:Path = "$flutterDir\bin;$env:Path"
    }
    flutter --version
    if ($LASTEXITCODE -ne 0) { throw 'Flutter ne démarre pas.' }

    if ($Demo) {
        Step 'Backend de démo (local)'
        # Fenêtre fermée avec la croix la dernière fois : le backend de démo peut
        # tourner encore. On ne l'arrête que si c'est bien le nôtre.
        $pidFile = Join-Path $demoDir 'backend.pid'
        if (Test-Path $pidFile) {
            $old = Get-Process -Id ([int](Get-Content $pidFile)) -ErrorAction SilentlyContinue
            if ($old -and $old.Path -and $old.Path.StartsWith($demoDir)) {
                & "$env:SystemRoot\System32\taskkill.exe" /PID $old.Id /T /F | Out-Null
                Start-Sleep -Seconds 1
            }
            Remove-Item $pidFile
        }
        if (Test-PortBusy $demoPort) { throw "Le port $demoPort est déjà utilisé. Ferme l'autre démo, puis relance." }
        New-Item -ItemType Directory -Force -Path $demoDir | Out-Null
        $python = Join-Path $demoDir 'venv\Scripts\python.exe'
        if (-not (Test-Path $python)) {
            & (Find-Python312) -m venv (Join-Path $demoDir 'venv')
            if ($LASTEXITCODE -ne 0) { throw 'Création de l''environnement Python impossible.' }
        }
        Write-Host 'Dépendances du backend (long la première fois)...'
        & $python -m pip install --quiet --disable-pip-version-check -r (Join-Path $backend 'requirements.txt')
        if ($LASTEXITCODE -ne 0) { throw 'Installation des dépendances du backend impossible.' }

        # Variables valables pour cette fenêtre seulement.
        $env:DATABASE_URL = 'sqlite:///' + ((Join-Path $demoDir 'demo.db') -replace '\\', '/')
        $env:TORE_ENV = 'dev'
        $env:RUN_MIGRATIONS = '1'
        $env:TORE_CORS_ORIGINS = "http://localhost:$port"
        $env:TORE_UPLOAD_LOCAL_ROOT = Join-Path $demoDir 'uploads'
        $env:TORE_VALUE_PREDICTIONS_ENABLED = '1'   # crédits fictifs, démo seulement
        $env:TORE_EMAIL_OTP_DEV_MODE = '1'          # code affiché, aucun mail envoyé
        $env:SMTP_HOST = ''
        $env:BREVO_API_KEY = ''
        $env:PYTHONUTF8 = '1'

        Push-Location $backend
        try {
            & $python -m alembic upgrade head
            if ($LASTEXITCODE -ne 0) { throw 'Préparation de la base de démo impossible.' }
            & $python (Join-Path $repo 'scripts\seed_demo_home.py')
            if ($LASTEXITCODE -ne 0) { throw 'Remplissage de la base de démo impossible.' }
        } finally { Pop-Location }

        $log = Join-Path $demoDir 'backend.log'
        $server = Start-Process $python -PassThru -WindowStyle Hidden -WorkingDirectory $backend `
            -ArgumentList '-m', 'uvicorn', 'main:app', '--host', '127.0.0.1', '--port', "$demoPort" `
            -RedirectStandardError $log -RedirectStandardOutput (Join-Path $demoDir 'backend-out.log')
        Set-Content $pidFile $server.Id
        $api = "http://127.0.0.1:$demoPort"
        $ready = $false
        for ($i = 0; $i -lt 60 -and -not $ready -and -not $server.HasExited; $i++) {
            try { $ready = (Invoke-WebRequest "$api/healthz" -UseBasicParsing -TimeoutSec 5).StatusCode -eq 200 }
            catch { Start-Sleep -Seconds 1 }
        }
        if (-not $ready) {
            if (Test-Path $log) { Get-Content $log -Tail 20 }
            throw 'Le backend de démo ne démarre pas.'
        }
        Write-Host 'Backend de démo OK. Connexion par email : demo@example.com' -ForegroundColor Green
        # Relayé par web_dev_config.yaml.
        $appApi = "http://localhost:$port/demo-api"
    } else {
        Step 'Réveil du backend Render (environ une minute s''il dormait)'
        try {
            $r = Invoke-WebRequest "$api/healthz" -UseBasicParsing -TimeoutSec 150
            Write-Host "Backend OK ($($r.StatusCode))"
        } catch { Write-Warning "Le backend ne répond pas correctement : $($_.Exception.Message)" }
        # Relayé par web_dev_config.yaml.
        $appApi = "http://localhost:$port/tore-api"
    }

    Step 'Lancement de Toré dans Chrome (le premier lancement est lent)'
    Write-Host "Garde cette fenêtre ouverte. Appuie sur q pour arrêter l'app."
    Set-Location $app
    flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'flutter pub get a échoué.' }
    # Flutter sert l'app ; on l'ouvre nous-mêmes dans le Chrome habituel. Avec
    # « -d chrome », Chrome peut se refermer avant que Flutter s'y connecte.
    $opener = Start-Job -ArgumentList "http://localhost:$port" -ScriptBlock {
        param($url)
        $ProgressPreference = 'SilentlyContinue'
        $deadline = (Get-Date).AddMinutes(10)
        while ((Get-Date) -lt $deadline) {
            try {
                # main.dart.js n'est servi qu'une fois la compilation finie.
                $r = Invoke-WebRequest "$url/main.dart.js" -UseBasicParsing -TimeoutSec 20
                if ($r.StatusCode -eq 200) {
                    try { Start-Process 'chrome.exe' $url } catch { Start-Process $url }
                    return
                }
            } catch { }
            Start-Sleep -Seconds 2
        }
    }
    Write-Host "Chrome s'ouvrira tout seul. Sinon, ouvre http://localhost:$port" -ForegroundColor Green
    flutter run -d web-server --web-hostname localhost --web-port $port "--dart-define=TORE_API_BASE_URL=$appApi"
    $runCode = $LASTEXITCODE
    Stop-Job $opener
    Remove-Job $opener -Force
    if ($runCode -ne 0) { throw "flutter run s'est arrêté avec une erreur." }
} catch {
    Write-Host "`nERREUR : $($_.Exception.Message)" -ForegroundColor Red
    exit 1
} finally {
    # N'arrête que le backend de démo lancé par ce script.
    if ($server -and -not $server.HasExited) {
        & "$env:SystemRoot\System32\taskkill.exe" /PID $server.Id /T /F | Out-Null
    }
}
