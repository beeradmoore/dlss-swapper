; DLL compiled from https://github.com/aranor01/FindProcDLL
!addplugindir /x86-ansi "plugins\x86-ansi"
!addplugindir /x86-unicode "plugins\x86-unicode"

!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "StrContains.nsh"
!include "FileFunc.nsh"

; define name of installer
OutFile "installer.exe"

!define UNINST_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\DLSS Swapper"

!define UninstLog "uninstall.log"
Var UninstLog

Var DEFAULT_INSTALL_PATH

!macro NormalizeInstDir
  StrLen $2 $INSTDIR
  ${If} $2 > 3
    StrCpy $1 $INSTDIR "" -1
    ${If} $1 == "\"
      StrCpy $INSTDIR $INSTDIR -1
    ${EndIf}
  ${EndIf}
!macroend

!macro EnsureDlssInstallDir
  !insertmacro NormalizeInstDir
  ${StrContains} $0 "dlss" $INSTDIR
  ${If} $0 == ""
    StrCpy $1 $INSTDIR "" -1
    ${If} $1 == "\"
      StrCpy $1 "DLSS Swapper"
      StrCpy $INSTDIR "$INSTDIR$1"
    ${Else}
      StrCpy $INSTDIR "$INSTDIR\DLSS Swapper"
    ${EndIf}
  ${EndIf}
!macroend

; Delete only files and empty directories recorded in uninstall.log (never recursively deleting INSTDIR).
!macro RemoveLoggedFilesFromInstDir
  !define _RLF_ID ${__LINE__}
  Push $R0
  Push $R1
  SetFileAttributes "$INSTDIR\${UninstLog}" NORMAL
  ClearErrors
  FileOpen $UninstLog "$INSTDIR\${UninstLog}" r
  ${IfNot} ${Errors}
    StrCpy $R1 -1
    _rlf_count_${_RLF_ID}:
      ClearErrors
      FileRead $UninstLog $R0
      IntOp $R1 $R1 + 1
      StrCpy $R0 $R0 -2
      Push $R0
      IfErrors 0 _rlf_count_${_RLF_ID}
    Pop $R0

    _rlf_loop_${_RLF_ID}:
      StrCmp $R1 0 _rlf_done_${_RLF_ID}
      Pop $R0
      ${If} $R0 != ""
        IfFileExists "$INSTDIR\$R0\*.*" _rlf_dir_${_RLF_ID} 0
        IfFileExists "$INSTDIR\$R0" _rlf_file_${_RLF_ID} _rlf_next_${_RLF_ID}
        _rlf_dir_${_RLF_ID}:
          RMDir "$INSTDIR\$R0"
          Goto _rlf_next_${_RLF_ID}
        _rlf_file_${_RLF_ID}:
          Delete "$INSTDIR\$R0"
        _rlf_next_${_RLF_ID}:
      ${EndIf}
      IntOp $R1 $R1 - 1
      Goto _rlf_loop_${_RLF_ID}
    _rlf_done_${_RLF_ID}:
    FileClose $UninstLog
  ${EndIf}
  Delete "$INSTDIR\${UninstLog}"
  Pop $R1
  Pop $R0
  !undef _RLF_ID
!macroend

Function .onInit
  ; Default install location (without trailing backslash).
  StrCpy $DEFAULT_INSTALL_PATH "$PROGRAMFILES64\DLSS Swapper"

  ; Preserve an explicit command-line /D=... target; otherwise reuse existing InstallLocation or default.
  ${If} $INSTDIR == ""
    StrCpy $INSTDIR "$DEFAULT_INSTALL_PATH"
    ClearErrors
    ReadRegStr $0 SHCTX "${UNINST_KEY}" "InstallLocation"
    ${IfNot} ${Errors}
      ${If} $0 != ""
        StrCpy $INSTDIR "$0"
      ${EndIf}
    ${EndIf}
  ${EndIf}
  !insertmacro NormalizeInstDir

  FindProcDLL::FindProc "DLSS Swapper.exe"

  StrCmp $R0 0 NotRunning
    MessageBox MB_OK|MB_ICONEXCLAMATION "DLSS Swapper is currently running. Please close it before continuing with installation." /SD IDOK
  NotRunning:
FunctionEnd

; On uninstall, confirm you want to remove downloaded/imported DLSS files.
Function un.onInit
  
  FindProcDLL::FindProc "DLSS Swapper.exe"
  StrCmp $R0 0 NotRunning
    MessageBox MB_OK|MB_ICONSTOP "DLSS Swapper is currently running. Please close it before attempting to uninstall." /SD IDOK
    SetErrorLevel 2
    Quit
  NotRunning:

  MessageBox MB_YESNO "Are you sure you want to uninstall $(^Name)?$\r$\n$\r$\nThis will also remove downloaded and imported files. Changes to your games will remain as they are." /SD IDYES IDYES NoAbort
    Abort
  NoAbort:
