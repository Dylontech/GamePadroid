#define AppName "GamePadroid"
#define DriverName "ViGEmBus_1.22.0_x64_x86_arm64.exe"
#define DriverUrl "https://github.com/nefarius/ViGEmBus/releases/download/v1.22.0/ViGEmBus_1.22.0_x64_x86_arm64.exe"
#define DriverSha256 "89220a7865076b342892f98865f3499fb7c4cfd673159e89d352c360fd014c6a"

[Setup]
AppId={{C7F5E9A3-CB8A-43AF-9231-2D010CB7A18F}
AppName={#AppName}
AppPublisher=Dylontech
DefaultDirName={autopf}\GamePadroid
DefaultGroupName=GamePadroid
DisableDirPage=yes
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
PrivilegesRequired=admin
OutputDir=..\dist
OutputBaseFilename=GamePadroid-Setup-Windows-x64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
UninstallDisplayIcon={app}\GamePadroid-Windows-x64.exe

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "Crear un acceso directo en el escritorio"; GroupDescription: "Accesos directos:"; Flags: unchecked
Name: "downloadvigem"; Description: "Descargar el instalador oficial de ViGEmBus (necesario para usar mandos virtuales)"; GroupDescription: "Controlador opcional:"; Flags: unchecked

[Files]
Source: "..\dist\GamePadroid-Windows-x64.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\GamePadroid"; Filename: "{app}\GamePadroid-Windows-x64.exe"
Name: "{autodesktop}\GamePadroid"; Filename: "{app}\GamePadroid-Windows-x64.exe"; Tasks: desktopicon

[Run]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; \
    Parameters: "-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command ""$ErrorActionPreference = 'Stop'; [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; $destination = Join-Path '{app}' '{#DriverName}'; Invoke-WebRequest -UseBasicParsing -Uri '{#DriverUrl}' -OutFile $destination; $actual = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant(); if ($actual -ne '{#DriverSha256}') {{ Remove-Item -LiteralPath $destination -Force; throw 'La verificacion SHA-256 de ViGEmBus fallo.' }}"""; \
    StatusMsg: "Descargando y verificando ViGEmBus desde su publicacion oficial..."; \
    Flags: runhidden waituntilterminated; \
    Tasks: downloadvigem
