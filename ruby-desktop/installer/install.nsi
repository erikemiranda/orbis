Unicode true
RequestExecutionLevel user
SetCompressor /SOLID lzma
SetCompressorDictSize 32
CRCCheck force
ManifestDPIAware true
ShowInstDetails show
ShowUninstDetails show
AutoCloseWindow false

!ifndef PRODUCT
 !error "PRODUCT not defined"
!endif
!ifndef PAYLOAD
 !error "PAYLOAD not defined"
!endif
!ifndef OUTPUT
 !error "OUTPUT not defined"
!endif
!ifndef VERIFY_FILE
 !error "VERIFY_FILE not defined"
!endif
!ifndef BUILD_VERSION
 !define BUILD_VERSION "2.0.0-ruby-preview.1"
!endif
!ifndef FILE_VERSION
 !define FILE_VERSION "2.0.0.1"
!endif
!ifndef EST_KB
 !define EST_KB 0
!endif
!define ROOT_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\${PRODUCT}.Ruby"
!define ROOT_MARK "${PRODUCT}.Ruby.Installer.v1"
!define PAYLOAD_MARK "${PRODUCT}.Ruby.Payload.v1"

!include "MUI2.nsh"
!include "LogicLib.nsh"
!include "x64.nsh"
!include "WinVer.nsh"
!include "StrFunc.nsh"
${Using:StrFunc} StrCase
${Using:StrFunc} StrStr
${Using:StrFunc} UnStrCase
${Using:StrFunc} UnStrStr

Name "${PRODUCT} (Ruby)"
Caption "Instalação de ${PRODUCT}"
OutFile "${OUTPUT}"
InstallDir "$LOCALAPPDATA\Programs\${PRODUCT}Ruby"

; MUI2 applies its own defaults when the first page macro expands.
; Set its icon definitions explicitly so the original artwork survives.
!ifdef APP_ICON
 !define MUI_ICON "${APP_ICON}"
 !define MUI_UNICON "${APP_ICON}"
!endif

!if "${PRODUCT}" == "Mirandesk"
 !define BRAND_BG "080808"
 !define BRAND_TEXT "F5F5F5"
 !define BRAND_MUTED "969696"
 !define BRAND_ACCENT "FFFFFF"
 !define BRAND_ACCENT_TEXT "FFFFFF"
 !define BRAND_PANEL "141414"
 !define BRAND_WIZARD "brand/mirandesk-wizard.bmp"
 !define BRAND_HEADER "brand/mirandesk-header.bmp"
 !define BRAND_LINE "Um espaço para criar, organizar e trabalhar."
!else
 ; Match Orbis Light / Amber; use darker amber only for text contrast.
 !define BRAND_BG "F2F4F7"
 !define BRAND_TEXT "282F35"
 !define BRAND_MUTED "59636B"
 !define BRAND_ACCENT "AD864C"
 !define BRAND_ACCENT_TEXT "765727"
 !define BRAND_PANEL "EDEFF2"
 SetFont "Segoe UI" 9
 !define BRAND_WIZARD "brand/orbis-wizard.bmp"
 !define BRAND_HEADER "brand/orbis-header.bmp"
 !define BRAND_LINE "Seu workspace. Seu espaço. Seus dados."
!endif

!define MUI_BGCOLOR "${BRAND_BG}"
!define MUI_TEXTCOLOR "${BRAND_TEXT}"
; NSIS MUI2 bug #443: themed check/radio controls ignore SetCtlColors.
; Classic rendering for these controls only keeps their text legible.
!define MUI_FORCECLASSICCONTROLS
!define MUI_HEADERIMAGE
!define MUI_HEADERIMAGE_RIGHT
!define MUI_HEADERIMAGE_BITMAP "${BRAND_HEADER}"
!define MUI_WELCOMEFINISHPAGE_BITMAP "${BRAND_WIZARD}"
!define MUI_INSTFILESPAGE_COLORS "${BRAND_TEXT} ${BRAND_PANEL}"
!define MUI_ABORTWARNING
!define MUI_WELCOMEPAGE_TITLE "${PRODUCT} para Windows"
!define MUI_WELCOMEPAGE_TEXT "${BRAND_LINE}$\r$\n$\r$\nEsta instalação inclui todos os componentes necessários para o aplicativo nativo.$\r$\n$\r$\nVersão ${BUILD_VERSION}$\r$\n$\r$\nSeus dados e configurações permanecem intactos. Não é necessária uma conta de administrador."
!define MUI_FINISHPAGE_TITLE "Tudo pronto."
!define MUI_FINISHPAGE_RUN "$INSTDIR\app\${PRODUCT}.exe"
!define MUI_FINISHPAGE_RUN_TEXT "Abrir ${PRODUCT} agora"
!define MUI_FINISHPAGE_RUN_NOTCHECKED
!define MUI_FINISHPAGE_TEXT "${PRODUCT} foi instalado neste computador.$\r$\n$\r$\nAbra pelo menu Iniciar quando quiser. Seus projetos e configurações existentes permanecem intactos."
!define MUI_UNCONFIRMPAGE_TEXT_TOP "Remove o aplicativo e seus atalhos. Seus dados, projetos, credenciais e pasta NAS permanecem intactos."

