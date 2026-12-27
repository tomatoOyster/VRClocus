#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef UNICODE
#define UNICODE
#endif
#ifndef _UNICODE
#define _UNICODE
#endif

#include <windows.h>
#include <gdiplus.h>
#include <openvr.h>
#include <shellapi.h>

#include <algorithm>
#include <chrono>
#include <map>
#include <string>
#include <thread>
#include <vector>

using namespace Gdiplus;

static std::wstring Utf8ToWide(const std::string& text) {
    if (text.empty()) return std::wstring();
    int length = MultiByteToWideChar(
        CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0);
    if (length <= 0) return std::wstring();
    std::wstring result(static_cast<size_t>(length), L'\0');
    MultiByteToWideChar(
        CP_UTF8, 0, text.data(), static_cast<int>(text.size()), &result[0], length);
    return result;
}

static std::string WideToUtf8(const std::wstring& text) {
    if (text.empty()) return std::string();
    int length = WideCharToMultiByte(
        CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0, nullptr, nullptr);
    if (length <= 0) return std::string();
    std::string result(static_cast<size_t>(length), '\0');
    WideCharToMultiByte(
        CP_UTF8, 0, text.data(), static_cast<int>(text.size()), &result[0], length, nullptr, nullptr);
    return result;
}

static bool FileExists(const std::wstring& path) {
    DWORD attributes = GetFileAttributesW(path.c_str());
    return attributes != INVALID_FILE_ATTRIBUTES;
}

static std::string ReadFileUtf8(const std::wstring& path) {
    HANDLE file = CreateFileW(
        path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE,
        nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE) return std::string();
    LARGE_INTEGER size;
    if (!GetFileSizeEx(file, &size) || size.QuadPart <= 0 || size.QuadPart > 2 * 1024 * 1024) {
        CloseHandle(file);
        return std::string();
    }
    std::string result(static_cast<size_t>(size.QuadPart), '\0');
    DWORD read = 0;
    BOOL ok = ReadFile(file, &result[0], static_cast<DWORD>(result.size()), &read, nullptr);
    CloseHandle(file);
    if (!ok) return std::string();
    result.resize(read);
    return result;
}

static void WriteFileUtf8(const std::wstring& path, const std::string& text) {
    if (path.empty()) return;
    HANDLE file = CreateFileW(
        path.c_str(), GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE,
        nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE) return;
    DWORD written = 0;
    WriteFile(file, text.data(), static_cast<DWORD>(text.size()), &written, nullptr);
    CloseHandle(file);
}

static void SetStatus(const std::wstring& statusPath, const std::string& status) {
    WriteFileUtf8(statusPath, status);
}

static std::string Trim(std::string value) {
    size_t start = value.find_first_not_of(" \t\r\n");
    if (start == std::string::npos) return std::string();
    size_t end = value.find_last_not_of(" \t\r\n");
    return value.substr(start, end - start + 1);
}

static std::map<std::string, std::wstring> ParseState(const std::string& raw) {
    std::map<std::string, std::wstring> values;
    size_t start = 0;
    while (start <= raw.size()) {
        size_t end = raw.find('\n', start);
        std::string line = raw.substr(start, end == std::string::npos ? std::string::npos : end - start);
        size_t equals = line.find('=');
        if (equals != std::string::npos) {
            std::string key = Trim(line.substr(0, equals));
            std::string value = Trim(line.substr(equals + 1));
            if (!key.empty()) values[key] = Utf8ToWide(value);
        }
        if (end == std::string::npos) break;
        start = end + 1;
    }
    return values;
}

static void AddRoundedRect(GraphicsPath& path, float x, float y, float width, float height, float radius) {
    float d = radius * 2;
    path.AddArc(x, y, d, d, 180, 90);
    path.AddArc(x + width - d, y, d, d, 270, 90);
    path.AddArc(x + width - d, y + height - d, d, d, 0, 90);
    path.AddArc(x, y + height - d, d, d, 90, 90);
    path.CloseFigure();
}

