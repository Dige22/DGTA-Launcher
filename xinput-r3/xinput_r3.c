// xinput1_4.dll "intermediaria" do DGTA Launcher.
// Fica em <CNF>\bin\ ao lado do larp.exe: o jogo carrega esta DLL no lugar da do Windows.
// Tudo e repassado para a xinput1_4.dll verdadeira (System32); a unica mudanca:
// enquanto o ajudante (controle-f7.ps1) pedir, o botao R3 aparece apertado no controle.
//
// O pedido vem pela memoria compartilhada "DGTA_PadExtra": um inteiro de 64 bits com o
// GetTickCount64() ate quando o R3 deve ficar apertado. Sem o ajudante, nada muda.
//
// Segundo pedido, "DGTA_PadBloqueio" (mesmo formato): ate esse tick o jogo ve o controle parado (nenhum
// botao, sticks no centro). O ajudante usa enquanto o editor de casa do Homestead esta aberto e o controle
// faz o papel de mouse e teclado; ele renova o prazo a cada volta, entao se o ajudante parar o bloqueio acaba sozinho.
//
// Compilar: compilar-xinput.ps1 (usa o Visual Studio Build Tools).
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <xinput.h>

typedef DWORD(WINAPI *PFN_GetState)(DWORD, XINPUT_STATE *);
typedef DWORD(WINAPI *PFN_SetState)(DWORD, XINPUT_VIBRATION *);
typedef DWORD(WINAPI *PFN_GetCapabilities)(DWORD, DWORD, XINPUT_CAPABILITIES *);
typedef void(WINAPI *PFN_Enable)(BOOL);
typedef DWORD(WINAPI *PFN_GetBattery)(DWORD, BYTE, XINPUT_BATTERY_INFORMATION *);
typedef DWORD(WINAPI *PFN_GetKeystroke)(DWORD, DWORD, PXINPUT_KEYSTROKE);
typedef DWORD(WINAPI *PFN_GetAudio)(DWORD, LPWSTR, UINT *, LPWSTR, UINT *);

static HMODULE real;
static PFN_GetState pGetState;
static PFN_SetState pSetState;
static PFN_GetCapabilities pGetCapabilities;
static PFN_Enable pEnable;
static PFN_GetBattery pGetBattery;
static PFN_GetKeystroke pGetKeystroke;
static PFN_GetAudio pGetAudio;
static volatile LONG64 *extra;   // GetTickCount64 ate quando segurar o R3
static ULONGLONG proximaTentativa;
static volatile LONG64 *bloqueio;   // GetTickCount64 ate quando o jogo ve o controle parado
static ULONGLONG proximaBloqueio;

static void Carregar(void) {
    if (real) return;
    WCHAR p[MAX_PATH];
    UINT n = GetSystemDirectoryW(p, MAX_PATH);
    if (!n || n > MAX_PATH - 20) return;
    lstrcatW(p, L"\\xinput1_4.dll");
    HMODULE h = LoadLibraryW(p);
    if (!h) return;
    pGetState = (PFN_GetState)GetProcAddress(h, "XInputGetState");
    pSetState = (PFN_SetState)GetProcAddress(h, "XInputSetState");
    pGetCapabilities = (PFN_GetCapabilities)GetProcAddress(h, "XInputGetCapabilities");
    pEnable = (PFN_Enable)GetProcAddress(h, "XInputEnable");
    pGetBattery = (PFN_GetBattery)GetProcAddress(h, "XInputGetBatteryInformation");
    pGetKeystroke = (PFN_GetKeystroke)GetProcAddress(h, "XInputGetKeystroke");
    pGetAudio = (PFN_GetAudio)GetProcAddress(h, "XInputGetAudioDeviceIds");
    real = h;
}