!insertmacro MUI_PAGE_WELCOME
Page custom BrandOptions BrandOptionsLeave
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "PortugueseBR"

VIProductVersion "${FILE_VERSION}"
VIAddVersionKey /LANG=${LANG_PORTUGUESEBR} "ProductName" "${PRODUCT} Ruby"
VIAddVersionKey /LANG=${LANG_PORTUGUESEBR} "FileDescription" "Instalador Windows de ${PRODUCT}"
VIAddVersionKey /LANG=${LANG_PORTUGUESEBR} "CompanyName" "Erike Miranda"
VIAddVersionKey /LANG=${LANG_PORTUGUESEBR} "FileVersion" "${BUILD_VERSION}"
VIAddVersionKey /LANG=${LANG_PORTUGUESEBR} "ProductVersion" "${BUILD_VERSION}"
VIAddVersionKey /LANG=${LANG_PORTUGUESEBR} "LegalCopyright" "Erike Miranda"

Var BrandDialog
Var BrandShortcut
Var BrandShortcutChoice
Var Stage
Var Previous
Var MarkRead
Var MarkHandle
Var RunningResult
Var RunningOutput
Var RunningNeedle
Var LowerOutput
Var InstallMutex
Var MutexStatus

; Keep process checks local and read-only. Never stop or kill a running app.
; A same-name portable instance is also considered running, by design.
!macro CHECK_PROCESS EXENAME PREFIX
  nsExec::ExecToStack /TIMEOUT=12000 '"$SYSDIR\tasklist.exe" /NH /FO CSV /FI "IMAGENAME eq ${EXENAME}"'
  Pop $RunningResult
  Pop $RunningOutput
  StrCmp $RunningResult "0" 0 running_blocked
  !if "${PREFIX}" == "un."
    ${UnStrCase} $LowerOutput "$RunningOutput" "L"
    ${UnStrCase} $RunningNeedle "${EXENAME}" "L"
    ${UnStrStr} $RunningOutput "$LowerOutput" "$RunningNeedle"
  !else
    ${StrCase} $LowerOutput "$RunningOutput" "L"
    ${StrCase} $RunningNeedle "${EXENAME}" "L"
    ${StrStr} $RunningOutput "$LowerOutput" "$RunningNeedle"
  !endif
  StrCmp $RunningOutput "" 0 running_blocked
!macroend
!macro RUN_CHECK PREFIX
Function ${PREFIX}CheckRunning
running_retry:
  !insertmacro CHECK_PROCESS "${PRODUCT}.exe" "${PREFIX}"
  !insertmacro CHECK_PROCESS "${PRODUCT}-AI-Bridge.exe" "${PREFIX}"
!ifdef NEEDS_HOST
  !insertmacro CHECK_PROCESS "OrbisHost.exe" "${PREFIX}"
!endif
  StrCpy $RunningResult "ok"
  Return
running_blocked:
  MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "Feche ${PRODUCT} e o host local antes de prosseguir. Se já fechou, aguarde o encerramento e clique em Repetir. A instalação não encerra processos." /SD IDCANCEL IDRETRY running_retry
  StrCpy $RunningResult "blocked"
FunctionEnd
!macroend
!insertmacro RUN_CHECK ""
!insertmacro RUN_CHECK "un."