FunctionEnd

; Install directory should have "dlss" in it, if not we should add it. 
; See issue #169 for what the consequences are if a user selects a directory
; to install to which already contains other files.
Function .onVerifyInstDir
  !insertmacro EnsureDlssInstallDir
FunctionEnd

; Block installing over a portable folder (StoredData present, or existing app without uninstall.log)
; before entering the InstFiles page so interactive users can pick a separate folder safely.
Function OnDirectoryPageLeave
  !insertmacro NormalizeInstDir
  ${StrContains} $0 "dlss" $INSTDIR
  ${If} $0 == ""
    !insertmacro EnsureDlssInstallDir
    MessageBox MB_OK "Install path updated to $INSTDIR"
  ${EndIf}

  IfFileExists "$INSTDIR\StoredData\*.*" PortableBlocked 0
  IfFileExists "$INSTDIR\StoredData" PortableBlocked 0
  IfFileExists "$INSTDIR\DLSS Swapper.exe" 0 DirectorySafe
    IfFileExists "$INSTDIR\${UninstLog}" DirectorySafe UnmanagedBlocked

  PortableBlocked:
    MessageBox MB_OK|MB_ICONSTOP 'Cannot install into "$INSTDIR" because it contains a portable StoredData folder.$\r$\n$\r$\nInstalling over a portable folder is blocked to protect your database, settings, and downloaded/imported DLLs. Back up StoredData or choose a separate installation folder.'
    Abort

  UnmanagedBlocked:
    MessageBox MB_OK|MB_ICONSTOP 'Cannot install into "$INSTDIR" because it contains an existing portable or unmanaged copy of DLSS Swapper (missing ${UninstLog}).$\r$\n$\r$\nPlease choose a separate installation folder.'
    Abort

  DirectorySafe:
FunctionEnd


; This is disabled until I can figure out how to make it launch as admin
; Used to launch DLSS Swapper after install is complete.
;Function LaunchLink
;  ExecShell "" "$SMPROGRAMS\DLSS Swapper.lnk"
;FunctionEnd


; For removing Start Menu shortcut in Windows 7
; RequestExecutionLevel user
RequestExecutionLevel highest


; App version information
Name "DLSS Swapper"
!define MUI_ICON "..\..\src\Assets\icon.ico"
!define MUI_VERSION "1.2.8.0"
!define MUI_PRODUCT "DLSS Swapper"
VIProductVersion "1.2.8.0"
VIAddVersionKey "ProductName" "DLSS Swapper"
VIAddVersionKey "ProductVersion" "1.2.8.0"
VIAddVersionKey "FileDescription" "DLSS Swapper installer"
VIAddVersionKey "FileVersion" "1.2.8.0"

; Pages
!insertmacro MUI_PAGE_WELCOME
!define MUI_PAGE_CUSTOMFUNCTION_LEAVE OnDirectoryPageLeave
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
 

; These indented statements modify settings for MUI_PAGE_FINISH
!define MUI_FINISHPAGE_NOAUTOCLOSE
;!define MUI_FINISHPAGE_RUN
;!define MUI_FINISHPAGE_RUN_CHECKED
;!define MUI_FINISHPAGE_RUN_TEXT "Launch now"
;!define MUI_FINISHPAGE_RUN_FUNCTION "LaunchLink"
!insertmacro MUI_PAGE_FINISH


; Uninstaller pages
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES


; Languages
!insertmacro MUI_LANGUAGE "English"


!macro CreateDirectoryToInstaller Path
  CreateDirectory "$INSTDIR\${Path}"
  FileWrite $UninstLog "${Path}$\r$\n"
!macroend


!macro AddFileToInstaller FileName FullFileName
  FileWrite $UninstLog "${FileName}$\r$\n"
  File "/oname=${FileName}" "${FullFileName}"
