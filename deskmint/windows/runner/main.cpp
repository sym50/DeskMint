#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {
constexpr wchar_t kDeskMintWindowClass[] = L"DESKMINT_RUNNER_WIN32_WINDOW";

struct InstanceLock {
  HANDLE handle;
  ~InstanceLock() { if (handle) ::CloseHandle(handle); }
};
}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  const auto arguments = GetCommandLineArguments();
  bool handoff = false;
  bool quiet = false;
  for (const auto& argument : arguments) {
    handoff |= argument == "--elevation-handoff";
    quiet |= argument == "--minimized";
  }
  InstanceLock lock{::CreateMutexExW(nullptr, L"Local\\DeskMint.Application", 0,
                                    SYNCHRONIZE)};
  if (!lock.handle) return EXIT_FAILURE;
  DWORD acquired = ::WaitForSingleObject(lock.handle, handoff ? 10000 : 0);
  if (!handoff && !quiet) {
    // A launch can arrive before the first instance has created its HWND.
    const ULONGLONG deadline = ::GetTickCount64() + 5000;
    while (acquired == WAIT_TIMEOUT) {
      HWND existing = ::FindWindowW(kDeskMintWindowClass, nullptr);
      if (existing) {
        DWORD pid = 0;
        ::GetWindowThreadProcessId(existing, &pid);
        ::AllowSetForegroundWindow(pid);
        ::ShowWindowAsync(existing, ::IsIconic(existing) ? SW_RESTORE : SW_SHOW);
        ::SetForegroundWindow(existing);
        return EXIT_SUCCESS;
      }
      if (::GetTickCount64() >= deadline) return EXIT_FAILURE;
      acquired = ::WaitForSingleObject(lock.handle, 50);
    }
  }
  if (acquired != WAIT_OBJECT_0 && acquired != WAIT_ABANDONED) {
    return acquired == WAIT_TIMEOUT && quiet ? EXIT_SUCCESS : EXIT_FAILURE;
  }
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");
  project.set_impeller_switch(flutter::ImpellerSwitch::Enabled);

  project.set_dart_entrypoint_arguments(arguments);

  FlutterWindow window(project, !quiet);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"DeskMint", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