static void DrawHudText(
    Graphics& graphics,
    const std::wstring& text,
    float x, float y, float width, float height,
    float size, Color color, bool bold = false,
    StringAlignment alignment = StringAlignmentNear) {
    if (text.empty()) return;
    FontFamily family(L"Microsoft YaHei UI");
    Font font(&family, size, bold ? FontStyleBold : FontStyleRegular, UnitPixel);
    SolidBrush brush(color);
    StringFormat format;
    format.SetTrimming(StringTrimmingEllipsisCharacter);
    format.SetFormatFlags(StringFormatFlagsNoWrap);
    format.SetAlignment(alignment);
    format.SetLineAlignment(StringAlignmentNear);
    graphics.DrawString(
        text.c_str(), static_cast<INT>(text.size()), &font,
        RectF(x, y, width, height), &format, &brush);
}

static void DrawHud(Graphics& graphics, const std::map<std::string, std::wstring>& state) {
    graphics.SetSmoothingMode(SmoothingModeAntiAlias);
    graphics.SetTextRenderingHint(TextRenderingHintAntiAliasGridFit);
    graphics.SetPixelOffsetMode(PixelOffsetModeHighQuality);
    graphics.Clear(Color(0, 0, 0, 0));

    const Color background(235, 15, 20, 35);
    const Color border(255, 81, 95, 135);
    const Color accent(255, 129, 140, 248);
    const Color white(255, 248, 250, 252);
    const Color muted(255, 148, 163, 184);
    const Color translation(255, 199, 210, 254);

    GraphicsPath path;
    AddRoundedRect(path, 8, 8, 824, 464, 28);
    SolidBrush backgroundBrush(background);
    graphics.FillPath(&backgroundBrush, &path);
    Pen borderPen(border, 2);
    graphics.DrawPath(&borderPen, &path);

    SolidBrush accentBrush(accent);
    graphics.FillRectangle(&accentBrush, 36.0f, 25.0f, 5.0f, 24.0f);
    DrawHudText(graphics, L"VRClocus  ·  STEAMVR HUD", 52, 26, 500, 26, 17, accent, true);
    DrawHudText(graphics, L"跟随视野显示", 620, 26, 184, 24, 15, muted, false, StringAlignmentFar);

    auto it = state.find("time");
    const bool hasTime = it != state.end() && !it->second.empty();
    float nextLineY = 68;
    if (hasTime) {
        DrawHudText(graphics, it->second, 36, 56, 760, 72, 60, white, true);
        auto date = state.find("date");
        if (date != state.end() && !date->second.empty()) {
            DrawHudText(graphics, date->second, 38, 128, 760, 28, 20, muted);
        }
        nextLineY = 172;
    }

    for (int i = 1; i <= 6; ++i) {
        auto line = state.find("line" + std::to_string(i));
        if (line == state.end() || line->second.empty()) continue;
        if (nextLineY > 348) break;
        DrawHudText(graphics, line->second, 36, nextLineY, 768, 34, 24, white);
        nextLineY += 38;
    }

    auto translated = state.find("translation");
    if (translated != state.end() && !translated->second.empty()) {
        Pen separator(Color(100, 129, 140, 248), 1);
        graphics.DrawLine(&separator, 36.0f, 374.0f, 804.0f, 374.0f);
        DrawHudText(graphics, L"翻译", 36, 388, 52, 26, 18, accent, true);
        DrawHudText(graphics, translated->second, 94, 384, 710, 46, 24, translation);
    }
}

static int GetEncoderClsid(const WCHAR* mimeType, CLSID* clsid) {
    UINT count = 0;
    UINT size = 0;
    GetImageEncodersSize(&count, &size);
    if (size == 0) return -1;
    std::vector<BYTE> buffer(size);
    ImageCodecInfo* codecs = reinterpret_cast<ImageCodecInfo*>(buffer.data());
    GetImageEncoders(count, size, codecs);
    for (UINT i = 0; i < count; ++i) {
        if (wcscmp(codecs[i].MimeType, mimeType) == 0) {
            *clsid = codecs[i].Clsid;
            return static_cast<int>(i);
        }
    }
    return -1;
}