; Verify installer-owned marker before replacing/removing an existing app root.
!macro READ_MARKER PATH EXPECTED FAIL_LABEL
 ClearErrors
 FileOpen $MarkHandle "${PATH}" r
 IfErrors ${FAIL_LABEL}
 FileRead $MarkHandle $MarkRead
 FileClose $MarkHandle
 StrCmp $MarkRead "${EXPECTED}" +2
 Goto ${FAIL_LABEL}
!macroend
; Refuse redirecting root/app junctions or symbolic links. The profile's
; actual user data and network storage must never be an installation target.
!macro REJECT_REPARSE PATH FAIL_LABEL
 System::Call 'kernel32::GetFileAttributesW(w "${PATH}")i.r0'
 IntCmp $0 -1 ${FAIL_LABEL}
 IntOp $0 $0 & 0x400
 IntCmp $0 0 +2
 Goto ${FAIL_LABEL}
!macroend
!macro WRITE_MARKER PATH VALUE FAIL_LABEL
 ClearErrors
 FileOpen $MarkHandle "${PATH}" w
 IfErrors ${FAIL_LABEL}
 FileWrite $MarkHandle "${VALUE}"
 FileClose $MarkHandle
 IfErrors ${FAIL_LABEL}
 !insertmacro READ_MARKER "${PATH}" "${VALUE}" ${FAIL_LABEL}
!macroend

!macro OWN_INSTALL_MUTEX
  System::Call 'kernel32::CreateMutexW(p 0,i 0,w "Local\${PRODUCT}.Ruby.Setup")p.r0 ?e'
  Pop $MutexStatus
  StrCpy $InstallMutex $0
  StrCmp $InstallMutex "0" mutex_refused
  StrCmp $MutexStatus "183" mutex_refused mutex_ready
mutex_refused:
  MessageBox MB_OK|MB_ICONSTOP "Outra instalação de ${PRODUCT} está em andamento. Aguarde e tente novamente." /SD IDOK
  SetErrorLevel 2
  Abort
mutex_ready:
!macroend

Function .onInit
  SetShellVarContext current
  SetRegView 64
  ; Fixed install location even if command-line /D is supplied. Never point
  ; the installer at app data, the NAS or an arbitrary existing folder.
  StrCpy $INSTDIR "$LOCALAPPDATA\Programs\${PRODUCT}Ruby"
  StrCpy $BrandShortcutChoice ${BST_UNCHECKED}
  ${IfNot} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "Este instalador exige Windows de 64 bits." /SD IDOK
    SetErrorLevel 2
    Abort
  ${EndIf}
  ${IfNot} ${AtLeastWin10}
    MessageBox MB_OK|MB_ICONSTOP "Use Windows 10 ou Windows 11." /SD IDOK
    SetErrorLevel 2
    Abort
  ${EndIf}
  !insertmacro OWN_INSTALL_MUTEX
  Call CheckRunning
  StrCmp $RunningResult "ok" +3
  SetErrorLevel 2
  Abort
FunctionEnd

Section "${PRODUCT} Ruby (obrigatório)" Core
  SectionIn RO
  StrCpy $Stage ""
  StrCpy $Previous ""
  ; Existing root must already carry our installer marker.
  IfFileExists "$INSTDIR\." existing_root fresh_root
existing_root:
  !insertmacro REJECT_REPARSE "$INSTDIR" root_refused
  !insertmacro READ_MARKER "$INSTDIR\.ruby-install-owner" "${ROOT_MARK}" root_refused
  Goto root_ready
fresh_root:
  ClearErrors
  CreateDirectory "$INSTDIR"
  IfErrors root_failed
  ; Root marker is created only for a new dedicated installer directory.
  !insertmacro WRITE_MARKER "$INSTDIR\.ruby-install-owner" "${ROOT_MARK}" root_failed
root_ready:
  ; Existing app directory must also be recognized; do not remove unknown data.
  IfFileExists "$INSTDIR\app\." 0 prepare_stage
  !insertmacro REJECT_REPARSE "$INSTDIR\app" root_refused
  !insertmacro READ_MARKER "$INSTDIR\app\.ruby-payload-owner" "${PAYLOAD_MARK}" root_refused
