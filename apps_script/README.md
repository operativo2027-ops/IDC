# Endpoint de envío IDC

1. Crea o abre el proyecto de Google Apps Script vinculado a la hoja destino.
2. Copia `Code.gs` en el proyecto.
3. En **Project Settings > Script properties**, agrega:
   - `IDC_SHEET_ID`: el ID que aparece entre `/d/` y `/edit` en la URL de Google Sheets. El receptor ya trae configurada la hoja proporcionada: `1qhGemfuSm6j4_BRP24Vpnudwn1gSN6RAQDUPeDAUznw`.
   - `IDC_SHEET_NAME`: opcional; por defecto `IDC_REGISTROS`.
4. Ejecuta `doGet` una vez desde el editor y concede los permisos solicitados.
5. Despliega como **Web app**, ejecutando como tu cuenta y con acceso para los operadores autorizados.
6. Copia la URL terminada en `/exec` dentro de IDC, en Configuración de envío.

El receptor crea la pestaña operativa `IDC_REGISTROS` con exactamente las 13 columnas solicitadas y una pestaña técnica `IDC_DEDUPE`. Usa un bloqueo de script durante cada lote y conserva una marca de `request_id` para que los reintentos no inserten el mismo lote dos veces.