static BOOL R3Pedido(void) {
    ULONGLONG agora = GetTickCount64();
    if (!extra) {
        // o ajudante cria a memoria quando o jogo abre; tenta abrir no maximo 1x por segundo
        if (agora < proximaTentativa) return FALSE;
        proximaTentativa = agora + 1000;
        HANDLE m = OpenFileMappingW(FILE_MAP_READ, FALSE, L"DGTA_PadExtra");
        if (!m) return FALSE;
        extra = (volatile LONG64 *)MapViewOfFile(m, FILE_MAP_READ, 0, 0, sizeof(LONG64));
        if (!extra) { CloseHandle(m); return FALSE; }
    }
    return (ULONGLONG)*extra > agora;
}

static BOOL Bloqueado(void) {
    ULONGLONG agora = GetTickCount64();
    if (!bloqueio) {
        if (agora < proximaBloqueio) return FALSE;
        proximaBloqueio = agora + 1000;
        HANDLE m = OpenFileMappingW(FILE_MAP_READ, FALSE, L"DGTA_PadBloqueio");
        if (!m) return FALSE;
        bloqueio = (volatile LONG64 *)MapViewOfFile(m, FILE_MAP_READ, 0, 0, sizeof(LONG64));
        if (!bloqueio) { CloseHandle(m); return FALSE; }
    }
    return (ULONGLONG)*bloqueio > agora;
}

DWORD WINAPI Proxy_GetState(DWORD user, XINPUT_STATE *st) {
    Carregar();
    if (!pGetState) return ERROR_DEVICE_NOT_CONNECTED;
    DWORD r = pGetState(user, st);
    if (r == ERROR_SUCCESS && st && Bloqueado()) {
        // controle parado para o jogo; o numero do pacote muda uma vez para ele perceber
        ZeroMemory(&st->Gamepad, sizeof(st->Gamepad));
        st->dwPacketNumber = 0x40000000u;
        return r;
    }
    if (r == ERROR_SUCCESS && st && user == 0 && R3Pedido()) {
        if (!(st->Gamepad.wButtons & XINPUT_GAMEPAD_RIGHT_THUMB)) {
            st->Gamepad.wButtons |= XINPUT_GAMEPAD_RIGHT_THUMB;
            st->dwPacketNumber ^= 0x80000000u;   // estado mudou
        }
    }
    return r;
}
DWORD WINAPI Proxy_SetState(DWORD user, XINPUT_VIBRATION *v) {
    Carregar(); return pSetState ? pSetState(user, v) : ERROR_DEVICE_NOT_CONNECTED;
}
DWORD WINAPI Proxy_GetCapabilities(DWORD user, DWORD flags, XINPUT_CAPABILITIES *c) {
    Carregar(); return pGetCapabilities ? pGetCapabilities(user, flags, c) : ERROR_DEVICE_NOT_CONNECTED;
}
void WINAPI Proxy_Enable(BOOL e) {
    Carregar(); if (pEnable) pEnable(e);
}
DWORD WINAPI Proxy_GetBatteryInformation(DWORD user, BYTE dev, XINPUT_BATTERY_INFORMATION *b) {
    Carregar(); return pGetBattery ? pGetBattery(user, dev, b) : ERROR_DEVICE_NOT_CONNECTED;
}
DWORD WINAPI Proxy_GetKeystroke(DWORD user, DWORD res, PXINPUT_KEYSTROKE k) {
    Carregar(); return pGetKeystroke ? pGetKeystroke(user, res, k) : ERROR_DEVICE_NOT_CONNECTED;
}
DWORD WINAPI Proxy_GetAudioDeviceIds(DWORD user, LPWSTR r, UINT *rc, LPWSTR c, UINT *cc) {
    Carregar(); return pGetAudio ? pGetAudio(user, r, rc, c, cc) : ERROR_DEVICE_NOT_CONNECTED;
}

BOOL WINAPI DllMain(HINSTANCE h, DWORD motivo, LPVOID r) {
    if (motivo == DLL_PROCESS_ATTACH) DisableThreadLibraryCalls(h);
    return TRUE;
}