prepare_stage:
  ClearErrors
  GetTempFileName $Stage "$INSTDIR"
  IfErrors stage_failed
  Delete "$Stage"
  ClearErrors
  CreateDirectory "$Stage"
  IfErrors stage_failed
  !insertmacro WRITE_MARKER "$Stage\.ruby-payload-owner" "${PAYLOAD_MARK}" stage_failed
  SetOutPath "$Stage"
  SetOverwrite on
  ClearErrors
  File /r "${PAYLOAD}/*"
  IfErrors install_payload_failed
  !include "${VERIFY_FILE}"
  ; Every package file is now present; generate the actual NSIS uninstaller
  ; inside the staged package, before making it active.
  ClearErrors
  WriteUninstaller "$Stage\Uninstall.exe"
  IfErrors install_payload_failed
  IfFileExists "$Stage\Uninstall.exe" 0 install_payload_failed
  SetOutPath "$INSTDIR"
  ; Recheck in case the application was opened during extraction.
  Call CheckRunning
  StrCmp $RunningResult "ok" 0 install_payload_failed
  IfFileExists "$INSTDIR\app\." 0 activate_stage
  ; Preserve the old package until the staged directory replaces it.
  ClearErrors
  GetTempFileName $Previous "$INSTDIR"
  IfErrors install_payload_failed
  Delete "$Previous"
  ClearErrors
  Rename "$INSTDIR\app" "$Previous"
  IfErrors prior_locked
activate_stage:
  ClearErrors
  Rename "$Stage" "$INSTDIR\app"
  IfErrors activate_failed
  StrCpy $Stage ""
  ; Register per-user uninstall entry and Start menu shortcut.
  ClearErrors
  WriteRegStr HKCU "${ROOT_KEY}" "DisplayName" "${PRODUCT} (Ruby)"
  WriteRegStr HKCU "${ROOT_KEY}" "DisplayVersion" "${BUILD_VERSION}"
  WriteRegStr HKCU "${ROOT_KEY}" "Publisher" "Erike Miranda"
  WriteRegStr HKCU "${ROOT_KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${ROOT_KEY}" "DisplayIcon" "$INSTDIR\app\${PRODUCT}.exe"
  WriteRegStr HKCU "${ROOT_KEY}" "UninstallString" '$\"$INSTDIR\app\Uninstall.exe$\"'
  WriteRegStr HKCU "${ROOT_KEY}" "QuietUninstallString" '$\"$INSTDIR\app\Uninstall.exe$\" /S'
  WriteRegDWORD HKCU "${ROOT_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${ROOT_KEY}" "NoRepair" 1
  WriteRegDWORD HKCU "${ROOT_KEY}" "EstimatedSize" ${EST_KB}
  ; Shortcut working directory is app directory (needed by OrbisHost startup).
  SetOutPath "$INSTDIR\app"
  CreateShortCut "$SMPROGRAMS\${PRODUCT} Ruby.lnk" "$INSTDIR\app\${PRODUCT}.exe" "" "$INSTDIR\app\${PRODUCT}.exe" 0
  IfErrors registration_failed
  ; Match Windows taskbar grouping for the branded main shortcut only.
  StrCpy $0 2
  ExecWait '"$INSTDIR\app\${PRODUCT}.exe" --stamp-shortcut "$SMPROGRAMS\${PRODUCT} Ruby.lnk"' $0
  ${If} $0 != 0
    DetailPrint "A identidade de barra de tarefas do atalho não pôde ser gravada. O atalho continua utilizável."
  ${EndIf}
  ClearErrors
  CreateShortCut "$SMPROGRAMS\${PRODUCT} Ruby - IA local.lnk" "$INSTDIR\app\${PRODUCT}-AI-Bridge.exe" "" "$INSTDIR\app\${PRODUCT}.exe" 0
  IfErrors registration_failed
  SetOutPath "$INSTDIR"
  ; The old marked package is no longer active. Remove only this package.
  StrCmp $Previous "" done_core
  !insertmacro READ_MARKER "$Previous\.ruby-payload-owner" "${PAYLOAD_MARK}" keep_previous
  RMDir /r "$Previous"
  Goto done_core
keep_previous:
  DetailPrint "A instalação anterior foi preservada porque seu marcador não foi reconhecido."
  Goto done_core

root_refused:
  MessageBox MB_OK|MB_ICONSTOP "A pasta de programa já contém dados que este instalador não reconhece. Nenhum arquivo foi substituído. Use o suporte para resolver essa instalação anterior." /SD IDOK
  SetErrorLevel 2
  Abort
root_failed:
  MessageBox MB_OK|MB_ICONSTOP "Não foi possível criar a pasta de instalação neste perfil do Windows." /SD IDOK
  SetErrorLevel 2
  Abort