!macroend

 
; start default section — run all safety checks before creating $INSTDIR or touching uninstall.log
Section

  ; Enforce "dlss" path safety even on silent /S /D=... installs.
  !insertmacro EnsureDlssInstallDir

  FindProcDLL::FindProc "DLSS Swapper.exe"
  StrCmp $R0 0 NotRunning
    MessageBox MB_OK|MB_ICONSTOP "DLSS Swapper is currently running. Please close it and run the installer again." /SD IDOK
    SetErrorLevel 2
    Quit
  NotRunning:

  ; Hard guard: never overwrite or clean a folder containing portable StoredData.
  IfFileExists "$INSTDIR\StoredData\*.*" BlockPortableData 0
  IfFileExists "$INSTDIR\StoredData" BlockPortableData 0
  Goto CheckExistingApp

  BlockPortableData:
    MessageBox MB_OK|MB_ICONSTOP 'Cannot install into "$INSTDIR" because it contains a portable StoredData folder.$\r$\n$\r$\nBack up StoredData and install DLSS Swapper into a separate directory.' /SD IDOK
    SetErrorLevel 3
    Quit

  CheckExistingApp:
  ; Check if an existing DLSS Swapper binary is already present in $INSTDIR.
  IfFileExists "$INSTDIR\DLSS Swapper.exe" ExistingAppFound FreshInstall

  ExistingAppFound:
    ; Reject portable or unmanaged installs that lack an installer-generated uninstall.log.
    IfFileExists "$INSTDIR\${UninstLog}" ExistingManagedInstall 0
      MessageBox MB_OK|MB_ICONSTOP 'Cannot install into "$INSTDIR" because it contains an existing portable or unmanaged copy of DLSS Swapper (missing ${UninstLog}).$\r$\n$\r$\nPlease choose a separate installation directory.' /SD IDOK
      SetErrorLevel 3
      Quit

  ExistingManagedInstall:
    ; If INSTDIR is the default, don't bother prompting to make the upgrade experience easier for existing users.
    StrCmp $INSTDIR $DEFAULT_INSTALL_PATH UpgradeManagedInstall PromptUpgradeCustomPath

    PromptUpgradeCustomPath:
      ; Prompt if it is ok to upgrade the existing managed directory. This is true by default on silent installs.
      MessageBox MB_YESNO|MB_ICONEXCLAMATION 'The directory "$INSTDIR" already exists. Existing app will be uninstalled. Your existing imported and downloaded DLLs will remain. Do you want to continue?' /SD IDYES IDYES UpgradeManagedInstall
      Quit

    UpgradeManagedInstall:
      ; Remove only files and empty directories recorded by the previous NSIS install.
      !insertmacro RemoveLoggedFilesFromInstDir

  FreshInstall:

  CreateDirectory "$INSTDIR"
  SetOutPath $INSTDIR
  FileOpen $UninstLog "$INSTDIR\${UninstLog}" w

  ; Adds files from list that was auto-generated by build_Installer.ps1
  !include "FileList.nsh"
  
  ; create the uninstaller
  WriteUninstaller "$INSTDIR\uninstall.exe"
  FileWrite $UninstLog "uninstall.exe$\r$\n"

  ; Close the log file off and set it as a readonly hidden system file.
  FileClose $UninstLog
  SetFileAttributes "$INSTDIR\${UninstLog}" READONLY|SYSTEM|HIDDEN

  ; Calculate install size. This will be updated in app to include data from LOCALAPPDATA\DLSS Swapper
  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  IntFmt $0 "0x%08X" $0
  
  # create a shortcut named "new shortcut" in the start menu programs directory
  # point the new shortcut at the program uninstaller
  CreateShortcut "$SMPROGRAMS\DLSS Swapper.lnk" "$INSTDIR\DLSS Swapper.exe"

  WriteRegStr SHCTX "${UNINST_KEY}" "DisplayName" "DLSS Swapper"
  WriteRegStr SHCTX "${UNINST_KEY}" "DisplayVersion" "1.2.8.0"
  WriteRegStr SHCTX "${UNINST_KEY}" "Publisher" "beeradmoore"
  WriteRegStr SHCTX "${UNINST_KEY}" "DisplayIcon" "$\"$INSTDIR\DLSS Swapper.exe$\""
  WriteRegStr SHCTX "${UNINST_KEY}" "UninstallString" "$\"$INSTDIR\uninstall.exe$\""
  WriteRegStr SHCTX "${UNINST_KEY}" "QuietUninstallString" "$\"$INSTDIR\uninstall.exe$\" /S"
  WriteRegStr SHCTX "${UNINST_KEY}" "InstallLocation" $INSTDIR
  WriteRegDWORD SHCTX "${UNINST_KEY}" "EstimatedSize" "$0"
SectionEnd


; uninstaller section start
Section "Uninstall"

  ;Can't uninstall if uninstall log is missing!
  IfFileExists "$INSTDIR\${UninstLog}" +3
    MessageBox MB_OK|MB_ICONSTOP "${UninstLog} not found.$\r$\nUninstallation cannot proceed." /SD IDOK
      Abort

  !insertmacro RemoveLoggedFilesFromInstDir
  RMDir "$INSTDIR"

  ; Remove downloaded and imported DLSS dlls.
  RMDir /r "$LOCALAPPDATA\DLSS Swapper\"
  
  ; Remove registry keys
  DeleteRegKey SHCTX "${UNINST_KEY}"

  ; Remove start menu shortcut.
  Delete "$SMPROGRAMS\DLSS Swapper.lnk"

SectionEnd