static bool RenderState(const std::wstring& statePath, const std::wstring& outputPath) {
    const std::string raw = ReadFileUtf8(statePath);
    const auto state = ParseState(raw);
    Bitmap bitmap(840, 480, PixelFormat32bppARGB);
    {
        Graphics graphics(&bitmap);
        DrawHud(graphics, state);
    }
    CLSID pngEncoder;
    if (GetEncoderClsid(L"image/png", &pngEncoder) < 0) return false;
    return bitmap.Save(outputPath.c_str(), &pngEncoder, nullptr) == Ok;
}

static vr::HmdMatrix34_t IdentityMatrix() {
    vr::HmdMatrix34_t result{};
    result.m[0][0] = 1; result.m[1][1] = 1; result.m[2][2] = 1;
    return result;
}

static vr::HmdMatrix34_t Multiply(const vr::HmdMatrix34_t& a, const vr::HmdMatrix34_t& b) {
    vr::HmdMatrix34_t result{};
    for (int r = 0; r < 3; ++r) {
        for (int c = 0; c < 4; ++c) {
            float value = 0;
            for (int k = 0; k < 3; ++k) value += a.m[r][k] * b.m[k][c];
            if (c == 3) value += a.m[r][3];
            result.m[r][c] = value;
        }
    }
    return result;
}

static vr::HmdMatrix34_t PositionInView(const std::string& position) {
    float x = 0.32f;
    float y = -0.23f;
    const float z = -1.48f;
    if (position == "top-left") {
        x = -0.32f;
        y = 0.23f;
    } else if (position == "bottom-center") {
        x = 0.0f;
        y = -0.27f;
    }
    vr::HmdMatrix34_t local = IdentityMatrix();
    local.m[0][3] = x;
    local.m[1][3] = y;
    local.m[2][3] = z;
    return local;
}

