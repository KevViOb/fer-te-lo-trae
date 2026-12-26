#ifndef RUNNER_UNA_SOLA_VENTANA_H_
#define RUNNER_UNA_SOLA_VENTANA_H_

#include <windows.h>

bool SerElUnico(const wchar_t* nombre_del_mutex, const wchar_t* marca);

void MarcarVentanaPrincipal(HWND ventana, const wchar_t* marca);

#endif  // RUNNER_UNA_SOLA_VENTANA_H_
