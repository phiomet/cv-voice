#include "settings.h"


namespace {

constexpr int kIdOk = 100;
constexpr int kIdCancel = 101;
constexpr int kIdCombo = 200;

const wchar_t* kOutputs[3] = {L"Telefon", L"Funk Kanal 1", L"Funk Kanal 2"};
const wchar_t* kChoices[3] = {L"Linkes Ohr", L"Beide Ohren", L"Rechtes Ohr"};

struct DialogState {
    int ears[3];
    HWND combos[3];
    bool accepted = false;
    bool done = false;
};

LRESULT CALLBACK DialogProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    auto* state = reinterpret_cast<DialogState*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    switch (msg) {
    case WM_CREATE: {
        state = reinterpret_cast<DialogState*>(reinterpret_cast<CREATESTRUCTW*>(lp)->lpCreateParams);
        SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(state));
        HFONT font = static_cast<HFONT>(GetStockObject(DEFAULT_GUI_FONT));
        auto add = [&](const wchar_t* cls, const wchar_t* text, DWORD style, int x, int y, int w, int h, int id) {
            HWND child = CreateWindowExW(0, cls, text, WS_CHILD | WS_VISIBLE | style, x, y, w, h, hwnd,
                                         reinterpret_cast<HMENU>(static_cast<INT_PTR>(id)), nullptr, nullptr);
            SendMessageW(child, WM_SETFONT, reinterpret_cast<WPARAM>(font), TRUE);
            return child;
        };
        add(L"STATIC", L"Auf welchem Ohr hörst du was?", 0, 16, 14, 300, 20, 0);
        for (int o = 0; o < 3; ++o) {
            int y = 46 + o * 36;
            add(L"STATIC", kOutputs[o], 0, 16, y + 4, 110, 20, 0);
            HWND combo = add(L"COMBOBOX", L"", CBS_DROPDOWNLIST | WS_TABSTOP, 130, y, 170, 200, kIdCombo + o);
            for (const wchar_t* choice : kChoices) {
                SendMessageW(combo, CB_ADDSTRING, 0, reinterpret_cast<LPARAM>(choice));
            }
            SendMessageW(combo, CB_SETCURSEL, state->ears[o] + 1, 0);
            state->combos[o] = combo;
        }
        add(L"BUTTON", L"Speichern", BS_DEFPUSHBUTTON | WS_TABSTOP, 130, 160, 82, 26, kIdOk);
        add(L"BUTTON", L"Abbrechen", WS_TABSTOP, 218, 160, 82, 26, kIdCancel);
        return 0;
    }
    case WM_COMMAND:
        if (LOWORD(wp) == kIdOk) {
            for (int o = 0; o < 3; ++o) {
                int sel = static_cast<int>(SendMessageW(state->combos[o], CB_GETCURSEL, 0, 0));
                state->ears[o] = sel < 0 ? 0 : sel - 1;
            }
            state->accepted = true;
            DestroyWindow(hwnd);
        } else if (LOWORD(wp) == kIdCancel) {
            DestroyWindow(hwnd);
        }
        return 0;
    case WM_CLOSE:
        DestroyWindow(hwnd);
        return 0;
    case WM_DESTROY:
        state->done = true;
        return 0;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

}  // namespace

bool EditEars(int ears[3]) {
    WNDCLASSW wc{};
    wc.lpfnWndProc = DialogProc;
    wc.hInstance = GetModuleHandleW(nullptr);
    wc.hCursor = LoadCursorW(nullptr, MAKEINTRESOURCEW(32512));
    wc.hbrBackground = reinterpret_cast<HBRUSH>(COLOR_BTNFACE + 1);
    wc.lpszClassName = L"CvVoiceSettings";
    RegisterClassW(&wc);

    DialogState state{};
    for (int o = 0; o < 3; ++o) state.ears[o] = ears[o];

    RECT rect{0, 0, 320, 200};
    DWORD style = WS_CAPTION | WS_SYSMENU | WS_POPUP;
    AdjustWindowRect(&rect, style, FALSE);
    int w = rect.right - rect.left, h = rect.bottom - rect.top;
    HWND hwnd = CreateWindowExW(WS_EX_DLGMODALFRAME | WS_EX_TOPMOST, wc.lpszClassName, L"Chapter V Voice – Einstellungen",
                                style, (GetSystemMetrics(SM_CXSCREEN) - w) / 2, (GetSystemMetrics(SM_CYSCREEN) - h) / 2,
                                w, h, nullptr, nullptr, wc.hInstance, &state);
    if (!hwnd) {
        return false;
    }
    ShowWindow(hwnd, SW_SHOW);
    MSG msg;
    while (!state.done && GetMessageW(&msg, nullptr, 0, 0) > 0) {
        if (!IsDialogMessageW(hwnd, &msg)) {
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
    }
    if (state.accepted) {
        for (int o = 0; o < 3; ++o) ears[o] = state.ears[o];
    }
    return state.accepted;
}