int WINAPI WinMain(HINSTANCE, HINSTANCE, LPSTR, int) {
    GdiplusStartupInput gdiplusInput;
    ULONG_PTR gdiplusToken = 0;
    GdiplusStartup(&gdiplusToken, &gdiplusInput, nullptr);

    int argumentCount = 0;
    LPWSTR* arguments = CommandLineToArgvW(GetCommandLineW(), &argumentCount);
    std::wstring statePath, statusPath, previewOut;
    std::string position = "bottom-right";
    int parentPid = 0;
    bool renderOnly = false;
    for (int i = 1; i + 1 < argumentCount; ++i) {
        std::wstring key = arguments[i];
        std::wstring value = arguments[i + 1];
        if (key == L"--state") statePath = value;
        else if (key == L"--status") statusPath = value;
        else if (key == L"--preview-out") previewOut = value;
        else if (key == L"--position") position = WideToUtf8(value);
        else if (key == L"--parent") parentPid = _wtoi(value.c_str());
    }
    for (int i = 1; i < argumentCount; ++i) {
        if (std::wstring(arguments[i]) == L"--render-only") renderOnly = true;
    }
    if (arguments) LocalFree(arguments);
    if (statePath.empty()) {
        GdiplusShutdown(gdiplusToken);
        return 2;
    }
    if (renderOnly) {
        const bool ok = !previewOut.empty() && RenderState(statePath, previewOut);
        GdiplusShutdown(gdiplusToken);
        return ok ? 0 : 3;
    }

    SetStatus(statusPath, "connecting");
    vr::EVRInitError initError = vr::VRInitError_None;
    vr::IVRSystem* system = vr::VR_Init(&initError, vr::VRApplication_Overlay);
    if (initError != vr::VRInitError_None || system == nullptr) {
        std::string description = "unknown";
        const char* text = vr::VR_GetVRInitErrorAsEnglishDescription(initError);
        if (text) description = text;
        SetStatus(statusPath, "error=" + description);
        vr::VR_Shutdown();
        GdiplusShutdown(gdiplusToken);
        return 1;
    }
    vr::IVROverlay* overlay = vr::VROverlay();
    if (overlay == nullptr) {
        SetStatus(statusPath, "error=SteamVR overlay interface unavailable");
        vr::VR_Shutdown();
        GdiplusShutdown(gdiplusToken);
        return 1;
    }

    const char* overlayKey = "com.vrclocus.hud";
    vr::VROverlayHandle_t overlayHandle = vr::k_ulOverlayHandleInvalid;
    vr::EVROverlayError overlayError = overlay->FindOverlay(overlayKey, &overlayHandle);
    if (overlayError != vr::VROverlayError_None) {
        overlayError = overlay->CreateOverlay(overlayKey, "VRClocus HUD", &overlayHandle);
    }
    if (overlayError != vr::VROverlayError_None) {
        const char* text = overlay->GetOverlayErrorNameFromEnum(overlayError);
        SetStatus(statusPath, std::string("error=SteamVR 创建浮窗失败：") + (text ? text : "unknown"));
        vr::VR_Shutdown();
        GdiplusShutdown(gdiplusToken);
        return 1;
    }
    overlay->SetOverlayWidthInMeters(overlayHandle, 0.95f);
    overlay->SetOverlayInputMethod(overlayHandle, vr::VROverlayInputMethod_None);

    HANDLE parentHandle = nullptr;
    if (parentPid > 0) {
        parentHandle = OpenProcess(SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION, FALSE, parentPid);
    }

    const vr::HmdMatrix34_t offset = PositionInView(position);
    std::string lastState;
    int generation = 0;
    bool shown = false;
    int missingStateTicks = 0;
    SetStatus(statusPath, "connected");
    while (true) {
        if (parentHandle != nullptr && WaitForSingleObject(parentHandle, 0) == WAIT_OBJECT_0) break;
        const bool exists = FileExists(statePath);
        if (exists) {
            missingStateTicks = 0;
            const std::string state = ReadFileUtf8(statePath);
            if (!state.empty() && state != lastState) {
                lastState = state;
                const std::wstring pngPath = statePath + (generation % 2 == 0 ? L".a.png" : L".b.png");
                if (RenderState(statePath, pngPath)) {
                    const std::string pngUtf8 = WideToUtf8(pngPath);
                    const auto result = overlay->SetOverlayFromFile(overlayHandle, pngUtf8.c_str());
                    if (result == vr::VROverlayError_None) {
                        overlay->ShowOverlay(overlayHandle);
                        shown = true;
                    } else if (result == vr::VROverlayError_InvalidHandle) {
                        break;
                    }
                }
                generation++;
            }
        } else {
            missingStateTicks++;
            if (missingStateTicks > 100) break;
        }

        vr::TrackedDevicePose_t poses[vr::k_unMaxTrackedDeviceCount];
        system->GetDeviceToAbsoluteTrackingPose(
            vr::TrackingUniverseStanding, 0.0f, poses, vr::k_unMaxTrackedDeviceCount);
        const auto& hmd = poses[vr::k_unTrackedDeviceIndex_Hmd];
        if (hmd.bPoseIsValid && hmd.bDeviceIsConnected) {
            const vr::HmdMatrix34_t world = Multiply(hmd.mDeviceToAbsoluteTracking, offset);
            overlay->SetOverlayTransformAbsolute(overlayHandle, vr::TrackingUniverseStanding, &world);
        }
        std::this_thread::sleep_for(std::chrono::milliseconds(16));
    }

    if (shown) overlay->HideOverlay(overlayHandle);
    overlay->DestroyOverlay(overlayHandle);
    if (parentHandle != nullptr) CloseHandle(parentHandle);
    SetStatus(statusPath, "stopped");
    vr::VR_Shutdown();
    GdiplusShutdown(gdiplusToken);
    return 0;
}
