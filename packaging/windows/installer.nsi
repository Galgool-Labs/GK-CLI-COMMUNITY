Unicode true
RequestExecutionLevel user
SetCompressor zlib
!include "FileFunc.nsh"
!include "LogicLib.nsh"
!ifndef VERSION
!error "Define VERSION, PACKAGE, SOURCE and OUTPUT at build time"
!endif
Name "GK-CLI Community"
OutFile "${OUTPUT}"
InstallDir "$LOCALAPPDATA\Programs\GK-CLI-Community"
ShowInstDetails show
ShowUninstDetails show
Page directory
Page instfiles
UninstPage uninstConfirm
UninstPage instfiles
Var CommandName
Var Manager
Var BinDirectory
Var PathMode
Var Parameters
Function .onInit
 StrCpy $CommandName "gkc"
 StrCpy $Manager "standalone"
 StrCpy $BinDirectory "$PROFILE\.local\bin"
 StrCpy $PathMode "User"
 ${GetParameters} $Parameters
 ClearErrors
 ${GetOptions} $Parameters "/CommandName=" $0
 ${IfNot} ${Errors}
  StrCpy $CommandName $0
 ${EndIf}
 ClearErrors
 ${GetOptions} $Parameters "/ManagedBy=" $0
 ${IfNot} ${Errors}
  StrCpy $Manager $0
 ${EndIf}
 ClearErrors
 ${GetOptions} $Parameters "/BinDirectory=" $0
 ${IfNot} ${Errors}
  StrCpy $BinDirectory $0
 ${EndIf}
 ClearErrors
 ${GetOptions} $Parameters "/PathMode=" $0
 ${IfNot} ${Errors}
  StrCpy $PathMode $0
 ${EndIf}
 ; Controller ValidateSet rejects invalid values before mutation.
FunctionEnd
Section
 ${If} $PathMode == "User"
  ReadRegStr $0 HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\GalgoolLabs.GKCLICommunity" "InstallLocation"
  ReadRegStr $1 HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\GalgoolLabs.GKCLICommunity" "DisplayName"
  ${If} $1 != ""
  ${AndIf} $0 != $INSTDIR
   SetErrorLevel 1
   Abort "An existing installer owns another directory. Update it in place."
  ${EndIf}
 ${EndIf}
 InitPluginsDir
 SetOutPath "$PLUGINSDIR\package"
 File /r "${PACKAGE}/*"
 SetOutPath "$PLUGINSDIR"
 File "${SOURCE}/bootstrap.ps1"
 File "${SOURCE}/controller.ps1"
 nsExec::ExecToLog '"$SYSDIR\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -File "$PLUGINSDIR\bootstrap.ps1" -ControllerRoot "$INSTDIR" -Package "$PLUGINSDIR\package" -CommandName "$CommandName" -Manager "$Manager" -BinDirectory "$BinDirectory" -PathMode "$PathMode"'
 Pop $0
 ${If} $0 != 0
  SetErrorLevel 1
  MessageBox MB_OK|MB_ICONSTOP "Installation failed. See details. PowerShell 7 must be installed separately. Existing settings are preserved." /SD IDOK
  Abort
 ${EndIf}
 SetOutPath "$INSTDIR"
 File "${SOURCE}/bootstrap.ps1"
 File "${SOURCE}/controller.ps1"
 WriteUninstaller "$INSTDIR\Uninstall.exe"
 File "${SOURCE}/uninstall-controller.ps1"
 ${If} $PathMode == "User"
 WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\GalgoolLabs.GKCLICommunity" "InstallLocation" "$INSTDIR"
 WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\GalgoolLabs.GKCLICommunity" "DisplayName" "GK-CLI Community"
 WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\GalgoolLabs.GKCLICommunity" "DisplayVersion" "${VERSION}"
 WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\GalgoolLabs.GKCLICommunity" "Publisher" "Galgool Labs"
 WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\GalgoolLabs.GKCLICommunity" "UninstallString" '$\"$INSTDIR\Uninstall.exe$\"'
 WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\GalgoolLabs.GKCLICommunity" "QuietUninstallString" '$\"$INSTDIR\Uninstall.exe$\" /S'
 WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\GalgoolLabs.GKCLICommunity" "NoModify" 1
 WriteRegDWORD HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\GalgoolLabs.GKCLICommunity" "NoRepair" 1
 ${EndIf}
SectionEnd
Section "Uninstall"
 ; Read only the owned controller receipt; never recursively remove user releases/settings.
 nsExec::ExecToLog '"$SYSDIR\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -File "$INSTDIR\uninstall-controller.ps1"'
 Pop $0
 ${If} $0 != 0
  SetErrorLevel 1
  Abort
 ${EndIf}
 ReadRegStr $0 HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\GalgoolLabs.GKCLICommunity" "InstallLocation"
 ${If} $0 == $INSTDIR
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\GalgoolLabs.GKCLICommunity"
 ${EndIf}
 Delete "$INSTDIR\bootstrap.ps1"
 Delete "$INSTDIR\controller.ps1"
 Delete "$INSTDIR\uninstall-controller.ps1"
 Delete "$INSTDIR\controller.json"
 Delete "$INSTDIR\Uninstall.exe"
 RMDir "$INSTDIR"
SectionEnd
