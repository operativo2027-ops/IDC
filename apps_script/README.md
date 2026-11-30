# Endpoint de envío IDC

1. Crea o abre el proyecto de Google Apps Script vinculado a la hoja destino.
2. Copia `Code.gs` en el proyecto.
3. No es necesario crear `IDC_SHEET_ID` ni `IDC_SHEET_NAME`: el código de demostración está fijado al archivo indicado y selecciona `Hoja 1`. Así una propiedad antigua no desvía los registros a una hoja de pruebas anterior.
4. Ejecuta `doGet` una vez desde el editor y concede los permisos solicitados.
5. Despliega como **Web app**, ejecutando como tu cuenta y con acceso para los operadores autorizados.
6. Copia esta URL terminada en `/exec` dentro de IDC, en Configuración de envío: `https://script.google.com/macros/s/AKfycbz8dz7AzDADw2u0ptnwkNixjVhcpr3ZpobgpgXaI282yqEq_SXvyouxZxyR4SWSI5I-mg/exec`.

El receptor escribe en `Hoja 1`, crea las columnas faltantes al final de la fila de encabezados y mantiene una pestaña técnica `IDC_DEDUPE`. Usa un bloqueo durante cada lote y conserva una marca de `request_id` para que los reintentos no inserten el mismo lote dos veces. Si la implementación ya existe, vuelve a desplegar una versión nueva del Web App después de pegar `Code.gs`; guardar el editor por sí solo no actualiza `/exec`.
