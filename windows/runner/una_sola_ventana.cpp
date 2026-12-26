#include "una_sola_ventana.h"

namespace {

constexpr int kIntentos = 100;
constexpr DWORD kEsperaMs = 100;

struct Busqueda {
  const wchar_t* marca;
  HWND hallada;
};

BOOL CALLBACK Mirar(HWND ventana, LPARAM datos) {
  auto* busqueda = reinterpret_cast<Busqueda*>(datos);
  if (::GetPropW(ventana, busqueda->marca) == nullptr) {
    return TRUE;
  }
  busqueda->hallada = ventana;
  return FALSE;
}

}  // namespace

bool SerElUnico(const wchar_t* nombre_del_mutex, const wchar_t* marca) {
  for (int intento = 0; intento < kIntentos; ++intento) {
    HANDLE mutex = ::CreateMutexW(nullptr, FALSE, nombre_del_mutex);
    const DWORD error = ::GetLastError();
    if (mutex != nullptr && error != ERROR_ALREADY_EXISTS) {
      return true;
    }
    if (mutex != nullptr) {
      ::CloseHandle(mutex);
    } else if (error != ERROR_ACCESS_DENIED) {
      return true;
    }

    Busqueda busqueda{marca, nullptr};
    ::EnumWindows(Mirar, reinterpret_cast<LPARAM>(&busqueda));
    if (busqueda.hallada != nullptr) {
      if (::IsIconic(busqueda.hallada)) {
        ::ShowWindow(busqueda.hallada, SW_RESTORE);
      }
      ::SetForegroundWindow(busqueda.hallada);
      return false;
    }
    ::Sleep(kEsperaMs);
  }
  ::MessageBoxW(nullptr,
                L"La aplicaci\u00F3n ya est\u00E1 abierta, pero no responde. "
                L"Reinicie la computadora y vuelva a abrirla.",
                L"Fer Te Lo Trae", MB_OK | MB_ICONWARNING | MB_SETFOREGROUND);
  return false;
}

void MarcarVentanaPrincipal(HWND ventana, const wchar_t* marca) {
  ::SetPropW(ventana, marca, reinterpret_cast<HANDLE>(1));
}