stage_failed:
  MessageBox MB_OK|MB_ICONSTOP "Não foi possível preparar a pasta temporária da instalação." /SD IDOK
  SetErrorLevel 2
  Abort
prior_locked:
  StrCpy $Previous ""
  Goto install_payload_failed
activate_failed:
  StrCmp $Previous "" install_payload_failed
  ClearErrors
  Rename "$Previous" "$INSTDIR\app"
  IfErrors rollback_failed
  StrCpy $Previous ""
  Goto install_payload_failed
rollback_failed:
  MessageBox MB_OK|MB_ICONSTOP "Não foi possível concluir nem reativar a instalação anterior. A cópia anterior foi preservada em:$\r$\n$Previous" /SD IDOK
  SetErrorLevel 2
  Abort
install_payload_failed:
  SetOutPath "$INSTDIR"
  StrCmp $Stage "" payload_cleanup_done
  !insertmacro READ_MARKER "$Stage\.ruby-payload-owner" "${PAYLOAD_MARK}" payload_cleanup_done
  RMDir /r "$Stage"
payload_cleanup_done:
  MessageBox MB_OK|MB_ICONSTOP "Não foi possível completar a instalação. O aplicativo anterior e os dados permanecem preservados. Feche o app e tente novamente." /SD IDOK
  SetErrorLevel 2
  Abort
registration_failed:
  ; The staged app (including its uninstaller) is fully installed; leave it
  ; and any previous package intact rather than destroying usable binaries.
  MessageBox MB_OK|MB_ICONEXCLAMATION "O programa foi copiado, mas o Windows recusou parte do registro de instalação/atalhos. Abra $INSTDIR\app\${PRODUCT}.exe ou execute novamente o instalador." /SD IDOK
  SetErrorLevel 2
  Abort

done_core:
  SetOutPath "$INSTDIR\app"
SectionEnd

Section /o "Atalho na Área de Trabalho" DesktopShortcut
  SetShellVarContext current
  SetOutPath "$INSTDIR\app"
  ClearErrors
  CreateShortCut "$DESKTOP\${PRODUCT} Ruby.lnk" "$INSTDIR\app\${PRODUCT}.exe" "" "$INSTDIR\app\${PRODUCT}.exe" 0
  ${If} ${Errors}
    DetailPrint "Não foi possível criar o atalho opcional."
  ${Else}
    StrCpy $0 2
    ExecWait '"$INSTDIR\app\${PRODUCT}.exe" --stamp-shortcut "$DESKTOP\${PRODUCT} Ruby.lnk"' $0
    ${If} $0 != 0
      DetailPrint "A identidade de barra de tarefas do atalho não pôde ser gravada. O atalho continua utilizável."
    ${EndIf}
  ${EndIf}
  ClearErrors
SectionEnd

Function BrandOptions
  !insertmacro MUI_HEADER_TEXT "Personalize sua instalação" "02 / OPÇÕES"
  nsDialogs::Create 1018
  Pop $BrandDialog
  StrCmp $BrandDialog error 0 +2
  Abort
  SetCtlColors $BrandDialog "" "${BRAND_BG}"
  ${NSD_CreateLabel} 4u 5u 290u 16u "INSTALAÇÃO LOCAL  •  WINDOWS 64 BITS"
  Pop $0
  SetCtlColors $0 "${BRAND_ACCENT_TEXT}" "${BRAND_BG}"
  ${NSD_CreateLabel} 4u 29u 290u 30u "O aplicativo e seus componentes serão instalados para o seu usuário atual. O atalho no menu Iniciar é incluído automaticamente."
  Pop $0
  SetCtlColors $0 "${BRAND_TEXT}" "${BRAND_BG}"
  ${NSD_CreateCheckbox} 4u 69u 290u 18u "Criar atalho na Área de Trabalho"
  Pop $BrandShortcut
  System::Call 'UXTHEME::SetWindowTheme(p$BrandShortcut,w" ",w" ")'
  SetCtlColors $BrandShortcut "${BRAND_TEXT}" "${BRAND_BG}"
  ${NSD_SetState} $BrandShortcut $BrandShortcutChoice
  ${NSD_CreateLabel} 4u 102u 290u 14u "PRIVACIDADE E SEGURANÇA"
  Pop $0
  SetCtlColors $0 "${BRAND_ACCENT_TEXT}" "${BRAND_BG}"
  ${NSD_CreateLabel} 4u 120u 290u 36u "Seus arquivos pessoais, credenciais e configurações não serão substituídos. A instalação não abre o aplicativo nem interrompe outros processos."
  Pop $0
  SetCtlColors $0 "${BRAND_MUTED}" "${BRAND_BG}"
  GetDlgItem $0 $HWNDPARENT 1
  SendMessage $0 ${WM_SETTEXT} 0 "STR:Instalar"
  nsDialogs::Show
FunctionEnd

Function BrandOptionsLeave
  ${NSD_GetState} $BrandShortcut $BrandShortcutChoice
  ${If} $BrandShortcutChoice == ${BST_CHECKED}
    !insertmacro SelectSection ${DesktopShortcut}
  ${Else}
    !insertmacro UnselectSection ${DesktopShortcut}
  ${EndIf}
FunctionEnd

Function un.onInit
  SetShellVarContext current
  SetRegView 64
  ; Never uninstall a user-provided arbitrary path.
  StrCpy $INSTDIR "$LOCALAPPDATA\Programs\${PRODUCT}Ruby"
  !insertmacro OWN_INSTALL_MUTEX
  Call un.CheckRunning
  StrCmp $RunningResult "ok" +3
  SetErrorLevel 2
  Abort
FunctionEnd

Section "Uninstall"
  SetOutPath "$TEMP"
  !insertmacro REJECT_REPARSE "$INSTDIR" uninstall_refused
  !insertmacro READ_MARKER "$INSTDIR\.ruby-install-owner" "${ROOT_MARK}" uninstall_refused
  IfFileExists "$INSTDIR\app\." 0 uninstall_registered
  !insertmacro REJECT_REPARSE "$INSTDIR\app" uninstall_refused
  !insertmacro READ_MARKER "$INSTDIR\app\.ruby-payload-owner" "${PAYLOAD_MARK}" uninstall_refused
  ; Remove only binaries and dependencies within the marked app package.
  StrCpy $Previous ""
  ClearErrors
  GetTempFileName $Previous "$INSTDIR"
  IfErrors uninstall_failed
  Delete "$Previous"
  ClearErrors
  Rename "$INSTDIR\app" "$Previous"
  IfErrors uninstall_failed
  ; Package is detached; cannot leave a partially removed active install.
  RMDir /r "$Previous"
  IfFileExists "$Previous\." uninstall_partial
uninstall_registered:
  Delete "$SMPROGRAMS\${PRODUCT} Ruby.lnk"
  Delete "$SMPROGRAMS\${PRODUCT} Ruby - IA local.lnk"
  Delete "$DESKTOP\${PRODUCT} Ruby.lnk"
  DeleteRegKey HKCU "${ROOT_KEY}"
  Delete "$INSTDIR\.ruby-install-owner"
  ; Remove the root only when empty. Unknown files and failed-upgrade copies
  ; are not recursively deleted; the user may inspect them manually.
  RMDir "$INSTDIR"
  IfFileExists "$INSTDIR\." 0 +4
  ; Retain marker when unknown files remain, so a safe reinstallation works.
  FileOpen $MarkHandle "$INSTDIR\.ruby-install-owner" w
  FileWrite $MarkHandle "${ROOT_MARK}"
  FileClose $MarkHandle
  SetErrorLevel 0
  Goto uninstall_done
uninstall_partial:
  MessageBox MB_OK|MB_ICONEXCLAMATION "O aplicativo foi removido da pasta ativa. Alguns componentes ainda estão em uso na pasta temporária:$\r$\n$Previous. Feche os processos antes de limpar essa pasta. Os dados do usuário estão intactos." /SD IDOK
  Goto uninstall_registered
uninstall_refused:
  MessageBox MB_OK|MB_ICONSTOP "A pasta de programa não contém um marcador de instalação reconhecido. Nenhum dado foi apagado." /SD IDOK
  SetErrorLevel 2
  Abort
uninstall_failed:
  MessageBox MB_OK|MB_ICONSTOP "Alguns arquivos do programa ainda estão em uso. Feche o aplicativo e tente desinstalar novamente. Seus dados não foram removidos." /SD IDOK
  SetErrorLevel 2
  Abort
uninstall_done:
SectionEnd
